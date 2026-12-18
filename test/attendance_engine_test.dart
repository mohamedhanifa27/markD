import 'dart:convert';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markd/core/database/db_helper.dart';
import 'package:markd/core/models/academic_task.dart';
import 'package:markd/core/models/attendance_log.dart';
import 'package:markd/core/models/holiday.dart';
import 'package:markd/core/models/semester_config.dart';
import 'package:markd/core/models/subject.dart';
import 'package:markd/core/models/timetable_slot.dart';
import 'package:markd/core/services/auto_attendance_engine.dart';
import 'package:markd/core/services/holiday_service.dart';
import 'package:markd/core/services/notification_service.dart';
import 'package:markd/core/services/ocr_timetable_parser.dart';
import 'package:markd/core/services/widget_sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> _openInMemoryDb() async {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;
  final db = await factory.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: DatabaseHelper.createSchema,
    ),
  );
  DatabaseHelper.instance.attachTestDatabase(db);
  return db;
}

void main() {
  late Database db;
  late DatabaseHelper helper;
  late AutoAttendanceEngine engine;

  setUp(() async {
    db = await _openInMemoryDb();
    helper = DatabaseHelper.instance;
    engine = AutoAttendanceEngine(db: helper);
  });

  tearDown(() async {
    await helper.closeDatabase();
    if (db.isOpen) await db.close();
  });

  group('AutoAttendanceEngine & Safe Bunk Math', () {
    test('reconciles working days, skips Sunday/Saturday/holidays, respects end_time',
        () async {
      // Week starting Monday 2026-11-16 to Friday 2026-11-27
      await helper.saveSemesterConfig(
        const SemesterConfig(
          semesterName: 'Test Sem',
          startDate: '2026-11-16',
          endDate: '2026-11-27',
          targetPercentage: 75.0,
          stateRegion: 'TN-IN',
          includeSaturdays: false,
        ),
      );

      final dbms = await helper.insertSubject(
        const Subject(
          name: 'DBMS',
          shortCode: 'DBMS',
          colorHex: '#9D4EDD',
        ),
      );
      final osLab = await helper.insertSubject(
        const Subject(
          name: 'OS Lab',
          shortCode: 'OSL',
          colorHex: '#00F5D4',
          isLab: true,
        ),
      );

      // Monday (1): DBMS 09:00-09:50 (w=1) & OS Lab 14:00-15:40 (w=2) & Free 11:00-11:50
      final monDbms = await helper.insertSlot(
        TimetableSlot(
          dayOfWeek: 1,
          startTime: '09:00',
          endTime: '09:50',
          slotType: SlotType.classSession,
          subjectId: dbms.id,
          periodWeight: 1,
        ),
      );
      await helper.insertSlot(
        TimetableSlot(
          dayOfWeek: 1,
          startTime: '11:00',
          endTime: '11:50',
          slotType: SlotType.freeSession,
        ),
      );
      await helper.insertSlot(
        TimetableSlot(
          dayOfWeek: 1,
          startTime: '14:00',
          endTime: '15:40',
          slotType: SlotType.classSession,
          subjectId: osLab.id,
          periodWeight: 2,
        ),
      );
      // Saturday (6): should be ignored when includeSaturdays = false
      await helper.insertSlot(
        TimetableSlot(
          dayOfWeek: 6,
          startTime: '09:00',
          endTime: '09:50',
          slotType: SlotType.classSession,
          subjectId: dbms.id,
        ),
      );

      // Mark 2026-11-16 as holiday; keep 2026-11-23 working.
      await helper.upsertHoliday(
        const Holiday(
          date: '2026-11-16',
          title: 'Rain Holiday',
          type: HolidayType.custom,
        ),
      );

      // Run reconciliation on Monday 2026-11-23 at 10:15 (after 09:50, before 15:40).
      final now = DateTime(2026, 11, 23, 10, 15);
      await engine.reconcileAttendance(now: now);

      final logs = await helper.getAllAttendanceLogs();
      expect(logs.length, 1);
      expect(logs.first.date, '2026-11-23');
      expect(logs.first.slotId, monDbms.id);
      expect(logs.first.status, AttendanceStatus.present);

      // Verify manual BUNKED is preserved on re-reconciliation.
      await helper.setAttendanceStatus(
        date: '2026-11-23',
        slotId: monDbms.id!,
        subjectId: dbms.id!,
        status: AttendanceStatus.bunked,
        isAutoMarked: false,
      );
      await engine.reconcileAttendance(now: now);
      final updatedLogs = await helper.getLogsForDate('2026-11-23');
      expect(updatedLogs.first.status, AttendanceStatus.bunked);
      expect(updatedLogs.first.isAutoMarked, isFalse);
    });

    test('calculates safe bunks, cancelled exclusion, on-duty, and recovery', () async {
      // Mon 2026-11-02 through Fri 2026-11-13 (2 full weeks = 10 Mondays/etc.)
      await helper.saveSemesterConfig(
        const SemesterConfig(
          semesterName: 'Sem Calc',
          startDate: '2026-11-02',
          endDate: '2026-11-20',
          targetPercentage: 75.0,
          stateRegion: 'TN-IN',
          includeSaturdays: false,
        ),
      );

      final sub = await helper.insertSubject(
        const Subject(name: 'Algorithms', shortCode: 'ALGO', colorHex: '#9D4EDD'),
      );

      // Every weekday Mon-Fri has 1 slot of weight 1 -> 5 slots/week * 3 weeks = 15 total.
      final slots = <TimetableSlot>[];
      for (var d = 1; d <= 5; d++) {
        slots.add(
          await helper.insertSlot(
            TimetableSlot(
              dayOfWeek: d,
              startTime: '09:00',
              endTime: '09:50',
              slotType: SlotType.classSession,
              subjectId: sub.id,
              periodWeight: 1,
            ),
          ),
        );
      }

      // Current time: end of week 2 (Fri 2026-11-13 at 18:00 -> 10 elapsed slots)
      final now = DateTime(2026, 11, 13, 18, 0);
      await engine.reconcileAttendance(now: now);

      // Bunk 3 classes, cancel 1 class, mark 1 ON_DUTY
      await helper.setAttendanceStatus(
        date: '2026-11-02',
        slotId: slots[0].id!,
        subjectId: sub.id!,
        status: AttendanceStatus.bunked,
      );
      await helper.setAttendanceStatus(
        date: '2026-11-03',
        slotId: slots[1].id!,
        subjectId: sub.id!,
        status: AttendanceStatus.bunked,
      );
      await helper.setAttendanceStatus(
        date: '2026-11-04',
        slotId: slots[2].id!,
        subjectId: sub.id!,
        status: AttendanceStatus.bunked,
      );
      await helper.setAttendanceStatus(
        date: '2026-11-05',
        slotId: slots[3].id!,
        subjectId: sub.id!,
        status: AttendanceStatus.cancelled,
      );
      await helper.setAttendanceStatus(
        date: '2026-11-06',
        slotId: slots[4].id!,
        subjectId: sub.id!,
        status: AttendanceStatus.onDuty,
      );

      final stats = await engine.computeOverallStats(now: now);
      expect(stats, isNotNull);
      final s = stats!.subjects.single;

      // 10 elapsed - 1 cancelled = 9 conducted; 3 bunked -> 6 attended (66.67%)
      expect(s.conductedWeight, 9);
      expect(s.attendedWeight, 6);
      expect(s.bunkedWeight, 3);
      expect(s.cancelledWeight, 1);
      expect(s.onDutyWeight, 1);
      expect(s.currentPercentage, closeTo(66.666, 0.01));

      // Future week (Nov 16..20) = 5 slots -> T_sem = 9 + 5 = 14
      // floor(14 * 0.25) = 3 max absences -> 3 - 3 = 0 remaining safe bunks
      expect(s.futureScheduledWeight, 5);
      expect(s.totalSemesterWeight, 14);
      expect(s.maxAllowedAbsences, 3);
      expect(s.remainingSafeBunks, 0);

      // Recovery needed right now: ceil((75*9 - 100*6) / 25) = ceil(75/25) = 3
      expect(s.recoveryClassesNeeded, 3);
    });
  });

  group('HolidayService, OCR Parser, Background Actions & Widget Sync', () {
    test('loads bundled Indian holidays JSON for all 5 regions & toggles holiday',
        () async {
      final rawJson = await File(
        'assets/holidays/indian_holidays_2026_2027.json',
      ).readAsString();
      final service = HolidayService(
        db: helper,
        jsonLoader: () async => rawJson,
      );

      for (final code in const [
        'TN-IN',
        'KA-IN',
        'MH-IN',
        'DL-IN',
        'CENTRAL-IN',
      ]) {
        final count = await service.preloadHolidaysForRegion(code);
        expect(count, greaterThan(15));
      }

      // Toggle unexpected holiday ON and OFF
      final added = await service.toggleUnexpectedHoliday('2026-11-25');
      expect(added, isTrue);
      expect((await helper.getHoliday('2026-11-25'))?.type, HolidayType.custom);

      final removed = await service.toggleUnexpectedHoliday('2026-11-25');
      expect(removed, isFalse);
      expect(await helper.getHoliday('2026-11-25'), isNull);
    });

    test('parses fenced Gemini JSON timetable output cleanly', () {
      const sample = '''
```json
{
  "subjects": [
    { "short_code": "dbms", "name": "Database Systems", "is_lab": false },
    { "short_code": "os-lab", "name": "OS Lab", "is_lab": true }
  ],
  "slots": [
    { "day_of_week": 1, "start_time": "9:00", "end_time": "9:50", "slot_type": "CLASS", "subject_code": "DBMS", "period_weight": 1 },
    { "day_of_week": 1, "start_time": "10:00", "end_time": "10:50", "slot_type": "FREE", "subject_code": null, "period_weight": 1 },
    { "day_of_week": 2, "start_time": "14:00", "end_time": "15:40", "slot_type": "CLASS", "subject_code": "OS-LAB", "period_weight": 2 }
  ]
}
```
''';
      final parsed = OcrTimetableParser.parseTimetableJson(sample);
      expect(parsed.subjects.length, 2);
      expect(parsed.subjects.first.shortCode, 'DBMS');
      expect(parsed.slots.length, 3);
      expect(parsed.slots[1].slotType, SlotType.freeSession);
      expect(parsed.slots[1].subjectCode, isNull);
      expect(parsed.slots[2].periodWeight, 2);
    });

    test('background notification actions & widget bunk_now update SQLite',
        () async {
      await helper.saveSemesterConfig(
        const SemesterConfig(
          semesterName: 'BG Test',
          startDate: '2026-11-23',
          endDate: '2026-11-30',
          targetPercentage: 75.0,
          stateRegion: 'TN-IN',
        ),
      );
      final sub = await helper.insertSubject(
        const Subject(name: 'Networks', shortCode: 'CN', colorHex: '#00BBF9'),
      );
      // Friday = 5 (2026-11-27 is a Friday)
      final slot = await helper.insertSlot(
        TimetableSlot(
          dayOfWeek: 5,
          startTime: '09:00',
          endTime: '09:50',
          slotType: SlotType.classSession,
          subjectId: sub.id,
        ),
      );
      final task = await helper.insertTask(
        AcademicTask(
          title: 'CN Record',
          subjectId: sub.id,
          deadlineDatetime: '2026-11-28T17:00:00',
        ),
      );

      // Simulate ACTION_BUNK from notification
      await NotificationService.handleNotificationAction(
        NotificationResponse(
          notificationResponseType: NotificationResponseType.selectedNotificationAction,
          id: 1,
          actionId: actionBunk,
          payload: jsonEncode({
            'type': 'slot',
            'date': '2026-11-27',
            'slot_id': slot.id,
            'subject_id': sub.id,
          }),
        ),
        db: helper,
      );
      var logs = await helper.getLogsForDate('2026-11-27');
      expect(logs.single.status, AttendanceStatus.bunked);

      // Simulate ACTION_CANCELLED
      await NotificationService.handleNotificationAction(
        NotificationResponse(
          notificationResponseType: NotificationResponseType.selectedNotificationAction,
          id: 2,
          actionId: actionCancelled,
          payload: jsonEncode({
            'type': 'slot',
            'date': '2026-11-27',
            'slot_id': slot.id,
            'subject_id': sub.id,
          }),
        ),
        db: helper,
      );
      logs = await helper.getLogsForDate('2026-11-27');
      expect(logs.single.status, AttendanceStatus.cancelled);

      // Simulate ACTION_TASK_DONE
      await NotificationService.handleNotificationAction(
        NotificationResponse(
          notificationResponseType: NotificationResponseType.selectedNotificationAction,
          id: 3,
          actionId: actionTaskDone,
          payload: jsonEncode({'type': 'task', 'task_id': task.id}),
        ),
        db: helper,
      );
      final tasks = await helper.getAllTasks();
      expect(tasks.single.isCompleted, isTrue);

      // Simulate Widget "BUNK NOW" during active slot on Friday 2026-11-27 09:15
      final widgetService = WidgetSyncService(db: helper);
      final bunkedFromWidget = await widgetService.bunkActiveClassFromWidget(
        now: DateTime(2026, 11, 27, 9, 15),
      );
      expect(bunkedFromWidget, isTrue);
      logs = await helper.getLogsForDate('2026-11-27');
      expect(logs.single.status, AttendanceStatus.bunked);
    });
  });
}

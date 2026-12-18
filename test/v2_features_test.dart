import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:markd/core/database/db_helper.dart';
import 'package:markd/core/models/academic_task.dart';
import 'package:markd/core/models/attendance_log.dart';
import 'package:markd/core/models/attendance_stats.dart';
import 'package:markd/core/models/holiday.dart';
import 'package:markd/core/models/semester_config.dart';
import 'package:markd/core/models/subject.dart';
import 'package:markd/core/models/timetable_slot.dart';
import 'package:markd/core/providers/attendance_provider.dart';
import 'package:markd/core/providers/dynamic_island_provider.dart';
import 'package:markd/core/services/holiday_service.dart';
import 'package:markd/core/services/intro_audio_service.dart';
import 'package:markd/core/services/notification_service.dart';
import 'package:markd/core/utils/date_utils.dart';
import 'package:markd/ui/widgets/dynamic_island_banner.dart';
import 'package:markd/ui/widgets/markd_brand.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

Future<Database> _openLegacyV1Db() async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE semester_config (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            semester_name TEXT NOT NULL,
            start_date TEXT NOT NULL,
            end_date TEXT NOT NULL,
            target_percentage REAL NOT NULL DEFAULT 75.0,
            state_region TEXT NOT NULL DEFAULT 'TN-IN',
            include_saturdays INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.insert('semester_config', {
          'id': 1,
          'semester_name': 'Legacy Sem',
          'start_date': '2026-08-01',
          'end_date': '2026-12-01',
          'target_percentage': 75.0,
          'state_region': 'TN-IN',
          'include_saturdays': 0,
        });
      },
    ),
  );
  return db;
}

void main() {
  group('Task 1: DB v2 migration & timezone resolution', () {
    test('upgrades v1 semester_config idempotently without losing row data',
        () async {
      final db = await _openLegacyV1Db();
      await DatabaseHelper.upgradeSchema(db, 1, 2);
      // Verify idempotency on repeated call
      await DatabaseHelper.upgradeSchema(db, 1, 2);

      DatabaseHelper.instance.attachTestDatabase(db);
      final config = await DatabaseHelper.instance.getSemesterConfig();
      expect(config, isNotNull);
      expect(config!.semesterName, 'Legacy Sem');
      expect(config.timezoneId, 'Asia/Kolkata');

      await DatabaseHelper.instance.saveSemesterConfig(
        config.copyWith(timezoneId: 'America/New_York'),
      );
      final updated = await DatabaseHelper.instance.getSemesterConfig();
      expect(updated!.timezoneId, 'America/New_York');

      await DatabaseHelper.instance.closeDatabase();
      if (db.isOpen) await db.close();
    });

    test('resolves wall-clock DateTime in target timezone with safe fallback',
        () {
      tz_data.initializeTimeZones();
      final utc = DateTime.utc(2026, 11, 27, 15, 30);
      final ny = AppDateUtils.nowInTimezone('America/New_York', clockUtc: utc);
      expect(ny.year, 2026);
      expect(ny.month, 11);
      expect(ny.day, 27);
      expect(ny.hour, 10);
      expect(ny.minute, 30);

      final tokyo = AppDateUtils.nowInTimezone('Asia/Tokyo', clockUtc: utc);
      expect(tokyo.day, 28);
      expect(tokyo.hour, 0);
      expect(tokyo.minute, 30);

      final fallback = AppDateUtils.nowInTimezone(
        'Invalid/Zone',
        clockUtc: utc,
      );
      expect(fallback.isUtc, isFalse);
    });
  });

  group('Task 2: Global Holidays & Timezone Detection', () {
    test('loads world_holidays_2026_2027.json across all global regions & maps device timezones',
        () async {
      final rawJson = await File(
        'assets/holidays/world_holidays_2026_2027.json',
      ).readAsString();
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: DatabaseHelper.createSchema,
        ),
      );
      DatabaseHelper.instance.attachTestDatabase(db);

      final service = HolidayService(
        db: DatabaseHelper.instance,
        jsonLoader: () async => rawJson,
      );

      expect(HolidayService.supportedRegions.length, greaterThanOrEqualTo(16));
      for (final region in HolidayService.supportedRegions) {
        final count = await service.preloadHolidaysForRegion(region.code);
        expect(count, greaterThanOrEqualTo(8), reason: 'Region ${region.code}');
      }

      final usDetect = HolidayService.detectRegionAndTimezone('America/New_York');
      expect(usDetect.regionCode, 'US');
      expect(usDetect.timezoneId, 'America/New_York');

      final jpDetect = HolidayService.detectRegionAndTimezone('Asia/Tokyo');
      expect(jpDetect.regionCode, 'JP');

      final gbDetect = HolidayService.detectRegionAndTimezone('Europe/London');
      expect(gbDetect.regionCode, 'GB');

      await DatabaseHelper.instance.closeDatabase();
      if (db.isOpen) await db.close();
    });

    test('imports nationwide global=true holidays from date.nager.at and falls back offline',
        () async {
      final rawJson = await File(
        'assets/holidays/world_holidays_2026_2027.json',
      ).readAsString();
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: DatabaseHelper.createSchema,
        ),
      );
      DatabaseHelper.instance.attachTestDatabase(db);
      await DatabaseHelper.instance.upsertHoliday(
        const Holiday(
          date: '2026-09-09',
          title: 'Campus Strike',
          type: HolidayType.custom,
        ),
      );

      final mockClient = MockClient((req) async {
        if (req.url.path.contains('/2026/')) {
          return http.Response(
            jsonEncode([
              {
                'date': '2026-07-04',
                'localName': 'Independence Day',
                'name': 'Independence Day',
                'global': true,
              },
              {
                'date': '2026-03-31',
                'localName': 'State Only Day',
                'name': 'State Only Day',
                'global': false,
              },
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      final service = HolidayService(
        db: DatabaseHelper.instance,
        jsonLoader: () async => rawJson,
      );
      final count = await service.preloadHolidaysForRegion(
        'US',
        tryOnline: true,
        client: mockClient,
      );
      expect(count, 1);

      final allHolidays = await DatabaseHelper.instance.getAllHolidays();
      expect(allHolidays.any((h) => h.date == '2026-07-04'), isTrue);
      expect(allHolidays.any((h) => h.date == '2026-03-31'), isFalse);
      // Preserves custom holiday
      expect(allHolidays.any((h) => h.date == '2026-09-09'), isTrue);

      // Offline fallback preserves bundled US holidays when network errors
      final failingClient = MockClient((_) async => http.Response('err', 500));
      final fallbackCount = await service.preloadHolidaysForRegion(
        'US',
        tryOnline: true,
        client: failingClient,
      );
      expect(fallbackCount, greaterThanOrEqualTo(8));

      await DatabaseHelper.instance.closeDatabase();
      if (db.isOpen) await db.close();
    });
  });

  group('Task 3: markD Branding, Intro Overlay & Loading Canvas', () {
    testWidgets(
        'MarkDIntroOverlay shows markD without Replay button and skips on tap',
        (tester) async {
      var completedCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MarkDIntroOverlay(
              onCompleted: () => completedCount++,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1600));

      expect(find.text('markD'), findsOneWidget);
      expect(find.text('Replay'), findsNothing);
      expect(find.textContaining('Replay'), findsNothing);

      // Tapping anywhere skips immediately and calls onCompleted once.
      await tester.tap(find.byType(MarkDIntroOverlay));
      await tester.pump();
      expect(completedCount, 1);

      await tester.pump(const Duration(seconds: 2));
      expect(completedCount, 1);
    });

    testWidgets(
        'MarkDLoadingIndicator animates cleanly and IntroAudioService is safe offline',
        (tester) async {
      await IntroAudioService.playIntroChime();
      await IntroAudioService.stopIntroChime();

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: MarkDLoadingIndicator(
                width: 240,
                label: 'PREPARING MARKD...',
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 2));

      expect(find.byType(MarkDLoadingIndicator), findsOneWidget);
      expect(find.text('PREPARING MARKD...'), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
    });
  });

  group('Task 4: In-App Fluid Dynamic Island', () {
    test('ranks alerts properly, drops bunked slot cleanly, and respects dismiss', () {
      const subject = Subject(
        id: 1,
        name: 'Operating Systems',
        shortCode: 'OS',
        colorHex: '#FFFFFF',
      );
      const classSlot = TimetableSlot(
        id: 10,
        dayOfWeek: 5,
        startTime: '11:00',
        endTime: '12:00',
        slotType: SlotType.classSession,
        subjectId: 1,
      );
      final urgentTask = AcademicTask(
        id: 77,
        title: 'OS Lab Sheet',
        subjectId: 1,
        deadlineDatetime: '2026-11-27T12:30:00',
      );
      final now = DateTime(2026, 11, 27, 11, 15);
      final config = SemesterConfig(
        semesterName: 'Sem',
        startDate: '2026-08-01',
        endDate: '2026-12-31',
      );

      OverallAttendanceStats makeStats({AttendanceStatus? logStatus}) {
        final active = ActiveSlotInfo(
          slot: classSlot,
          dateYmd: '2026-11-27',
          isCurrentlyActive: true,
          remainingDuration: const Duration(minutes: 45),
          subject: subject,
          logStatus: logStatus,
        );
        return OverallAttendanceStats(
          config: config,
          subjects: [
            SubjectAttendanceStats(
              subject: subject,
              attendedWeight: 18,
              conductedWeight: 20,
              bunkedWeight: 2,
              cancelledWeight: 0,
              onDutyWeight: 0,
              futureScheduledWeight: 5,
              totalSemesterWeight: 25,
              currentPercentage: 90.0,
              maxAllowedAbsences: 6,
              remainingSafeBunks: 4,
              estimatedSafeDays: 2.0,
              recoveryClassesNeeded: 0,
              targetPercentage: 75,
              hasUpcomingTaskSoon: true,
            ),
          ],
          attendedWeight: 18,
          conductedWeight: 20,
          bunkedWeight: 2,
          futureScheduledWeight: 5,
          totalSemesterWeight: 25,
          overallPercentage: 90.0,
          maxAllowedAbsences: 6,
          remainingSafeBunks: 4,
          estimatedSafeDays: 2.0,
          recoveryClassesNeeded: 0,
          dailySummaries: const {},
          weeklyTrends: const [],
          activeOrNextSlot: active,
          nextDeadline: urgentTask,
          totalScheduledDaysElapsed: 20,
          totalScheduledDaysRemaining: 5,
        );
      }

      // 1. Active non-bunked class takes top priority over 75m task deadline
      final activePayload = DynamicIslandController.computeActivePayload(
        dash: AppDashboardState(
          isOnboarded: true,
          stats: makeStats(logStatus: AttendanceStatus.present),
          subjects: const [subject],
          slots: const [classSlot],
          tasks: [urgentTask],
        ),
        now: now,
        dismissedKeys: const {},
      );
      expect(activePayload.priority, DynamicIslandPriority.classAlert);
      expect(activePayload.compactLabel, 'OS');

      // 2. Once marked BUNKED, slot drops out so urgent task surfaces cleanly
      final bunkedPayload = DynamicIslandController.computeActivePayload(
        dash: AppDashboardState(
          isOnboarded: true,
          stats: makeStats(logStatus: AttendanceStatus.bunked),
          subjects: const [subject],
          slots: const [classSlot],
          tasks: [urgentTask],
        ),
        now: now,
        dismissedKeys: const {},
      );
      expect(bunkedPayload.priority, DynamicIslandPriority.taskDue);
      expect(bunkedPayload.compactLabel, 'DUE');

      // 3. Dismissing task falls back cleanly to Idle Standby pill
      final idlePayload = DynamicIslandController.computeActivePayload(
        dash: AppDashboardState(
          isOnboarded: true,
          stats: makeStats(logStatus: AttendanceStatus.bunked),
          subjects: const [subject],
          slots: const [classSlot],
          tasks: [urgentTask],
        ),
        now: now,
        dismissedKeys: {bunkedPayload.alertKey},
      );
      expect(idlePayload.priority, DynamicIslandPriority.idle);
      expect(idlePayload.compactLabel, 'markD');
    });

    testWidgets(
        'DynamicIslandBanner expands on tap to expose Mark Bunked, Cancel, Dismiss actions',
        (tester) async {
      final now = DateTime.now();
      final todayYmd = AppDateUtils.formatYmd(now);
      final weekday = now.weekday == 7 ? 1 : now.weekday;
      late Database db;
      await tester.runAsync(() async {
        sqfliteFfiInit();
        SharedPreferences.setMockInitialValues({});
        db = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: 2,
            onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
            onCreate: DatabaseHelper.createSchema,
          ),
        );
        DatabaseHelper.instance.attachTestDatabase(db);
        await DatabaseHelper.instance.saveSemesterConfig(
          SemesterConfig(
            semesterName: 'Even Sem',
            startDate: '2026-01-01',
            endDate: '${now.year + 1}-12-31',
            includeSaturdays: true,
          ),
        );
        final sub = await DatabaseHelper.instance.insertSubject(
          const Subject(
            name: 'Compiler Design',
            shortCode: 'CD',
            colorHex: '#FFFFFF',
          ),
        );
        await DatabaseHelper.instance.insertSlot(
          TimetableSlot(
            dayOfWeek: weekday,
            startTime: '00:00',
            endTime: '23:59',
            slotType: SlotType.classSession,
            subjectId: sub.id,
          ),
        );
        await DatabaseHelper.instance.insertTask(
          AcademicTask(
            title: 'Lexer Proof',
            subjectId: sub.id,
            deadlineDatetime: '${todayYmd}T23:59:00',
          ),
        );
      });

      final container = ProviderContainer();
      await tester.runAsync(() => container.read(appStateProvider.future));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: SafeArea(
                child: Column(
                  children: [
                    DynamicIslandBanner(),
                    Expanded(child: SizedBox.expand()),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      if (now.weekday != DateTime.sunday) {
        expect(find.text('CD'), findsOneWidget);
        await tester.tap(find.byType(DynamicIslandBanner));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.text('Mark Bunked'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);
        expect(find.text('Dismiss'), findsOneWidget);

        await tester.tap(find.text('Dismiss'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('Mark Bunked'), findsNothing);
      }

      container.dispose();
      await tester.runAsync(() async {
        await DatabaseHelper.instance.closeDatabase();
        if (db.isOpen) await db.close();
      });
    });

    test('toTargetTzWallClock avoids double timezone shifting across regions', () {
      tz_data.initializeTimeZones();
      final nyLoc = tz.getLocation('America/New_York');
      final tokyoLoc = tz.getLocation('Asia/Tokyo');
      final nyWall = DateTime(2026, 11, 27, 9, 15, 0);

      final scheduled = NotificationService.toTargetTzWallClock(nyWall, nyLoc);
      expect(scheduled.year, 2026);
      expect(scheduled.month, 11);
      expect(scheduled.day, 27);
      expect(scheduled.hour, 9);
      expect(scheduled.minute, 15);
      expect(scheduled.location.name, 'America/New_York');

      final tokyoScheduled = NotificationService.toTargetTzWallClock(
        DateTime(2026, 11, 28, 0, 30),
        tokyoLoc,
      );
      expect(tokyoScheduled.hour, 0);
      expect(tokyoScheduled.minute, 30);
    });

    test('DynamicIslandController retains transient toast across 5s clock ticks',
        () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Force subscription to dynamicIslandProvider so listener stays mounted
      final sub = container.listen(dynamicIslandProvider, (_, _) {});
      addTearDown(sub.close);

      container.read(dynamicIslandProvider.notifier).showTransient(
            title: 'Synced Holidays',
            compactLabel: 'SYNC',
            duration: const Duration(seconds: 4),
          );
      expect(
        container.read(dynamicIslandProvider).priority,
        DynamicIslandPriority.transient,
      );

      // Invalidate clockTickProvider (simulating 5s tick) — must not cancel timer!
      container.invalidate(clockTickProvider);
      expect(
        container.read(dynamicIslandProvider).priority,
        DynamicIslandPriority.transient,
      );
      expect(container.read(dynamicIslandProvider).compactLabel, 'SYNC');
    });

    test('non-bundled country offline returns 0 without overwriting SQLite with Indian holidays',
        () async {
      final rawJson = await File(
        'assets/holidays/world_holidays_2026_2027.json',
      ).readAsString();
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: DatabaseHelper.createSchema,
        ),
      );
      DatabaseHelper.instance.attachTestDatabase(db);
      await DatabaseHelper.instance.upsertHoliday(
        const Holiday(
          date: '2026-09-07',
          title: 'Independence Day of Brazil',
          type: HolidayType.government,
        ),
      );

      final service = HolidayService(
        db: DatabaseHelper.instance,
        jsonLoader: () async => rawJson,
      );
      final failingClient = MockClient((_) async => http.Response('err', 503));
      final count = await service.preloadHolidaysForRegion(
        'BR',
        tryOnline: true,
        client: failingClient,
      );
      expect(count, 0);
      final kept = await DatabaseHelper.instance.getAllHolidays();
      expect(kept.length, 1);
      expect(kept.first.date, '2026-09-07');

      await DatabaseHelper.instance.closeDatabase();
      if (db.isOpen) await db.close();
    });
  });
}

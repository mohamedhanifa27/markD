import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../database/db_helper.dart';
import '../models/academic_task.dart';
import '../models/attendance_log.dart';
import '../models/attendance_stats.dart';
import '../models/holiday.dart';
import '../models/semester_config.dart';
import '../models/subject.dart';
import '../models/timetable_slot.dart';
import '../services/auto_attendance_engine.dart';
import '../services/holiday_service.dart';
import '../services/notification_service.dart';
import '../services/preferences_service.dart';
import '../services/widget_sync_service.dart';
import '../utils/date_utils.dart';

class DraftSubject {
  const DraftSubject({
    required this.tempId,
    required this.name,
    required this.shortCode,
    required this.colorHex,
    this.isLab = false,
  });

  final String tempId;
  final String name;
  final String shortCode;
  final String colorHex;
  final bool isLab;
}

class DraftTimetableSlot {
  const DraftTimetableSlot({
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    required this.slotType,
    this.subjectTempId,
    this.periodWeight = 1,
  });

  final int dayOfWeek;
  final String startTime;
  final String endTime;
  final SlotType slotType;
  final String? subjectTempId;
  final int periodWeight;
}

class AppDashboardState {
  const AppDashboardState({
    required this.isOnboarded,
    this.stats,
    this.subjects = const [],
    this.slots = const [],
    this.holidays = const [],
    this.logs = const [],
    this.tasks = const [],
    this.geminiApiKey = '',
  });

  final bool isOnboarded;
  final OverallAttendanceStats? stats;
  final List<Subject> subjects;
  final List<TimetableSlot> slots;
  final List<Holiday> holidays;
  final List<AttendanceLog> logs;
  final List<AcademicTask> tasks;
  final String geminiApiKey;

  Map<int, Subject> get subjectsById => {
        for (final s in subjects)
          if (s.id != null) s.id!: s,
      };

  Map<String, Holiday> get holidaysByDate => {
        for (final h in holidays) h.date: h,
      };
}

final appStateProvider =
    AsyncNotifierProvider<AppStateController, AppDashboardState>(
  AppStateController.new,
);

/// Emits every 5 seconds so live countdowns, Dynamic Island, and midnight rollover stay fluid.
final clockTickProvider = StreamProvider<DateTime>((ref) {
  return Stream<DateTime>.periodic(
    const Duration(seconds: 5),
    (_) => DateTime.now(),
  );
});

class AppStateController extends AsyncNotifier<AppDashboardState> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  final AutoAttendanceEngine _engine = AutoAttendanceEngine();
  final HolidayService _holidayService = HolidayService();
  final PreferencesService _prefs = PreferencesService.instance;
  Timer? _midnightTimer;
  Timer? _alarmSyncTimer;
  int _syncEpoch = 0;

  @override
  Future<AppDashboardState> build() async {
    ref.onDispose(() {
      _midnightTimer?.cancel();
      _alarmSyncTimer?.cancel();
    });
    _scheduleMidnightRollover();
    return _loadAndReconcile(syncSideEffects: true);
  }

  void _scheduleMidnightRollover([String? timezoneId]) {
    _midnightTimer?.cancel();
    final now = AppDateUtils.nowInTimezone(timezoneId);
    final nextMidnight = DateTime(now.year, now.month, now.day + 1, 0, 1);
    final delay = nextMidnight.difference(now);
    _midnightTimer = Timer(delay, () async {
      if (!ref.mounted) return;
      await refreshAndReconcile();
      if (!ref.mounted) return;
      _scheduleMidnightRollover(state.value?.stats?.config.timezoneId);
    });
  }

  Future<AppDashboardState> _loadAndReconcile({
    bool syncSideEffects = false,
  }) async {
    final bootResults = await Future.wait<dynamic>([
      _db.getSemesterConfig(),
      _prefs.getGeminiApiKey(),
    ]);
    final config = bootResults[0] as SemesterConfig?;
    final apiKey = bootResults[1] as String;
    if (config == null) {
      return AppDashboardState(isOnboarded: false, geminiApiKey: apiKey);
    }

    final now = AppDateUtils.nowInTimezone(config.timezoneId);
    await _engine.reconcileAttendance(now: now);
    unawaited(_prefs.setLastReconciledDate(AppDateUtils.formatYmd(now)));

    final snapshot = await _engine.computeDashboardSnapshot(now: now);
    if (snapshot == null) {
      return AppDashboardState(isOnboarded: false, geminiApiKey: apiKey);
    }

    if (syncSideEffects) {
      _dispatchBackgroundSync(snapshot, now);
    }

    return AppDashboardState(
      isOnboarded: true,
      stats: snapshot.stats,
      subjects: snapshot.subjects,
      slots: snapshot.slots,
      holidays: snapshot.holidays,
      logs: snapshot.logs,
      tasks: snapshot.tasks,
      geminiApiKey: apiKey,
    );
  }

  void _dispatchBackgroundSync(DashboardSnapshot snapshot, DateTime now) {
    final epoch = ++_syncEpoch;
    unawaited(
      WidgetSyncService.instance.syncWidgetFromStats(
        snapshot.stats,
        now: now,
      ),
    );
    _alarmSyncTimer?.cancel();
    _alarmSyncTimer = Timer(const Duration(milliseconds: 250), () {
      if (epoch != _syncEpoch) return;
      unawaited(
        NotificationService.instance.rescheduleAllAlarms(
          now: now,
          precomputedStats: snapshot.stats,
          precomputedSlots: snapshot.slots,
          precomputedHolidays: snapshot.holidays,
          precomputedTasks: snapshot.tasks,
        ),
      );
    });
  }

  Future<void> refreshAndReconcile({bool syncSideEffects = true}) async {
    final loaded = await _loadAndReconcile(syncSideEffects: syncSideEffects);
    if (!ref.mounted) return;
    state = AsyncData(loaded);
  }

  Future<void> completeOnboarding({
    required SemesterConfig config,
    required List<DraftSubject> draftSubjects,
    required List<DraftTimetableSlot> draftSlots,
  }) async {
    state = const AsyncLoading();
    try {
      await _db.resetSemesterData();
    await _db.saveSemesterConfig(config);

    final tempToDbId = <String, int>{};
    for (final ds in draftSubjects) {
      final inserted = await _db.insertSubject(
        Subject(
          name: ds.name.trim(),
          shortCode: ds.shortCode.trim().toUpperCase(),
          colorHex: ds.colorHex,
          isLab: ds.isLab,
        ),
      );
      if (inserted.id != null) {
        tempToDbId[ds.tempId] = inserted.id!;
      }
    }

    final slotsToSave = <TimetableSlot>[];
    for (final slot in draftSlots) {
      final subId = slot.subjectTempId != null
          ? tempToDbId[slot.subjectTempId!]
          : null;
      if (slot.slotType == SlotType.classSession && subId == null) {
        continue;
      }
      slotsToSave.add(
        TimetableSlot(
          dayOfWeek: slot.dayOfWeek,
          startTime: slot.startTime,
          endTime: slot.endTime,
          slotType: slot.slotType,
          subjectId: slot.slotType == SlotType.freeSession ? null : subId,
          periodWeight: slot.periodWeight,
        ),
      );
    }
    await _db.replaceAllSlots(slotsToSave);
    await _holidayService.preloadHolidaysForRegion(config.stateRegion);
    await _prefs.setOnboardingDone(true);

      final loaded = await _loadAndReconcile(syncSideEffects: true);
      state = AsyncData(loaded);
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<List<AcademicTask>> getBunkGuardTasks(
    String dateYmd,
    int? subjectId,
  ) {
    return _engine.getBunkGuardBlockingTasks(
      dateYmd: dateYmd,
      subjectId: subjectId,
    );
  }

  Future<void> setSlotAttendanceStatus({
    required String dateYmd,
    required int slotId,
    required int subjectId,
    required AttendanceStatus status,
  }) async {
    await _db.setAttendanceStatus(
      date: dateYmd,
      slotId: slotId,
      subjectId: subjectId,
      status: status,
      isAutoMarked: false,
    );
    await refreshAndReconcile(syncSideEffects: true);
  }

  Future<bool> toggleUnexpectedHoliday(
    String dateYmd, {
    String title = 'Unexpected Holiday',
  }) async {
    final isNowHoliday = await _holidayService.toggleUnexpectedHoliday(
      dateYmd,
      title: title,
    );
    await refreshAndReconcile(syncSideEffects: true);
    return isNowHoliday;
  }

  Future<void> addTask(AcademicTask task) async {
    await _db.insertTask(task);
    await refreshAndReconcile(syncSideEffects: true);
  }

  Future<void> toggleTaskCompleted(int taskId, bool completed) async {
    await _db.markTaskCompleted(taskId, completed: completed);
    await refreshAndReconcile(syncSideEffects: true);
  }

  Future<void> deleteTask(int taskId) async {
    await _db.deleteTask(taskId);
    await refreshAndReconcile(syncSideEffects: true);
  }

  Future<void> updateSemesterConfig(
    SemesterConfig updated, {
    bool reloadHolidays = false,
    bool tryOnlineHolidays = false,
  }) async {
    await _db.saveSemesterConfig(updated);
    if (reloadHolidays) {
      await _holidayService.preloadHolidaysForRegion(
        updated.stateRegion,
        tryOnline: tryOnlineHolidays,
      );
    }
    await refreshAndReconcile(syncSideEffects: true);
  }

  Future<int> syncHolidaysOnline(String regionCode) async {
    final count = await _holidayService.preloadHolidaysForRegion(
      regionCode,
      tryOnline: true,
    );
    await refreshAndReconcile(syncSideEffects: true);
    return count;
  }

  Future<void> addSubject(Subject subject) async {
    await _db.insertSubject(subject);
    await refreshAndReconcile(syncSideEffects: false);
  }

  Future<void> deleteSubject(int id) async {
    await _db.deleteSubject(id);
    await refreshAndReconcile(syncSideEffects: true);
  }

  Future<void> addTimetableSlot(TimetableSlot slot) async {
    await _db.insertSlot(slot);
    await refreshAndReconcile(syncSideEffects: true);
  }

  Future<void> deleteTimetableSlot(int id) async {
    await _db.deleteSlot(id);
    await refreshAndReconcile(syncSideEffects: true);
  }

  Future<void> setGeminiApiKey(String key) async {
    await _prefs.setGeminiApiKey(key);
    final current = state.value;
    if (current != null) {
      state = AsyncData(
        AppDashboardState(
          isOnboarded: current.isOnboarded,
          stats: current.stats,
          subjects: current.subjects,
          slots: current.slots,
          holidays: current.holidays,
          logs: current.logs,
          tasks: current.tasks,
          geminiApiKey: key.trim(),
        ),
      );
    }
  }

  Future<File> exportDatabaseBackup() async {
    final dir = await getTemporaryDirectory();
    final stamp = AppDateUtils.formatYmd(DateTime.now());
    final outPath = p.join(dir.path, 'markd_backup_$stamp.db');
    final exported = await _db.exportDatabaseCopy(outPath);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(exported.path)],
        text: 'markD SQLite Attendance Backup ($stamp)',
      ),
    );
    return exported;
  }

  Future<void> resetSemester() async {
    state = const AsyncLoading();
    try {
      await _db.resetSemesterData();
      await _prefs.setOnboardingDone(false);
      await WidgetSyncService.instance.syncWidgetFromDatabase();
      final apiKey = await _prefs.getGeminiApiKey();
      state = AsyncData(
        AppDashboardState(isOnboarded: false, geminiApiKey: apiKey),
      );
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }
}

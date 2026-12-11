import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';

import '../database/db_helper.dart';
import '../models/attendance_log.dart';
import '../models/attendance_stats.dart';
import '../utils/date_utils.dart';
import 'auto_attendance_engine.dart';

const String androidWidgetQualifiedName =
    'com.autobunk.seventyfive.AutoBunkWidgetProvider';

@pragma('vm:entry-point')
Future<void> homeWidgetBackgroundCallback(Uri? uri) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (uri == null) return;
  if (uri.host == 'bunk_now') {
    await WidgetSyncService.instance.bunkActiveClassFromWidget();
  } else if (uri.host == 'refresh') {
    await WidgetSyncService.instance.syncWidgetFromDatabase();
  }
}

class WidgetSyncService {
  WidgetSyncService({DatabaseHelper? db})
      : _db = db ?? DatabaseHelper.instance;

  static final WidgetSyncService instance = WidgetSyncService();

  final DatabaseHelper _db;

  Future<void> initialize() async {
    if (kIsWeb || !Platform.isAndroid) return;
    await HomeWidget.registerInteractivityCallback(homeWidgetBackgroundCallback);
  }

  /// Marks the currently active class slot as `'BUNKED'` in SQLite and pushes
  /// an immediate update to the native Android Home Screen Widget.
  Future<bool> bunkActiveClassFromWidget({DateTime? now}) async {
    final config = now == null ? await _db.getSemesterConfig() : null;
    final current = now ?? AppDateUtils.nowInTimezone(config?.timezoneId);
    final engine = AutoAttendanceEngine(db: _db);
    await engine.reconcileAttendance(now: current);
    final stats = await engine.computeOverallStats(now: current);
    if (stats == null) return false;

    final active = stats.activeOrNextSlot;
    if (active != null &&
        active.slot.isClass &&
        active.slot.id != null &&
        active.slot.subjectId != null) {
      await _db.setAttendanceStatus(
        date: active.dateYmd,
        slotId: active.slot.id!,
        subjectId: active.slot.subjectId!,
        status: AttendanceStatus.bunked,
        isAutoMarked: false,
      );
      await syncWidgetFromDatabase(now: current);
      return true;
    }

    await syncWidgetFromDatabase(now: current);
    return false;
  }

  /// Saves live stats into SharedPreferences via [HomeWidget.saveWidgetData]
  /// and broadcasts a widget update to [AutoBunkWidgetProvider].
  Future<void> syncWidgetFromDatabase({
    DateTime? now,
    bool pushNativeUpdate = true,
  }) async {
    final config = now == null ? await _db.getSemesterConfig() : null;
    final current = now ?? AppDateUtils.nowInTimezone(config?.timezoneId);
    final engine = AutoAttendanceEngine(db: _db);
    final stats = await engine.computeOverallStats(now: current);
    await syncWidgetFromStats(
      stats,
      now: current,
      pushNativeUpdate: pushNativeUpdate,
    );
  }

  /// Saves already-computed stats without re-querying SQLite.
  Future<void> syncWidgetFromStats(
    OverallAttendanceStats? stats, {
    DateTime? now,
    bool pushNativeUpdate = true,
  }) async {
    final current = now ?? DateTime.now();
    final payload = buildWidgetPayload(stats, now: current);

    if (!pushNativeUpdate || kIsWeb || !Platform.isAndroid) {
      return;
    }

    final pctStatus = stats == null
        ? 'safe'
        : stats.isBelowTarget
            ? 'danger'
            : stats.overallPercentage < stats.config.targetPercentage + 5.0
                ? 'warn'
                : 'safe';

    await Future.wait([
      HomeWidget.saveWidgetData<String>(
        'overall_percentage',
        payload.overallPercentage,
      ),
      HomeWidget.saveWidgetData<bool>(
        'is_above_target',
        payload.isAboveTarget,
      ),
      HomeWidget.saveWidgetData<String>(
        'pct_status',
        pctStatus,
      ),
      HomeWidget.saveWidgetData<String>(
        'safe_bunks_left',
        payload.safeBunksLeft,
      ),
      HomeWidget.saveWidgetData<String>(
        'active_slot_label',
        payload.activeSlotLabel,
      ),
      HomeWidget.saveWidgetData<String>(
        'next_deadline_label',
        payload.nextDeadlineLabel,
      ),
    ]);

    await HomeWidget.updateWidget(
      qualifiedAndroidName: androidWidgetQualifiedName,
    );
  }

  static ({
    String overallPercentage,
    bool isAboveTarget,
    String safeBunksLeft,
    String activeSlotLabel,
    String nextDeadlineLabel,
  }) buildWidgetPayload(
    OverallAttendanceStats? stats, {
    required DateTime now,
  }) {
    if (stats == null) {
      return (
        overallPercentage: '--.-%',
        isAboveTarget: true,
        safeBunksLeft: 'Setup semester in markD',
        activeSlotLabel: 'IDLE • NO TIMETABLE',
        nextDeadlineLabel: 'Open markD to initialize',
      );
    }

    final pctStr = '${stats.overallPercentage.toStringAsFixed(1)}%';
    final aboveTarget = !stats.isBelowTarget;

    final safeBunksLabel = stats.remainingSafeBunks > 0
        ? '${stats.remainingSafeBunks} Safe Bunks Left'
        : stats.recoveryClassesNeeded > 0
            ? 'Recover ${stats.recoveryClassesNeeded} Classes'
            : '0 Safe Bunks Buffer';

    final active = stats.activeOrNextSlot;
    final String activeLabel;
    if (active == null) {
      activeLabel = 'NO MORE CLASSES TODAY';
    } else if (active.slot.isFree) {
      activeLabel = active.isCurrentlyActive
          ? 'FREE SESSION (${active.slot.startTime} - ${active.slot.endTime})'
          : 'NEXT FREE (${active.slot.startTime})';
    } else {
      final code = active.subject?.shortCode ?? 'CLASS';
      final prefix = active.isCurrentlyActive ? 'NOW' : 'NEXT';
      final suffix = active.logStatus == AttendanceStatus.bunked
          ? ' [BUNKED]'
          : '';
      activeLabel =
          '$prefix: $code (${active.slot.startTime} - ${active.slot.endTime})$suffix';
    }

    final task = stats.nextDeadline;
    final String deadlineLabel;
    if (task == null) {
      deadlineLabel = 'No Pending Deadlines';
    } else {
      final remaining = task.deadline.difference(now);
      final countdown = AppDateUtils.formatCountdown(remaining);
      deadlineLabel = '${task.title} • Due in $countdown';
    }

    return (
      overallPercentage: pctStr,
      isAboveTarget: aboveTarget,
      safeBunksLeft: safeBunksLabel,
      activeSlotLabel: activeLabel,
      nextDeadlineLabel: deadlineLabel,
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/academic_task.dart';
import '../models/attendance_log.dart';
import '../models/attendance_stats.dart';
import '../theme/app_theme.dart';
import '../utils/date_utils.dart';
import 'attendance_provider.dart';

enum DynamicIslandPriority {
  transient,
  classAlert,
  freeNudge,
  taskDue,
  idle,
}

class DynamicIslandUndoAction {
  const DynamicIslandUndoAction({
    required this.dateYmd,
    required this.slotId,
    required this.subjectId,
    required this.revertStatus,
  });

  final String dateYmd;
  final int slotId;
  final int subjectId;
  final AttendanceStatus revertStatus;
}

class DynamicIslandPayload {
  const DynamicIslandPayload({
    required this.alertKey,
    required this.priority,
    required this.badgeColor,
    required this.compactLabel,
    required this.compactTrailing,
    required this.title,
    required this.subtitle,
    this.subjectPercentage,
    this.safeBunksLeft,
    this.isExpanded = false,
    this.activeSlot,
    this.activeTask,
    this.undoAction,
  });

  final String alertKey;
  final DynamicIslandPriority priority;
  final Color badgeColor;
  final String compactLabel;
  final String compactTrailing;
  final String title;
  final String subtitle;
  final double? subjectPercentage;
  final int? safeBunksLeft;
  final bool isExpanded;
  final ActiveSlotInfo? activeSlot;
  final AcademicTask? activeTask;
  final DynamicIslandUndoAction? undoAction;

  bool get isActionableAlert =>
      priority != DynamicIslandPriority.idle &&
      priority != DynamicIslandPriority.transient;

  DynamicIslandPayload copyWith({bool? isExpanded}) {
    return DynamicIslandPayload(
      alertKey: alertKey,
      priority: priority,
      badgeColor: badgeColor,
      compactLabel: compactLabel,
      compactTrailing: compactTrailing,
      title: title,
      subtitle: subtitle,
      subjectPercentage: subjectPercentage,
      safeBunksLeft: safeBunksLeft,
      isExpanded: isExpanded ?? this.isExpanded,
      activeSlot: activeSlot,
      activeTask: activeTask,
      undoAction: undoAction,
    );
  }
}

class TransientIslandEvent {
  const TransientIslandEvent({
    required this.compactLabel,
    required this.compactTrailing,
    required this.title,
    required this.subtitle,
    required this.badgeColor,
    required this.expiresAt,
    this.undoAction,
  });

  final String compactLabel;
  final String compactTrailing;
  final String title;
  final String subtitle;
  final Color badgeColor;
  final DateTime expiresAt;
  final DynamicIslandUndoAction? undoAction;
}

/// Tracks whether a visible [DynamicIslandBanner] is currently mounted so
/// global helpers such as `showAppleToast` can route feedback cleanly.
class DynamicIslandRegistry {
  DynamicIslandRegistry._();
  static int mountedBannerCount = 0;
  static bool get isMounted => mountedBannerCount > 0;
}

final dynamicIslandProvider =
    NotifierProvider<DynamicIslandController, DynamicIslandPayload>(
  DynamicIslandController.new,
);

class DynamicIslandController extends Notifier<DynamicIslandPayload> {
  final Set<String> _dismissedKeys = <String>{};
  TransientIslandEvent? _transient;
  Timer? _transientTimer;
  bool _isExpanded = false;

  @override
  DynamicIslandPayload build() {
    ref.onDispose(() {
      _transientTimer?.cancel();
      _transientTimer = null;
    });

    // Listen instead of watching so 5s clock ticks rebuild payload in-place
    // via state assignment rather than invalidating the notifier & cancelling
    // active transient timers.
    ref.listen<AsyncValue<AppDashboardState>>(
      appStateProvider,
      (_, _) => _rebuild(),
    );
    ref.listen<AsyncValue<DateTime>>(
      clockTickProvider,
      (_, _) => _rebuild(),
    );

    final dash = ref.read(appStateProvider).value;
    final now = AppDateUtils.nowInTimezone(dash?.stats?.config.timezoneId);
    final wallNow = DateTime.now();
    if (_transient != null && wallNow.isAfter(_transient!.expiresAt)) {
      _transient = null;
      _isExpanded = false;
    }

    return computeActivePayload(
      dash: dash,
      now: now,
      dismissedKeys: _dismissedKeys,
      transient: _transient,
      isExpanded: _isExpanded,
    );
  }

  static Color _statusColor(OverallAttendanceStats stats, double? subjectPct) {
    final target = stats.config.targetPercentage;
    final pct = subjectPct ?? stats.overallPercentage;
    if (stats.conductedWeight == 0 && subjectPct == null) {
      return AppTheme.inkWhite;
    }
    if (pct + 1e-9 < target) return AppTheme.dangerRed;
    if (pct < target + 5.0) return AppTheme.warnOrange;
    return AppTheme.safeGreen;
  }

  @visibleForTesting
  static DynamicIslandPayload computeActivePayload({
    required AppDashboardState? dash,
    required DateTime now,
    required Set<String> dismissedKeys,
    TransientIslandEvent? transient,
    bool isExpanded = false,
  }) {
    if (transient != null) {
      return DynamicIslandPayload(
        alertKey: 'transient:${transient.title}:${transient.expiresAt.millisecondsSinceEpoch}',
        priority: DynamicIslandPriority.transient,
        badgeColor: transient.badgeColor,
        compactLabel: transient.compactLabel,
        compactTrailing: transient.compactTrailing,
        title: transient.title,
        subtitle: transient.subtitle,
        safeBunksLeft: dash?.stats?.remainingSafeBunks,
        subjectPercentage: dash?.stats?.overallPercentage,
        isExpanded: isExpanded,
        undoAction: transient.undoAction,
      );
    }

    final stats = dash?.stats;
    if (dash == null || !dash.isOnboarded || stats == null) {
      return DynamicIslandPayload(
        alertKey: 'standby:init',
        priority: DynamicIslandPriority.idle,
        badgeColor: AppTheme.inkWhite,
        compactLabel: 'markD',
        compactTrailing: 'READY',
        title: 'markD Intelligence',
        subtitle: 'Configure your semester bounds to activate attendance tracking.',
        isExpanded: isExpanded,
      );
    }

    final active = stats.activeOrNextSlot;
    final subjectStatsById = {
      for (final s in stats.subjects)
        if (s.subject.id != null) s.subject.id!: s,
    };

    // Priority 2: Active class or imminent class starting within <= 5 minutes
    if (active != null && !active.slot.isFree) {
      final handled = active.logStatus == AttendanceStatus.bunked ||
          active.logStatus == AttendanceStatus.cancelled;
      final isImminentOrActive = active.isCurrentlyActive ||
          (active.remainingDuration >= Duration.zero &&
              active.remainingDuration <= const Duration(minutes: 5));
      final alertKey = 'slot:${active.dateYmd}:${active.slot.id ?? -1}';

      if (!handled && isImminentOrActive && !dismissedKeys.contains(alertKey)) {
        final subStats = active.slot.subjectId != null
            ? subjectStatsById[active.slot.subjectId!]
            : null;
        final pctColor = _statusColor(stats, subStats?.currentPercentage);
        final badgeColor = (!active.isCurrentlyActive && pctColor == AppTheme.safeGreen)
            ? AppTheme.warnOrange
            : pctColor;
        final code = active.subject?.shortCode ?? 'CLASS';
        final countdown = AppDateUtils.formatCountdown(active.remainingDuration);

        return DynamicIslandPayload(
          alertKey: alertKey,
          priority: DynamicIslandPriority.classAlert,
          badgeColor: badgeColor,
          compactLabel: code,
          compactTrailing: active.isCurrentlyActive ? countdown : 'in $countdown',
          title: active.isCurrentlyActive
              ? '${active.subject?.name ?? code} Live'
              : '$code Starts Soon',
          subtitle: active.isCurrentlyActive
              ? 'Auto-present active • ${active.slot.startTime}–${active.slot.endTime} ($countdown left)'
              : 'Class begins in $countdown (${active.slot.startTime}–${active.slot.endTime})',
          subjectPercentage: subStats?.currentPercentage ?? stats.overallPercentage,
          safeBunksLeft: subStats?.remainingSafeBunks ?? stats.remainingSafeBunks,
          isExpanded: isExpanded,
          activeSlot: active,
        );
      }
    }

    // Priority 3: Active free session with urgent deadline within <= 48h
    final urgentFromList = _findEarliestUncompletedTask(dash.tasks, now);
    final candidateTask = stats.nextDeadline ?? urgentFromList;

    if (active != null &&
        active.slot.isFree &&
        active.isCurrentlyActive &&
        candidateTask != null &&
        !candidateTask.isCompleted) {
      final untilDue = candidateTask.deadline.difference(now);
      final freeKey = 'free:${active.dateYmd}:${active.slot.id ?? -1}';
      if (!untilDue.isNegative &&
          untilDue <= const Duration(hours: 48) &&
          !dismissedKeys.contains(freeKey)) {
        final countdown = AppDateUtils.formatCountdown(active.remainingDuration);
        final hrsLeft = untilDue.inHours < 1
            ? '${untilDue.inMinutes.clamp(1, 59)}m'
            : '${untilDue.inHours}h';
        return DynamicIslandPayload(
          alertKey: freeKey,
          priority: DynamicIslandPriority.freeNudge,
          badgeColor: AppTheme.warnOrange,
          compactLabel: 'FREE',
          compactTrailing: countdown,
          title: 'Free Slot Focus Nudge',
          subtitle: 'Use this free hour ($countdown left) on "${candidateTask.title}" (due in $hrsLeft).',
          subjectPercentage: stats.overallPercentage,
          safeBunksLeft: stats.remainingSafeBunks,
          isExpanded: isExpanded,
          activeSlot: active,
          activeTask: candidateTask,
        );
      }
    }

    // Priority 4: Imminent uncompleted task deadline within <= 2h
    if (candidateTask != null && !candidateTask.isCompleted) {
      final untilDue = candidateTask.deadline.difference(now);
      final taskKey = 'task:${candidateTask.id ?? candidateTask.title}';
      if (!untilDue.isNegative &&
          untilDue <= const Duration(hours: 2) &&
          !dismissedKeys.contains(taskKey)) {
        final urgentColor = untilDue <= const Duration(minutes: 45)
            ? AppTheme.dangerRed
            : AppTheme.warnOrange;
        return DynamicIslandPayload(
          alertKey: taskKey,
          priority: DynamicIslandPriority.taskDue,
          badgeColor: urgentColor,
          compactLabel: 'DUE',
          compactTrailing: AppDateUtils.formatCountdown(untilDue),
          title: candidateTask.title,
          subtitle:
              'Deadline at ${AppDateUtils.formatHm(candidateTask.deadline)} • ${AppDateUtils.formatCountdown(untilDue)} remaining',
          subjectPercentage: stats.overallPercentage,
          safeBunksLeft: stats.remainingSafeBunks,
          isExpanded: isExpanded,
          activeTask: candidateTask,
        );
      }
    }

    // Priority 5: Idle Standby pill
    final overallColor = _statusColor(stats, null);
    final pctText = stats.conductedWeight == 0
        ? '100%'
        : '${stats.overallPercentage.toStringAsFixed(0)}%';
    final slotSummary = active == null
        ? 'All sessions complete today.'
        : '${active.isCurrentlyActive ? "Now" : "Next"}: '
            '${active.slot.isFree ? "Free Slot" : (active.subject?.shortCode ?? "Class")} '
            '(${active.slot.startTime}–${active.slot.endTime})';

    return DynamicIslandPayload(
      alertKey: 'idle:${AppDateUtils.formatYmd(now)}',
      priority: DynamicIslandPriority.idle,
      badgeColor: overallColor,
      compactLabel: 'markD',
      compactTrailing: pctText,
      title: '${stats.config.semesterName} • Standby',
      subtitle:
          '${stats.remainingSafeBunks} safe bunks left • $slotSummary',
      subjectPercentage: stats.overallPercentage,
      safeBunksLeft: stats.remainingSafeBunks,
      isExpanded: isExpanded,
      activeSlot: active,
      activeTask: candidateTask,
    );
  }

  static AcademicTask? _findEarliestUncompletedTask(
    List<AcademicTask> tasks,
    DateTime now,
  ) {
    AcademicTask? best;
    for (final task in tasks) {
      if (task.isCompleted) continue;
      if (task.deadline.isBefore(now)) continue;
      if (best == null || task.deadline.isBefore(best.deadline)) {
        best = task;
      }
    }
    return best;
  }

  void _rebuild({bool collapse = false}) {
    if (!ref.mounted) return;
    if (collapse) _isExpanded = false;
    if (_transient != null && DateTime.now().isAfter(_transient!.expiresAt)) {
      _transient = null;
      _isExpanded = false;
    }
    final dash = ref.read(appStateProvider).value;
    final now = AppDateUtils.nowInTimezone(dash?.stats?.config.timezoneId);
    state = computeActivePayload(
      dash: dash,
      now: now,
      dismissedKeys: _dismissedKeys,
      transient: _transient,
      isExpanded: _isExpanded,
    );
  }

  void toggleExpanded() {
    _isExpanded = !_isExpanded;
    state = state.copyWith(isExpanded: _isExpanded);
  }

  void expand() {
    if (_isExpanded) return;
    _isExpanded = true;
    state = state.copyWith(isExpanded: true);
  }

  void collapse() {
    if (!_isExpanded) return;
    _isExpanded = false;
    state = state.copyWith(isExpanded: false);
  }

  void dismissCurrentAlert() {
    if (state.priority == DynamicIslandPriority.transient) {
      _transientTimer?.cancel();
      _transient = null;
      _rebuild(collapse: true);
      return;
    }
    if (state.isActionableAlert) {
      _dismissedKeys.add(state.alertKey);
    }
    _rebuild(collapse: true);
  }

  void showTransient({
    required String title,
    String? subtitle,
    String compactLabel = 'SYNC',
    String compactTrailing = 'OK',
    Color badgeColor = AppTheme.safeGreen,
    Duration duration = const Duration(milliseconds: 2800),
    DynamicIslandUndoAction? undoAction,
    bool autoExpand = false,
  }) {
    _transientTimer?.cancel();
    final expires = DateTime.now().add(duration);
    _transient = TransientIslandEvent(
      compactLabel: compactLabel,
      compactTrailing: undoAction != null ? 'UNDO' : compactTrailing,
      title: title,
      subtitle: subtitle ?? title,
      badgeColor: badgeColor,
      expiresAt: expires,
      undoAction: undoAction,
    );
    if (autoExpand) {
      _isExpanded = true;
    } else {
      _isExpanded = false;
    }
    _transientTimer = Timer(duration, () {
      _transient = null;
      _rebuild(collapse: true);
    });
    _rebuild(collapse: !autoExpand);
  }

  Future<void> markSlotAndShowUndo({
    required ActiveSlotInfo active,
    required AttendanceStatus newStatus,
  }) async {
    final slotId = active.slot.id;
    final subId = active.slot.subjectId;
    if (slotId == null || subId == null) return;

    final prevStatus = active.logStatus ?? AttendanceStatus.present;
    await ref.read(appStateProvider.notifier).setSlotAttendanceStatus(
          dateYmd: active.dateYmd,
          slotId: slotId,
          subjectId: subId,
          status: newStatus,
        );
    if (!ref.mounted) return;

    final updatedBunks =
        ref.read(appStateProvider).value?.stats?.remainingSafeBunks ?? 0;
    final code = active.subject?.shortCode ?? 'CLASS';
    final isBunk = newStatus == AttendanceStatus.bunked;

    showTransient(
      compactLabel: code,
      compactTrailing: 'UNDO',
      title: isBunk ? 'Marked $code Bunked' : 'Marked $code Cancelled',
      subtitle: '$updatedBunks safe bunks left • Tap Undo to revert.',
      badgeColor: isBunk ? AppTheme.dangerRed : AppTheme.neutralGrey,
      duration: const Duration(milliseconds: 3500),
      undoAction: DynamicIslandUndoAction(
        dateYmd: active.dateYmd,
        slotId: slotId,
        subjectId: subId,
        revertStatus: prevStatus,
      ),
    );
  }

  Future<void> applyUndo() async {
    final undo = state.undoAction ?? _transient?.undoAction;
    if (undo == null) return;
    _transientTimer?.cancel();
    _transient = null;
    await ref.read(appStateProvider.notifier).setSlotAttendanceStatus(
          dateYmd: undo.dateYmd,
          slotId: undo.slotId,
          subjectId: undo.subjectId,
          status: undo.revertStatus,
        );
    if (!ref.mounted) return;
    showTransient(
      compactLabel: 'REVERTED',
      compactTrailing: 'OK',
      title: 'Attendance Restored',
      subtitle: 'Slot restored to ${undo.revertStatus.dbValue}.',
      badgeColor: AppTheme.safeGreen,
      duration: const Duration(milliseconds: 1800),
    );
  }

  Future<void> markTaskDone(AcademicTask task) async {
    if (task.id == null) return;
    await ref
        .read(appStateProvider.notifier)
        .toggleTaskCompleted(task.id!, true);
    if (!ref.mounted) return;
    showTransient(
      compactLabel: 'DONE',
      compactTrailing: 'OK',
      title: 'Completed Task',
      subtitle: '"${task.title}" marked done.',
      badgeColor: AppTheme.safeGreen,
      duration: const Duration(milliseconds: 2200),
    );
  }
}

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/academic_task.dart';
import '../../core/models/attendance_log.dart';
import '../../core/models/attendance_stats.dart';
import '../../core/providers/attendance_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import '../widgets/apple_components.dart';
import '../widgets/attendance_gauge.dart';
import '../widgets/bunk_guard_dialog.dart';
import '../widgets/cyber_badge.dart';
import '../widgets/cyber_card.dart';
import '../widgets/markd_brand.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key, this.onNavigateTab});

  final ValueChanged<int>? onNavigateTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncState = ref.watch(appStateProvider);
    ref.watch(clockTickProvider);

    final topInset = MediaQuery.paddingOf(context).top + kToolbarHeight + 12;
    final bottomInset = MediaQuery.paddingOf(context).bottom + 92;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        flexibleSpace: const FrostedGlassChrome(borderBottom: true),
        title: const Row(
          children: [
            MarkDVectorMark(size: 18),
            SizedBox(width: 8),
            Flexible(child: MarkDWordmark(fontSize: 20)),
            SizedBox(width: 10),
            CyberBadge(
              label: 'AUTO-PRESENT',
              color: AppTheme.safeGreen,
              icon: Icons.circle,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Reconcile Attendance',
            icon: const Icon(
              Icons.refresh_rounded,
              color: AppTheme.textSecondary,
              size: 21,
            ),
            onPressed: () async {
              await ref
                  .read(appStateProvider.notifier)
                  .refreshAndReconcile(syncSideEffects: true);
              if (context.mounted) {
                showAppleToast(context, 'Attendance & widget synced.');
              }
            },
          ),
        ],
      ),
      body: asyncState.when(
        loading: () => const Center(child: CupertinoActivityIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Error loading dashboard: $err',
              style: AppTheme.pixel(color: AppTheme.dangerRed),
            ),
          ),
        ),
        data: (dash) {
          final stats = dash.stats;
          if (stats == null) {
            return const Center(child: Text('No semester configured.'));
          }

          return RefreshIndicator(
            color: AppTheme.inkWhite,
            backgroundColor: AppTheme.surfaceElevated,
            edgeOffset: topInset,
            onRefresh: () => ref
                .read(appStateProvider.notifier)
                .refreshAndReconcile(syncSideEffects: true),
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, topInset, 16, bottomInset),
              children: [
                AppleStaggeredItem(
                  index: 0,
                  child: _HeroTelemetryCard(
                    stats: stats,
                    onToggleBunkActive: (active) =>
                        _handleQuickBunk(context, ref, active),
                  ),
                ),
                const SizedBox(height: 16),
                if (stats.nextDeadline != null) ...[
                  AppleStaggeredItem(
                    index: 1,
                    child: _NextDeadlineStrip(
                      taskTitle: stats.nextDeadline!.title,
                      countdown: AppDateUtils.formatCountdown(
                        stats.nextDeadline!.deadline.difference(
                          AppDateUtils.nowInTimezone(stats.config.timezoneId),
                        ),
                      ),
                      onTap: () => onNavigateTab?.call(1),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'SUBJECTS (${stats.subjects.length})',
                        style: AppTheme.pixel(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      Flexible(
                        child: Text(
                          stats.config.semesterName,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (stats.subjects.isEmpty)
                  CyberCard(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'No subjects found. Add courses in Settings.',
                      textAlign: TextAlign.center,
                      style: AppTheme.poppins(
                        fontSize: 13.5,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  )
                else
                  ...stats.subjects.asMap().entries.map(
                        (entry) => AppleStaggeredItem(
                          index: entry.key + 2,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _SubjectBreakdownCard(stats: entry.value),
                          ),
                        ),
                      ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _handleQuickBunk(
    BuildContext context,
    WidgetRef ref,
    ActiveSlotInfo active,
  ) async {
    final slot = active.slot;
    if (slot.id == null || slot.subjectId == null) return;

    final notifier = ref.read(appStateProvider.notifier);
    final isAlreadyBunked = active.logStatus == AttendanceStatus.bunked;

    if (!isAlreadyBunked) {
      final blocking = await notifier.getBunkGuardTasks(
        active.dateYmd,
        slot.subjectId,
      );
      if (blocking.isNotEmpty && context.mounted) {
        final proceed = await showBunkGuardDialog(
          context,
          blockingTasks: blocking,
          subjectShortCode: active.subject?.shortCode,
        );
        if (!proceed) return;
      }
    }

    await notifier.setSlotAttendanceStatus(
      dateYmd: active.dateYmd,
      slotId: slot.id!,
      subjectId: slot.subjectId!,
      status: isAlreadyBunked
          ? AttendanceStatus.present
          : AttendanceStatus.bunked,
    );
  }
}

class _HeroTelemetryCard extends StatelessWidget {
  const _HeroTelemetryCard({
    required this.stats,
    required this.onToggleBunkActive,
  });

  final OverallAttendanceStats stats;
  final ValueChanged<ActiveSlotInfo> onToggleBunkActive;

  @override
  Widget build(BuildContext context) {
    final target = stats.config.targetPercentage;
    final statusColor =
        AppTheme.statusColorForPercentage(stats.overallPercentage, target);

    final String headlineText;
    final Color headlineColor;
    if (stats.isBelowTarget) {
      headlineText = 'RECOVER ${stats.recoveryClassesNeeded} CLASSES';
      headlineColor = AppTheme.dangerRed;
    } else if (stats.remainingSafeBunks > 0) {
      headlineText = '${stats.remainingSafeBunks} SAFE BUNKS LEFT';
      headlineColor = statusColor;
    } else {
      headlineText = 'ZERO BUNK BUFFER';
      headlineColor = AppTheme.warnOrange;
    }

    return CyberCard(
      padding: const EdgeInsets.all(18),
      borderColor: AppTheme.surfaceBorder,
      radius: 22,
      child: Column(
        children: [
          Row(
            children: [
              AttendanceGauge(
                percentage: stats.overallPercentage,
                targetPercentage: target,
                size: 118,
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headlineText,
                      style: AppTheme.pixel(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: headlineColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      stats.remainingSafeBunks > 0
                          ? '~${stats.estimatedSafeDays.toStringAsFixed(1)} full days safe until end'
                          : 'Target threshold at ${target.toStringAsFixed(0)}%',
                      style: AppTheme.poppins(
                        color: AppTheme.textSecondary,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        CyberBadge(
                          label:
                              '${stats.attendedWeight}/${stats.conductedWeight} ATT',
                          color: AppTheme.inkWhite,
                        ),
                        CyberBadge(
                          label: '${stats.totalScheduledDaysRemaining}D LEFT',
                          color: AppTheme.textSecondary,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _ActiveSlotBanner(
            active: stats.activeOrNextSlot,
            nextDeadline: stats.nextDeadline,
            timezoneId: stats.config.timezoneId,
            onToggleBunk: onToggleBunkActive,
          ),
        ],
      ),
    );
  }
}

class _ActiveSlotBanner extends StatelessWidget {
  const _ActiveSlotBanner({
    required this.active,
    this.nextDeadline,
    required this.timezoneId,
    required this.onToggleBunk,
  });

  final ActiveSlotInfo? active;
  final AcademicTask? nextDeadline;
  final String timezoneId;
  final ValueChanged<ActiveSlotInfo> onToggleBunk;

  @override
  Widget build(BuildContext context) {
    final slotInfo = active;
    if (slotInfo == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: AppTheme.appleCardDecoration(
          backgroundColor: AppTheme.surfaceElevated,
          radius: 14,
        ),
        child: Row(
          children: [
            const Icon(
              Icons.nightlight_round,
              color: AppTheme.textSecondary,
              size: 17,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'ALL SESSIONS COMPLETE FOR TODAY',
                style: AppTheme.pixel(
                  fontSize: 11.5,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final isFree = slotInfo.slot.isFree;
    final isBunked = slotInfo.logStatus == AttendanceStatus.bunked;
    final countdown = AppDateUtils.formatCountdown(slotInfo.remainingDuration);
    final accent = isFree
        ? AppTheme.textSecondary
        : isBunked
            ? AppTheme.dangerRed
            : AppTheme.safeGreen;

    final title = isFree
        ? (slotInfo.isCurrentlyActive ? 'FREE SESSION NOW' : 'NEXT: FREE SESSION')
        : '${slotInfo.isCurrentlyActive ? 'NOW' : 'NEXT'}: ${slotInfo.subject?.shortCode ?? 'CLASS'} (${slotInfo.slot.startTime}-${slotInfo.slot.endTime})';

    var subtitle = slotInfo.isCurrentlyActive
        ? '$countdown remaining'
        : 'Starts in $countdown';
    if (isFree && slotInfo.isCurrentlyActive && nextDeadline != null) {
      final untilDue = nextDeadline!.deadline
          .difference(AppDateUtils.nowInTimezone(timezoneId));
      if (!untilDue.isNegative && untilDue <= const Duration(hours: 48)) {
        final hrs = untilDue.inHours.clamp(1, 48);
        subtitle = '$countdown left • Finish "${nextDeadline!.title}" (${hrs}h)';
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: AppTheme.appleCardDecoration(
        backgroundColor: AppTheme.surfaceElevated,
        borderColor: AppTheme.surfaceBorder,
        radius: 14,
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTheme.pixel(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTheme.pixel(fontSize: 11, color: accent),
                ),
              ],
            ),
          ),
          if (!isFree)
            ApplePressable(
              onTap: () => onToggleBunk(slotInfo),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: (isBunked ? AppTheme.safeGreen : AppTheme.dangerRed)
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: (isBunked ? AppTheme.safeGreen : AppTheme.dangerRed)
                        .withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  isBunked ? 'Undo Bunk' : 'Mark Bunked',
                  style: AppTheme.pixel(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: isBunked ? AppTheme.safeGreen : AppTheme.dangerRed,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NextDeadlineStrip extends StatelessWidget {
  const _NextDeadlineStrip({
    required this.taskTitle,
    required this.countdown,
    required this.onTap,
  });

  final String taskTitle;
  final String countdown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CyberCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      borderColor: AppTheme.surfaceBorder,
      radius: 16,
      child: Row(
        children: [
          const Icon(
            Icons.schedule_rounded,
            color: AppTheme.inkWhite,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              taskTitle,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.poppins(
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          CyberBadge(
            label: 'DUE $countdown',
            color: AppTheme.warnOrange,
          ),
          const SizedBox(width: 4),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppTheme.textMuted,
            size: 18,
          ),
        ],
      ),
    );
  }
}

class _SubjectBreakdownCard extends StatelessWidget {
  const _SubjectBreakdownCard({required this.stats});

  final SubjectAttendanceStats stats;

  @override
  Widget build(BuildContext context) {
    final toneColor = AppTheme.monochromeSubjectTone(stats.subject.colorHex);
    final pctColor = AppTheme.statusColorForPercentage(
      stats.currentPercentage,
      stats.targetPercentage,
    );

    final String guidanceText;
    if (stats.isBelowTarget) {
      guidanceText =
          'Attend ${stats.recoveryClassesNeeded} consecutive classes to reach ${stats.targetPercentage.toStringAsFixed(0)}%';
    } else if (stats.remainingSafeBunks > 0) {
      guidanceText =
          'Safe to bunk ${stats.remainingSafeBunks} classes (~${stats.estimatedSafeDays.toStringAsFixed(1)}d)';
    } else if (stats.remainingSafeBunks == 0) {
      guidanceText = 'On threshold — 0 safe bunks remaining';
    } else {
      guidanceText =
          'Safe bunk budget exceeded by ${stats.remainingSafeBunks.abs()} hrs';
    }

    return CyberCard(
      padding: const EdgeInsets.all(15),
      borderColor: stats.isBelowTarget
          ? AppTheme.dangerRed.withValues(alpha: 0.4)
          : AppTheme.surfaceBorder,
      radius: 18,
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 3.5,
                height: 54,
                decoration: BoxDecoration(
                  color: toneColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          stats.subject.shortCode,
                          style: AppTheme.pixel(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.inkWhite,
                          ),
                        ),
                        if (stats.subject.isLab) ...[
                          const SizedBox(width: 7),
                          const CyberBadge(
                            label: 'LAB',
                            color: AppTheme.textSecondary,
                          ),
                        ],
                        if (stats.hasUpcomingTaskSoon) ...[
                          const SizedBox(width: 6),
                          const Tooltip(
                            message: 'Bunk Guard: Task due soon',
                            child: Icon(
                              Icons.shield_outlined,
                              size: 15,
                              color: AppTheme.warnOrange,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      stats.subject.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.poppins(
                        fontWeight: FontWeight.w500,
                        fontSize: 13.5,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      guidanceText,
                      style: AppTheme.pixel(
                        fontSize: 11,
                        color: stats.isBelowTarget
                            ? AppTheme.dangerRed
                            : AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AnimatedNumeral(
                    value: stats.currentPercentage,
                    formatter: (v) => '${v.toStringAsFixed(1)}%',
                    style: AppTheme.pixel(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w700,
                      color: pctColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${stats.attendedWeight}/${stats.conductedWeight}',
                    style: AppTheme.pixel(
                      fontSize: 11.5,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 11),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(
                end: (stats.currentPercentage / 100.0).clamp(0.0, 1.0),
              ),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (context, animVal, _) => LinearProgressIndicator(
                value: animVal,
                minHeight: 3,
                backgroundColor: AppTheme.surfaceFill,
                valueColor: AlwaysStoppedAnimation<Color>(pctColor),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

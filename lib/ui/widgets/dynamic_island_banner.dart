import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/attendance_log.dart';
import '../../core/models/attendance_stats.dart';
import '../../core/providers/attendance_provider.dart';
import '../../core/providers/dynamic_island_provider.dart';
import '../../core/theme/app_theme.dart';
import 'bunk_guard_dialog.dart';
import 'markd_brand.dart';

/// Morphing iOS-style Dynamic Island notch pill that lives at the top of
/// [HomeShell] and expands smoothly downward over content with live countdowns
/// and direct Bunk / Cancel / Mark Done / Undo / Dismiss controls.
class DynamicIslandBanner extends ConsumerStatefulWidget {
  const DynamicIslandBanner({super.key});

  @override
  ConsumerState<DynamicIslandBanner> createState() =>
      _DynamicIslandBannerState();
}

class _DynamicIslandBannerState extends ConsumerState<DynamicIslandBanner> {
  @override
  void initState() {
    super.initState();
    DynamicIslandRegistry.mountedBannerCount++;
  }

  @override
  void dispose() {
    DynamicIslandRegistry.mountedBannerCount =
        (DynamicIslandRegistry.mountedBannerCount - 1).clamp(0, 999);
    super.dispose();
  }

  Future<void> _handleBunkFromIsland(
    BuildContext context,
    ActiveSlotInfo active,
  ) async {
    final slot = active.slot;
    if (slot.id == null || slot.subjectId == null) return;
    HapticFeedback.selectionClick();

    final notifier = ref.read(appStateProvider.notifier);
    final blocking = await notifier.getBunkGuardTasks(
      active.dateYmd,
      slot.subjectId,
    );
    if (!context.mounted) return;
    if (blocking.isNotEmpty) {
      final proceed = await showBunkGuardDialog(
        context,
        blockingTasks: blocking,
        subjectShortCode: active.subject?.shortCode,
      );
      if (!proceed || !context.mounted) return;
    }

    await ref.read(dynamicIslandProvider.notifier).markSlotAndShowUndo(
          active: active,
          newStatus: AttendanceStatus.bunked,
        );
  }

  Future<void> _handleCancelFromIsland(ActiveSlotInfo active) async {
    HapticFeedback.selectionClick();
    await ref.read(dynamicIslandProvider.notifier).markSlotAndShowUndo(
          active: active,
          newStatus: AttendanceStatus.cancelled,
        );
  }

  @override
  Widget build(BuildContext context) {
    final payload = ref.watch(dynamicIslandProvider);
    final controller = ref.read(dynamicIslandProvider.notifier);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final screenW = MediaQuery.sizeOf(context).width;
    final expandedWidth = math.min(screenW - 24, 460.0).clamp(180.0, 460.0);

    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 340);

    final decoration = BoxDecoration(
      color: highContrast ? AppTheme.surfaceBg : const Color(0xEA08080A),
      borderRadius: BorderRadius.circular(
        payload.isExpanded ? 26 : 999,
      ),
      border: Border.all(
        color: payload.isExpanded
            ? payload.badgeColor.withValues(alpha: 0.42)
            : AppTheme.hairlineLight,
        width: 0.9,
      ),
      boxShadow: [
        BoxShadow(
          color: payload.badgeColor.withValues(
            alpha: payload.isExpanded ? 0.16 : 0.08,
          ),
          blurRadius: payload.isExpanded ? 22 : 12,
          offset: const Offset(0, 6),
        ),
      ],
    );

    Widget buildCapsule() => AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          width: payload.isExpanded ? expandedWidth : null,
          constraints: BoxConstraints(
            minWidth: payload.isExpanded
                ? expandedWidth
                : math.min(176.0, screenW - 32),
            maxWidth: payload.isExpanded
                ? expandedWidth
                : math.min(284.0, screenW - 24),
          ),
          padding: payload.isExpanded
              ? const EdgeInsets.fromLTRB(16, 14, 16, 14)
              : const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: decoration,
          child: AnimatedSwitcher(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 200),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: payload.isExpanded
                ? _ExpandedIslandContent(
                    key: ValueKey('exp_${payload.alertKey}'),
                    payload: payload,
                    onCollapse: controller.collapse,
                    onDismiss: controller.dismissCurrentAlert,
                    onBunk: payload.activeSlot != null
                        ? () => _handleBunkFromIsland(
                              context,
                              payload.activeSlot!,
                            )
                        : null,
                    onCancelSlot: payload.activeSlot != null
                        ? () => _handleCancelFromIsland(
                              payload.activeSlot!,
                            )
                        : null,
                    onMarkTaskDone: payload.activeTask != null
                        ? () => controller.markTaskDone(payload.activeTask!)
                        : null,
                    onUndo: payload.undoAction != null
                        ? controller.applyUndo
                        : null,
                  )
                : _CompactIslandContent(
                    key: ValueKey('cmp_${payload.alertKey}'),
                    payload: payload,
                  ),
          ),
        );

    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            if (payload.undoAction != null && !payload.isExpanded) {
              controller.applyUndo();
              return;
            }
            controller.toggleExpanded();
          },
          onVerticalDragEnd: (details) {
            if ((details.primaryVelocity ?? 0) < -180 && payload.isExpanded) {
              controller.collapse();
            } else if ((details.primaryVelocity ?? 0) > 180 &&
                !payload.isExpanded) {
              controller.expand();
            }
          },
          child: AnimatedSize(
            duration: duration,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(payload.isExpanded ? 26 : 999),
              child: highContrast
                  ? buildCapsule()
                  : BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                      child: buildCapsule(),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactIslandContent extends StatelessWidget {
  const _CompactIslandContent({
    super.key,
    required this.payload,
  });

  final DynamicIslandPayload payload;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const MarkDVectorMark(size: 13),
        const SizedBox(width: 7),
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: payload.badgeColor,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            payload.compactLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.pixel(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.inkWhite,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          payload.compactTrailing,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.pixel(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: payload.badgeColor,
          ),
        ),
      ],
    );
  }
}

class _ExpandedIslandContent extends StatelessWidget {
  const _ExpandedIslandContent({
    super.key,
    required this.payload,
    required this.onCollapse,
    required this.onDismiss,
    this.onBunk,
    this.onCancelSlot,
    this.onMarkTaskDone,
    this.onUndo,
  });

  final DynamicIslandPayload payload;
  final VoidCallback onCollapse;
  final VoidCallback onDismiss;
  final VoidCallback? onBunk;
  final VoidCallback? onCancelSlot;
  final VoidCallback? onMarkTaskDone;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    final pct = payload.subjectPercentage;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const MarkDVectorMark(size: 16),
            const SizedBox(width: 8),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: payload.badgeColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                payload.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.inkWhite,
                ),
              ),
            ),
            if (pct != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: payload.badgeColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: payload.badgeColor.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  '${pct.toStringAsFixed(1)}%',
                  style: AppTheme.pixel(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: payload.badgeColor,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 6),
            GestureDetector(
              onTap: onCollapse,
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: Icon(
                  Icons.keyboard_arrow_up_rounded,
                  size: 18,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          payload.subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.poppins(
            fontSize: 12,
            color: AppTheme.textSecondary,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (onUndo != null)
              _IslandActionChip(
                label: 'Undo',
                color: AppTheme.safeGreen,
                onTap: onUndo!,
              )
            else if (payload.priority == DynamicIslandPriority.classAlert) ...[
              if (onBunk != null)
                _IslandActionChip(
                  label: 'Mark Bunked',
                  color: AppTheme.dangerRed,
                  onTap: onBunk!,
                ),
              if (onCancelSlot != null)
                _IslandActionChip(
                  label: 'Cancel',
                  color: AppTheme.neutralGrey,
                  onTap: onCancelSlot!,
                ),
              _IslandActionChip(
                label: 'Dismiss',
                color: AppTheme.textSecondary,
                onTap: onDismiss,
              ),
            ] else if (payload.priority == DynamicIslandPriority.freeNudge ||
                payload.priority == DynamicIslandPriority.taskDue) ...[
              if (onMarkTaskDone != null)
                _IslandActionChip(
                  label: 'Mark Done',
                  color: AppTheme.safeGreen,
                  onTap: onMarkTaskDone!,
                ),
              _IslandActionChip(
                label: 'Dismiss',
                color: AppTheme.textSecondary,
                onTap: onDismiss,
              ),
            ] else ...[
              _IslandActionChip(
                label: 'Close',
                color: AppTheme.textSecondary,
                onTap: onCollapse,
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _IslandActionChip extends StatelessWidget {
  const _IslandActionChip({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Text(
          label,
          style: AppTheme.pixel(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}

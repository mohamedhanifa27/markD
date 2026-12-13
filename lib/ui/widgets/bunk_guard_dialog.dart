import 'package:flutter/material.dart';

import '../../core/models/academic_task.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import 'apple_components.dart';

/// Monochrome Apple-style Alert Dialog shown when Smart Bunk Guard detects
/// an uncompleted task due on the date the student is attempting to bunk.
Future<bool> showBunkGuardDialog(
  BuildContext context, {
  required List<AcademicTask> blockingTasks,
  String? subjectShortCode,
}) async {
  if (blockingTasks.isEmpty) return true;
  final primaryTask = blockingTasks.first;

  final result = await showAppleDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      return AlertDialog(
        backgroundColor: AppTheme.surfaceElevated,
        shape: ContinuousRectangleBorder(
          borderRadius: BorderRadius.circular(34),
          side: BorderSide(
            color: AppTheme.warnOrange.withValues(alpha: 0.6),
            width: 1,
          ),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.warnOrange.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.warnOrange.withValues(alpha: 0.45),
                ),
              ),
              child: const Icon(
                Icons.shield_outlined,
                color: AppTheme.warnOrange,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'BUNK GUARD ALERT',
                style: AppTheme.pixel(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.warnOrange,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Academic Task Alert: '${primaryTask.title}' is due on this date."
              '${subjectShortCode != null ? ' ($subjectShortCode)' : ''}\n'
              'Bunking is flagged by Bunk Guard — Override anyway?',
              style: AppTheme.poppins(
                fontSize: 13.5,
                fontWeight: FontWeight.w400,
                color: AppTheme.textPrimary,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 14),
            ...blockingTasks.take(3).map(
                  (task) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: AppTheme.appleCardDecoration(
                      borderColor: AppTheme.warnOrange.withValues(alpha: 0.4),
                      backgroundColor: AppTheme.surfaceBg,
                      radius: 14,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          size: 16,
                          color: AppTheme.warnOrange,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                task.title,
                                style: AppTheme.poppins(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              Text(
                                'Due ${AppDateUtils.formatHm(task.deadline)} • ${task.priority.dbValue}',
                                style: AppTheme.pixel(
                                  fontSize: 11,
                                  color: AppTheme.warnOrange,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel Bunk'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.dangerRed,
              foregroundColor: AppTheme.inkWhite,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Override & Bunk'),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

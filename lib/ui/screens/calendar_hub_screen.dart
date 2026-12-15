import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../core/models/academic_task.dart';
import '../../core/models/attendance_log.dart';
import '../../core/models/attendance_stats.dart';
import '../../core/models/timetable_slot.dart';
import '../../core/providers/attendance_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import '../widgets/apple_components.dart';
import '../widgets/bunk_guard_dialog.dart';
import '../widgets/cyber_badge.dart';
import '../widgets/cyber_card.dart';

class CalendarHubScreen extends ConsumerStatefulWidget {
  const CalendarHubScreen({super.key});

  @override
  ConsumerState<CalendarHubScreen> createState() => _CalendarHubScreenState();
}

class _CalendarHubScreenState extends ConsumerState<CalendarHubScreen> {
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(appStateProvider);
    final topInset = MediaQuery.paddingOf(context).top + kToolbarHeight + 12;
    final bottomInset = MediaQuery.paddingOf(context).bottom + 92;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        flexibleSpace: const FrostedGlassChrome(borderBottom: true),
        title: const Text('Calendar & Task Hub'),
      ),
      body: asyncState.when(
        loading: () => const Center(child: CupertinoActivityIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (dash) {
          final stats = dash.stats;
          if (stats == null) {
            return const Center(child: Text('No semester configured.'));
          }

          final start = AppDateUtils.parseYmd(stats.config.startDate);
          final end = AppDateUtils.parseYmd(stats.config.endDate);
          final now = AppDateUtils.nowInTimezone(stats.config.timezoneId);
          final firstDay = start.isBefore(now.subtract(const Duration(days: 60)))
              ? start
              : DateTime(now.year, now.month - 2, 1);
          final lastDay = end.isAfter(now.add(const Duration(days: 60)))
              ? end
              : DateTime(now.year, now.month + 6, 28);

          var safeFocused = _focusedDay;
          if (safeFocused.isBefore(firstDay)) safeFocused = firstDay;
          if (safeFocused.isAfter(lastDay)) safeFocused = lastDay;

          final selectedYmd = AppDateUtils.formatYmd(_selectedDay);
          final selectedSummary = stats.dailySummaries[selectedYmd];

          return ListView(
            padding: EdgeInsets.fromLTRB(16, topInset, 16, bottomInset),
            children: [
              CyberCard(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 14),
                child: TableCalendar<void>(
                  firstDay: firstDay,
                  lastDay: lastDay,
                  focusedDay: safeFocused,
                  selectedDayPredicate: (d) => isSameDay(_selectedDay, d),
                  startingDayOfWeek: StartingDayOfWeek.monday,
                  availableCalendarFormats: const {
                    CalendarFormat.month: 'Month',
                  },
                  headerStyle: HeaderStyle(
                    formatButtonVisible: false,
                    titleCentered: true,
                    titleTextStyle: AppTheme.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.inkWhite,
                    ),
                    leftChevronIcon: const Icon(
                      Icons.chevron_left_rounded,
                      color: AppTheme.textSecondary,
                    ),
                    rightChevronIcon: const Icon(
                      Icons.chevron_right_rounded,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  daysOfWeekStyle: DaysOfWeekStyle(
                    weekdayStyle: AppTheme.pixel(
                      fontSize: 11,
                      color: AppTheme.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                    weekendStyle: AppTheme.pixel(
                      fontSize: 11,
                      color: AppTheme.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPageChanged: (focused) => setState(() => _focusedDay = focused),
                  onDaySelected: (selected, focused) {
                    setState(() {
                      _selectedDay = selected;
                      _focusedDay = focused;
                    });
                    _openDayInspectorSheet(selected);
                  },
                  calendarBuilders: CalendarBuilders(
                    defaultBuilder: (ctx, day, _) => _buildDayCell(
                      day,
                      stats.dailySummaries[AppDateUtils.formatYmd(day)],
                      isSelected: false,
                      isToday: isSameDay(day, now),
                    ),
                    todayBuilder: (ctx, day, _) => _buildDayCell(
                      day,
                      stats.dailySummaries[AppDateUtils.formatYmd(day)],
                      isSelected: false,
                      isToday: true,
                    ),
                    selectedBuilder: (ctx, day, _) => _buildDayCell(
                      day,
                      stats.dailySummaries[AppDateUtils.formatYmd(day)],
                      isSelected: true,
                      isToday: isSameDay(day, now),
                    ),
                    outsideBuilder: (ctx, day, _) => Opacity(
                      opacity: 0.3,
                      child: _buildDayCell(
                        day,
                        stats.dailySummaries[AppDateUtils.formatYmd(day)],
                        isSelected: false,
                        isToday: false,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _buildLegendBar(),
              const SizedBox(height: 14),
              _SelectedDatePreviewCard(
                date: _selectedDay,
                summary: selectedSummary,
                tasks: dash.tasks
                    .where((t) => t.deadlineDateYmd == selectedYmd)
                    .toList(),
                onInspect: () => _openDayInspectorSheet(_selectedDay),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDayCell(
    DateTime day,
    DayAttendanceSummary? summary, {
    required bool isSelected,
    required bool isToday,
  }) {
    final Color? ringColor = switch (summary?.state) {
      DayAttendanceState.allPresent => AppTheme.safeGreen,
      DayAttendanceState.partialBunk => AppTheme.warnOrange,
      DayAttendanceState.fullBunk => AppTheme.dangerRed,
      DayAttendanceState.holiday => AppTheme.neutralGrey,
      _ => null,
    };

    final hasTask = (summary?.taskCount ?? 0) > 0;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Center(
      child: AnimatedContainer(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.inkWhite
              : isToday
                  ? AppTheme.surfaceElevated
                  : Colors.transparent,
          shape: BoxShape.circle,
          border: Border.all(
            color: isSelected
                ? AppTheme.inkWhite
                : ringColor ?? (isToday ? AppTheme.textMuted : Colors.transparent),
            width: isSelected ? 2 : 1.5,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Text(
              '${day.day}',
              style: AppTheme.pixel(
                fontSize: 12.5,
                fontWeight: isSelected || isToday ? FontWeight.w700 : FontWeight.w400,
                color: isSelected
                    ? AppTheme.inkBlack
                    : (ringColor ?? AppTheme.textPrimary),
              ),
            ),
            if (hasTask)
              Positioned(
                bottom: 2,
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: isSelected ? AppTheme.inkBlack : AppTheme.inkWhite,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendBar() {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: const [
        _LegendDot(color: AppTheme.safeGreen, label: 'Present'),
        _LegendDot(color: AppTheme.warnOrange, label: 'Partial'),
        _LegendDot(color: AppTheme.dangerRed, label: 'Bunked'),
        _LegendDot(color: AppTheme.neutralGrey, label: 'Holiday'),
        _LegendDot(color: AppTheme.inkWhite, label: 'Task', filled: true),
      ],
    );
  }

  Future<void> _openDayInspectorSheet(DateTime date) async {
    final dateYmd = AppDateUtils.formatYmd(date);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceBg,
      builder: (sheetCtx) {
        return Consumer(
          builder: (ctx, sheetRef, _) {
            final dash = sheetRef.watch(appStateProvider).value;
            if (dash == null || dash.stats == null) {
              return const SizedBox(height: 200);
            }
            final config = dash.stats!.config;
            final holiday = dash.holidaysByDate[dateYmd];
            final isWorkingWeekday = AppDateUtils.isWorkingWeekday(
              date.weekday,
              config.includeSaturdays,
            );
            final daySlots = isWorkingWeekday
                ? (dash.slots
                    .where((s) => s.dayOfWeek == date.weekday)
                    .toList()
                  ..sort((a, b) => a.startTime.compareTo(b.startTime)))
                : <TimetableSlot>[];
            final dayLogs = {
              for (final l in dash.logs.where((l) => l.date == dateYmd))
                l.slotId: l,
            };
            final dayTasks = dash.tasks
                .where((t) => t.deadlineDateYmd == dateYmd)
                .toList();

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.72,
              minChildSize: 0.45,
              maxChildSize: 0.94,
              builder: (_, scrollCtrl) {
                return ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceFill,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppDateUtils.formatDisplayDate(date),
                                style: AppTheme.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                AppDateUtils.weekdayShort(date.weekday),
                                style: AppTheme.pixel(
                                  fontSize: 11.5,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: holiday != null
                                  ? AppTheme.inkWhite
                                  : AppTheme.surfaceBorder,
                            ),
                            foregroundColor: AppTheme.inkWhite,
                          ),
                          onPressed: () => sheetRef
                              .read(appStateProvider.notifier)
                              .toggleUnexpectedHoliday(dateYmd),
                          icon: Icon(
                            holiday != null
                                ? Icons.beach_access_rounded
                                : Icons.event_busy_outlined,
                            size: 16,
                          ),
                          label: Text(
                            holiday != null ? 'Clear Holiday' : 'Mark Holiday',
                            style: AppTheme.pixel(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                    if (holiday != null) ...[
                      const SizedBox(height: 12),
                      CyberCard(
                        padding: const EdgeInsets.all(12),
                        backgroundColor: AppTheme.surfaceElevated,
                        radius: 14,
                        child: Row(
                          children: [
                            const Icon(
                              Icons.wb_sunny_outlined,
                              color: AppTheme.inkWhite,
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${holiday.title} (${holiday.type.dbValue})',
                                style: AppTheme.poppins(
                                  fontSize: 13.5,
                                  color: AppTheme.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Text(
                      'SCHEDULED PERIODS',
                      style: AppTheme.pixel(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (holiday != null || daySlots.isEmpty)
                      CyberCard(
                        padding: const EdgeInsets.all(14),
                        radius: 14,
                        child: Text(
                          holiday != null
                              ? 'Holiday active — all scheduled classes skipped automatically.'
                              : 'No classes scheduled on this day.',
                          style: AppTheme.poppins(
                            color: AppTheme.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      )
                    else
                      ...daySlots.map((slot) {
                        if (slot.isFree) {
                          return CyberCard(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            radius: 14,
                            child: Row(
                              children: [
                                Text(
                                  '${slot.startTime}-${slot.endTime}',
                                  style: AppTheme.pixel(fontSize: 12),
                                ),
                                const SizedBox(width: 10),
                                const CyberBadge(
                                  label: 'FREE SESSION',
                                  color: AppTheme.textSecondary,
                                ),
                              ],
                            ),
                          );
                        }

                        final subject = slot.subjectId != null
                            ? dash.subjectsById[slot.subjectId!]
                            : null;
                        final log = slot.id != null ? dayLogs[slot.id!] : null;
                        final currentStatus =
                            log?.status ?? AttendanceStatus.present;

                        return CyberCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          radius: 16,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    '${slot.startTime}-${slot.endTime}',
                                    style: AppTheme.pixel(
                                      fontSize: 12,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  CyberBadge(
                                    label: subject?.shortCode ?? 'CLASS',
                                    color: AppTheme.inkWhite,
                                  ),
                                  if (slot.periodWeight > 1) ...[
                                    const SizedBox(width: 6),
                                    CyberBadge(
                                      label: '${slot.periodWeight}H',
                                      color: AppTheme.textSecondary,
                                    ),
                                  ],
                                  const Spacer(),
                                  Text(
                                    log == null
                                        ? 'DEFAULT'
                                        : (log.isAutoMarked ? 'AUTO' : 'MANUAL'),
                                    style: AppTheme.pixel(
                                      fontSize: 10,
                                      color: AppTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: AttendanceStatus.values.map((st) {
                                  final selected = currentStatus == st;
                                  final stColor = switch (st) {
                                    AttendanceStatus.present => AppTheme.safeGreen,
                                    AttendanceStatus.bunked => AppTheme.dangerRed,
                                    AttendanceStatus.onDuty => AppTheme.warnOrange,
                                    AttendanceStatus.cancelled =>
                                      AppTheme.neutralGrey,
                                  };
                                  return ChoiceChip(
                                    showCheckmark: false,
                                    label: Text(
                                      st.displayLabel,
                                      style: AppTheme.pixel(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: selected
                                            ? stColor
                                            : AppTheme.textSecondary,
                                      ),
                                    ),
                                    selected: selected,
                                    selectedColor:
                                        stColor.withValues(alpha: 0.16),
                                    backgroundColor: AppTheme.surfaceElevated,
                                    side: BorderSide(
                                      color: selected
                                          ? stColor
                                          : AppTheme.surfaceBorder,
                                    ),
                                    onSelected: (_) async {
                                      if (slot.id == null ||
                                          slot.subjectId == null) {
                                        return;
                                      }
                                      final notifier = sheetRef
                                          .read(appStateProvider.notifier);
                                      if (st == AttendanceStatus.bunked) {
                                        final blocking =
                                            await notifier.getBunkGuardTasks(
                                          dateYmd,
                                          slot.subjectId,
                                        );
                                        if (blocking.isNotEmpty &&
                                            ctx.mounted) {
                                          final ok = await showBunkGuardDialog(
                                            ctx,
                                            blockingTasks: blocking,
                                            subjectShortCode:
                                                subject?.shortCode,
                                          );
                                          if (!ok) return;
                                        }
                                      }
                                      await notifier.setSlotAttendanceStatus(
                                        dateYmd: dateYmd,
                                        slotId: slot.id!,
                                        subjectId: slot.subjectId!,
                                        status: st,
                                      );
                                    },
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        );
                      }),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'TASKS (${dayTasks.length})',
                          style: AppTheme.pixel(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                          ),
                          onPressed: () => _openAddTaskDialog(ctx, date, dash),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Add Task'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (dayTasks.isEmpty)
                      CyberCard(
                        padding: const EdgeInsets.all(14),
                        radius: 14,
                        child: Text(
                          'No tasks or exams due on this date.',
                          style: AppTheme.poppins(
                            color: AppTheme.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      )
                    else
                      ...dayTasks.map((task) {
                        final linkedSub = task.subjectId != null
                            ? dash.subjectsById[task.subjectId!]
                            : null;
                        return CyberCard(
                          margin: const EdgeInsets.only(bottom: 8),
                          borderColor: task.isCompleted
                              ? AppTheme.surfaceBorder
                              : AppTheme.warnOrange.withValues(alpha: 0.45),
                          radius: 14,
                          child: CheckboxListTile(
                            value: task.isCompleted,
                            activeColor: AppTheme.safeGreen,
                            checkColor: AppTheme.inkBlack,
                            onChanged: (val) {
                              if (task.id != null) {
                                sheetRef
                                    .read(appStateProvider.notifier)
                                    .toggleTaskCompleted(task.id!, val ?? false);
                              }
                            },
                            title: Text(
                              task.title,
                              style: AppTheme.poppins(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                                decoration: task.isCompleted
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            subtitle: Text(
                              '${AppDateUtils.formatHm(task.deadline)}'
                              '${linkedSub != null ? ' • ${linkedSub.shortCode}' : ''}'
                              ' • ${task.priority.dbValue}',
                              style: AppTheme.pixel(
                                fontSize: 11,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            secondary: IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: AppTheme.dangerRed,
                              ),
                              onPressed: () {
                                if (task.id != null) {
                                  sheetRef
                                      .read(appStateProvider.notifier)
                                      .deleteTask(task.id!);
                                }
                              },
                            ),
                          ),
                        );
                      }),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _openAddTaskDialog(
    BuildContext context,
    DateTime date,
    AppDashboardState dash,
  ) async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    int? subjectId = dash.subjects.isNotEmpty ? dash.subjects.first.id : null;
    var time = const TimeOfDay(hour: 17, minute: 0);
    var priority = TaskPriority.high;
    var r48 = true;
    var r24 = true;
    var r2 = true;

    await showAppleDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(
            'Add Academic Task',
            style: AppTheme.poppins(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Task / Exam Title',
                    hintText: 'OS Lab Record Submission',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notes (Optional)',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  isExpanded: true,
                  initialValue: subjectId,
                  dropdownColor: AppTheme.surfaceElevated,
                  decoration: const InputDecoration(
                    labelText: 'Link Subject (Bunk Guard)',
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('General (No Subject)'),
                    ),
                    ...dash.subjects.map(
                      (s) => DropdownMenuItem<int?>(
                        value: s.id,
                        child: Text('${s.shortCode} • ${s.name}'),
                      ),
                    ),
                  ],
                  onChanged: (v) => setModalState(() => subjectId = v),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: time,
                          );
                          if (picked != null) {
                            setModalState(() => time = picked);
                          }
                        },
                        child: Text(
                          'Due ${AppDateUtils.formatHmFromHourMin(time.hour, time.minute)}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CupertinoSlidingSegmentedControl<TaskPriority>(
                      backgroundColor: AppTheme.surfaceFill,
                      thumbColor: AppTheme.inkWhite,
                      groupValue: priority,
                      children: {
                        TaskPriority.high: Text(
                          'HIGH',
                          style: AppTheme.pixel(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: priority == TaskPriority.high
                                ? AppTheme.inkBlack
                                : AppTheme.textSecondary,
                          ),
                        ),
                        TaskPriority.normal: Text(
                          'NORM',
                          style: AppTheme.pixel(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: priority == TaskPriority.normal
                                ? AppTheme.inkBlack
                                : AppTheme.textSecondary,
                          ),
                        ),
                      },
                      onValueChanged: (v) {
                        if (v != null) setModalState(() => priority = v);
                      },
                    ),
                  ],
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  activeColor: AppTheme.inkWhite,
                  checkColor: AppTheme.inkBlack,
                  title: const Text('Remind 2 Days Before (48h)'),
                  value: r48,
                  onChanged: (v) => setModalState(() => r48 = v ?? true),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  activeColor: AppTheme.inkWhite,
                  checkColor: AppTheme.inkBlack,
                  title: const Text('Remind 1 Day Before (24h)'),
                  value: r24,
                  onChanged: (v) => setModalState(() => r24 = v ?? true),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  activeColor: AppTheme.inkWhite,
                  checkColor: AppTheme.inkBlack,
                  title: const Text('Remind 2 Hours Before (2h)'),
                  value: r2,
                  onChanged: (v) => setModalState(() => r2 = v ?? true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final title = titleCtrl.text.trim();
                if (title.isEmpty) return;
                final dl = DateTime(
                  date.year,
                  date.month,
                  date.day,
                  time.hour,
                  time.minute,
                );
                await ref.read(appStateProvider.notifier).addTask(
                      AcademicTask(
                        title: title,
                        description: descCtrl.text.trim().isEmpty
                            ? null
                            : descCtrl.text.trim(),
                        subjectId: subjectId,
                        deadlineDatetime: AppDateUtils.formatIsoLocalMinute(dl),
                        priority: priority,
                        remind48h: r48,
                        remind24h: r24,
                        remind2h: r2,
                      ),
                    );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save Task'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    descCtrl.dispose();
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    this.filled = false,
  });

  final Color color;
  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: filled ? color : Colors.transparent,
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 1.8),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: AppTheme.pixel(fontSize: 10.5, color: AppTheme.textSecondary),
        ),
      ],
    );
  }
}

class _SelectedDatePreviewCard extends StatelessWidget {
  const _SelectedDatePreviewCard({
    required this.date,
    required this.summary,
    required this.tasks,
    required this.onInspect,
  });

  final DateTime date;
  final DayAttendanceSummary? summary;
  final List<AcademicTask> tasks;
  final VoidCallback onInspect;

  @override
  Widget build(BuildContext context) {
    final pCount = summary?.presentCount ?? 0;
    final bCount = summary?.bunkedCount ?? 0;
    final label = switch (summary?.state) {
      DayAttendanceState.holiday =>
        'HOLIDAY: ${summary?.holiday?.title ?? 'Off'}',
      DayAttendanceState.allPresent =>
        'ALL PRESENT ($pCount ${pCount == 1 ? 'period' : 'periods'})',
      DayAttendanceState.partialBunk =>
        'PARTIAL BUNK ($bCount bunked)',
      DayAttendanceState.fullBunk => 'FULL DAY BUNK',
      DayAttendanceState.futureScheduled => 'SCHEDULED WORKING DAY',
      _ => 'NO CLASSES',
    };

    return CyberCard(
      padding: const EdgeInsets.all(14),
      onTap: onInspect,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppDateUtils.formatDisplayDate(date),
                  style: AppTheme.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$label • ${tasks.length} ${tasks.length == 1 ? 'task' : 'tasks'}',
                  style: AppTheme.pixel(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: onInspect,
            child: const Text('Inspect Day'),
          ),
        ],
      ),
    );
  }
}

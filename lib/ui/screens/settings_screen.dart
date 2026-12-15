import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../../core/models/holiday.dart';
import '../../core/models/subject.dart';
import '../../core/models/timetable_slot.dart';
import '../../core/providers/attendance_provider.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/widget_sync_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import '../widgets/apple_components.dart';
import '../widgets/cyber_badge.dart';
import '../widgets/cyber_card.dart';
import '../widgets/markd_brand.dart';
import '../widgets/region_timezone_picker.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _apiKeyCtrl = TextEditingController();
  bool _obscureApiKey = true;
  bool _syncedInitialKey = false;
  bool _syncingHolidays = false;

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(appStateProvider);
    final topInset = MediaQuery.paddingOf(context).top + kToolbarHeight + 12;
    final bottomInset = MediaQuery.paddingOf(context).bottom + 92;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        flexibleSpace: const FrostedGlassChrome(borderBottom: true),
        title: const Row(
          children: [
            MarkDVectorMark(size: 16),
            SizedBox(width: 8),
            Text('Settings & Semester'),
          ],
        ),
      ),
      body: asyncState.when(
        loading: () => const Center(child: CupertinoActivityIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (dash) {
          final config = dash.stats?.config;
          if (config == null) {
            return const Center(child: Text('No semester configured.'));
          }

          if (!_syncedInitialKey) {
            _apiKeyCtrl.text = dash.geminiApiKey;
            _syncedInitialKey = true;
          }

          return ListView(
            padding: EdgeInsets.fromLTRB(16, topInset, 16, bottomInset),
            children: [
              // Target Percentage Slider
              CyberCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Target Threshold',
                          style: AppTheme.poppins(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          '${config.targetPercentage.toStringAsFixed(0)}%',
                          style: AppTheme.pixel(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.inkWhite,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      min: 50,
                      max: 95,
                      divisions: 45,
                      value: config.targetPercentage.clamp(50, 95),
                      onChanged: (v) {
                        ref.read(appStateProvider.notifier).updateSemesterConfig(
                              config.copyWith(
                                targetPercentage: v.roundToDouble(),
                              ),
                            );
                      },
                    ),
                    const Divider(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Include Saturdays as Working Days',
                            style: AppTheme.poppins(
                              fontSize: 13.5,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        CupertinoSwitch(
                          value: config.includeSaturdays,
                          activeTrackColor: AppTheme.safeGreen,
                          onChanged: (v) {
                            ref
                                .read(appStateProvider.notifier)
                                .updateSemesterConfig(
                                  config.copyWith(includeSaturdays: v),
                                );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Semester Bounds & Holidays
              CyberCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Semester Bounds & Holidays',
                      style: AppTheme.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Semester Start Date',
                        style: AppTheme.pixel(fontSize: 13),
                      ),
                      subtitle: Text(
                        AppDateUtils.formatDisplayDate(
                          AppDateUtils.parseYmd(config.startDate),
                        ),
                        style: AppTheme.pixel(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.edit_calendar_outlined,
                        color: AppTheme.textSecondary,
                      ),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: AppDateUtils.parseYmd(config.startDate),
                          firstDate: DateTime(2025, 1, 1),
                          lastDate: AppDateUtils.parseYmd(config.endDate),
                        );
                        if (picked != null) {
                          await ref
                              .read(appStateProvider.notifier)
                              .updateSemesterConfig(
                                config.copyWith(
                                  startDate: AppDateUtils.formatYmd(picked),
                                ),
                              );
                        }
                      },
                    ),
                    const Divider(height: 4),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Last Date of Class',
                        style: AppTheme.pixel(fontSize: 13),
                      ),
                      subtitle: Text(
                        AppDateUtils.formatDisplayDate(
                          AppDateUtils.parseYmd(config.endDate),
                        ),
                        style: AppTheme.pixel(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.edit_calendar_outlined,
                        color: AppTheme.textSecondary,
                      ),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: AppDateUtils.parseYmd(config.endDate),
                          firstDate: AppDateUtils.parseYmd(config.startDate),
                          lastDate: DateTime(2028, 12, 31),
                        );
                        if (picked != null) {
                          await ref
                              .read(appStateProvider.notifier)
                              .updateSemesterConfig(
                                config.copyWith(
                                  endDate: AppDateUtils.formatYmd(picked),
                                ),
                              );
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    RegionTimezonePickerSection(
                      selectedRegionCode: config.stateRegion,
                      selectedTimezoneId: config.timezoneId,
                      syncingOnline: _syncingHolidays,
                      onSelectionChanged: (
                        regionCode,
                        timezoneId, {
                        required reloadHolidays,
                      }) async {
                        await ref
                            .read(appStateProvider.notifier)
                            .updateSemesterConfig(
                              config.copyWith(
                                stateRegion: regionCode,
                                timezoneId: timezoneId,
                              ),
                              reloadHolidays: reloadHolidays,
                            );
                        if (context.mounted) {
                          showAppleToast(
                            context,
                            reloadHolidays
                                ? 'Updated $regionCode • $timezoneId'
                                : 'Timezone set to $timezoneId',
                          );
                        }
                      },
                      onSyncOnline: (regionCode) async {
                        setState(() => _syncingHolidays = true);
                        try {
                          final count = await ref
                              .read(appStateProvider.notifier)
                              .syncHolidaysOnline(regionCode);
                          if (context.mounted) {
                            showAppleToast(
                              context,
                              count > 0
                                  ? 'Refreshed $count holidays ($regionCode)'
                                  : 'Offline — kept current holidays ($regionCode)',
                            );
                          }
                        } finally {
                          if (mounted) {
                            setState(() => _syncingHolidays = false);
                          }
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(
                        'View / Manage Holidays (${dash.holidays.length})',
                        style: AppTheme.pixel(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      children: dash.holidays.map((h) {
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            h.title,
                            style: AppTheme.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          subtitle: Text(
                            '${h.date} • ${h.type.dbValue}',
                            style: AppTheme.pixel(
                              fontSize: 11,
                              color: h.type == HolidayType.custom
                                  ? AppTheme.warnOrange
                                  : AppTheme.textMuted,
                            ),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => ref
                                .read(appStateProvider.notifier)
                                .toggleUnexpectedHoliday(h.date),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Manage Subjects & Timetable
              CyberCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Subjects (${dash.subjects.length}) & Slots (${dash.slots.length})',
                            style: AppTheme.poppins(
                              fontWeight: FontWeight.w600,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: () => _showQuickAddSubjectDialog(context),
                          icon: const Icon(Icons.add, size: 17),
                          label: const Text('Add'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: dash.subjects.map((sub) {
                        return Chip(
                          backgroundColor: AppTheme.surfaceElevated,
                          side: BorderSide(
                            color: AppTheme.monochromeSubjectTone(sub.colorHex)
                                .withValues(alpha: 0.5),
                          ),
                          label: Text(
                            sub.shortCode,
                            style: AppTheme.pixel(fontSize: 12),
                          ),
                          onDeleted: sub.id != null
                              ? () => ref
                                  .read(appStateProvider.notifier)
                                  .deleteSubject(sub.id!)
                              : null,
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: dash.subjects.isEmpty
                            ? null
                            : () => _showQuickAddSlotDialog(
                                  context,
                                  dash.subjects,
                                ),
                        icon: const Icon(Icons.schedule_rounded, size: 17),
                        label: const Text('Add Weekly Timetable Slot'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(
                        'View / Edit Weekly Slots (${dash.slots.length})',
                        style: AppTheme.pixel(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      children: dash.slots.map((slot) {
                        final sub = slot.subjectId != null
                            ? dash.subjectsById[slot.subjectId!]
                            : null;
                        final label = slot.isFree
                            ? 'FREE SESSION'
                            : '${sub?.shortCode ?? 'CLASS'}${slot.periodWeight > 1 ? ' (${slot.periodWeight}H LAB)' : ''}';
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(label, style: AppTheme.pixel(fontSize: 12.5)),
                          subtitle: Text(
                            '${AppDateUtils.weekdayShort(slot.dayOfWeek)} • ${slot.startTime}-${slot.endTime}',
                            style: AppTheme.pixel(
                              fontSize: 11,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, size: 18),
                            onPressed: slot.id != null
                                ? () => ref
                                    .read(appStateProvider.notifier)
                                    .deleteTimetableSlot(slot.id!)
                                : null,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Gemini OCR API Key
              CyberCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Gemini 2.5 Flash OCR Key',
                            style: AppTheme.poppins(
                              fontWeight: FontWeight.w600,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const CyberBadge(
                          label: 'OPTIONAL',
                          color: AppTheme.textSecondary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _apiKeyCtrl,
                      obscureText: _obscureApiKey,
                      decoration: InputDecoration(
                        labelText: 'Gemini API Key',
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureApiKey
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _obscureApiKey = !_obscureApiKey),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () async {
                          await ref
                              .read(appStateProvider.notifier)
                              .setGeminiApiKey(_apiKeyCtrl.text);
                          if (context.mounted) {
                            showAppleToast(context, 'Gemini API key saved.');
                          }
                        },
                        child: const Text('Save API Key'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // System, Widget, Backup & Reset
              CyberCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.widgets_outlined,
                        color: AppTheme.inkWhite,
                      ),
                      title: Text(
                        'Pin / Sync Home Screen Widget',
                        style: AppTheme.pixel(fontSize: 13),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: AppTheme.textMuted,
                      ),
                      onTap: () async {
                        await WidgetSyncService.instance.syncWidgetFromDatabase();
                        try {
                          await HomeWidget.requestPinWidget(
                            qualifiedAndroidName: androidWidgetQualifiedName,
                          );
                        } catch (_) {}
                      },
                    ),
                    const Divider(height: 4),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.notifications_active_outlined,
                        color: AppTheme.textSecondary,
                      ),
                      title: Text(
                        'Request Notification & Exact Alarm Access',
                        style: AppTheme.pixel(fontSize: 13),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: AppTheme.textMuted,
                      ),
                      onTap: () => NotificationService.instance.requestPermissions(),
                    ),
                    const Divider(height: 4),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.download_outlined,
                        color: AppTheme.safeGreen,
                      ),
                      title: Text(
                        'Export / Backup SQLite Database',
                        style: AppTheme.pixel(fontSize: 13),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: AppTheme.textMuted,
                      ),
                      onTap: () async {
                        try {
                          await ref
                              .read(appStateProvider.notifier)
                              .exportDatabaseBackup();
                        } catch (e) {
                          if (context.mounted) {
                            showAppleToast(
                              context,
                              'Export failed: $e',
                              dotColor: AppTheme.dangerRed,
                            );
                          }
                        }
                      },
                    ),
                    const Divider(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.dangerRed,
                          foregroundColor: AppTheme.inkWhite,
                        ),
                        onPressed: () => _confirmResetSemester(context),
                        icon: const Icon(Icons.restart_alt_rounded),
                        label: const Text('Start New Semester'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showQuickAddSubjectDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    var isLab = false;

    await showAppleDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(
            'Add Subject',
            style: AppTheme.poppins(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Subject Name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: codeCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Short Code'),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: AppTheme.inkWhite,
                checkColor: AppTheme.inkBlack,
                title: const Text('Lab Course'),
                value: isLab,
                onChanged: (v) => setModalState(() => isLab = v ?? false),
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
                final name = nameCtrl.text.trim();
                final code = codeCtrl.text.trim().toUpperCase();
                if (name.isEmpty || code.isEmpty) return;
                await ref.read(appStateProvider.notifier).addSubject(
                      Subject(
                        name: name,
                        shortCode: code,
                        colorHex: AppTheme.subjectColorPalette[
                            DateTime.now().millisecond %
                                AppTheme.subjectColorPalette.length],
                        isLab: isLab,
                      ),
                    );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    codeCtrl.dispose();
  }

  Future<void> _showQuickAddSlotDialog(
    BuildContext context,
    List<Subject> subjects,
  ) async {
    var day = 1;
    var isFree = false;
    var subId = subjects.first.id;
    var start = const TimeOfDay(hour: 9, minute: 0);
    var end = const TimeOfDay(hour: 9, minute: 50);
    var weight = 1;

    await showAppleDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(
            'Add Timetable Slot',
            style: AppTheme.poppins(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              DropdownButtonFormField<int>(
                initialValue: day,
                dropdownColor: AppTheme.surfaceElevated,
                decoration: const InputDecoration(labelText: 'Day of Week'),
                items: List.generate(
                  6,
                  (i) => DropdownMenuItem(
                    value: i + 1,
                    child: Text(AppDateUtils.weekdayShort(i + 1)),
                  ),
                ),
                onChanged: (v) {
                  if (v != null) setModalState(() => day = v);
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Expanded(child: Text('Free Session')),
                  CupertinoSwitch(
                    value: isFree,
                    activeTrackColor: AppTheme.safeGreen,
                    onChanged: (v) => setModalState(() => isFree = v),
                  ),
                ],
              ),
              if (!isFree)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: subId,
                    dropdownColor: AppTheme.surfaceElevated,
                    decoration: const InputDecoration(labelText: 'Subject'),
                    items: subjects
                        .where((s) => s.id != null)
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.id!,
                            child: Text(s.shortCode),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => subId = v);
                    },
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final t = await showTimePicker(
                          context: ctx,
                          initialTime: start,
                        );
                        if (t != null) setModalState(() => start = t);
                      },
                      child: Text(
                        AppDateUtils.formatHmFromHourMin(start.hour, start.minute),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final t = await showTimePicker(
                          context: ctx,
                          initialTime: end,
                        );
                        if (t != null) setModalState(() => end = t);
                      },
                      child: Text(
                        AppDateUtils.formatHmFromHourMin(end.hour, end.minute),
                      ),
                    ),
                  ),
                ],
              ),
              if (!isFree)
                DropdownButton<int>(
                  value: weight,
                  dropdownColor: AppTheme.surfaceElevated,
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('1 Period')),
                    DropdownMenuItem(value: 2, child: Text('2 Periods (Lab)')),
                    DropdownMenuItem(value: 3, child: Text('3 Periods (Lab)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setModalState(() => weight = v);
                  },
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
                final sMin = start.hour * 60 + start.minute;
                final eMin = end.hour * 60 + end.minute;
                if (eMin <= sMin) {
                  showAppleToast(
                    context,
                    'End time must be after start time.',
                    dotColor: AppTheme.dangerRed,
                  );
                  return;
                }
                await ref.read(appStateProvider.notifier).addTimetableSlot(
                      TimetableSlot(
                        dayOfWeek: day,
                        startTime: AppDateUtils.formatHmFromHourMin(
                          start.hour,
                          start.minute,
                        ),
                        endTime: AppDateUtils.formatHmFromHourMin(
                          end.hour,
                          end.minute,
                        ),
                        slotType: isFree
                            ? SlotType.freeSession
                            : SlotType.classSession,
                        subjectId: isFree ? null : subId,
                        periodWeight: isFree ? 1 : weight,
                      ),
                    );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save Slot'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmResetSemester(BuildContext context) async {
    final confirmed = await showAppleDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Start New Semester?',
          style: AppTheme.poppins(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'This wipes all subjects, timetable slots, attendance logs, and tasks '
          'and relaunches the Onboarding Wizard.',
          style: AppTheme.poppins(
            fontSize: 13.5,
            color: AppTheme.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.dangerRed,
              foregroundColor: AppTheme.inkWhite,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset Everything'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(appStateProvider.notifier).resetSemester();
    }
  }
}

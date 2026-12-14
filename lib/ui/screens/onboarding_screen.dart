import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/models/semester_config.dart';
import '../../core/models/timetable_slot.dart';
import '../../core/providers/attendance_provider.dart';
import '../../core/services/holiday_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/ocr_timetable_parser.dart';
import '../../core/services/widget_sync_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import '../widgets/apple_components.dart';
import '../widgets/cyber_badge.dart';
import '../widgets/cyber_card.dart';
import '../widgets/markd_brand.dart';
import '../widgets/region_timezone_picker.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  bool _saving = false;

  // Step 1: Semester Bounds
  final _semNameCtrl = TextEditingController(text: 'Even Semester 2026');
  late DateTime _startDate;
  late DateTime _endDate;
  String _stateRegion = 'TN-IN';
  String _timezoneId = 'Asia/Kolkata';
  double _targetPct = 75.0;
  bool _includeSaturdays = false;

  // Step 2: Subjects
  final _subNameCtrl = TextEditingController();
  final _subCodeCtrl = TextEditingController();
  String _selectedColor = AppTheme.subjectColorPalette.first;
  bool _isLab = false;
  final List<DraftSubject> _subjects = [];
  int _tempIdSeq = 1;

  // Step 3: Weekly Timetable
  int _selectedDay = 1;
  final List<DraftTimetableSlot> _slots = [];
  bool _ocrLoading = false;

  // Step 4: Permissions & Widget
  bool? _notifGranted;
  bool? _exactAlarmGranted;
  bool _pinSupported = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startDate = DateTime(now.year, now.month, 1);
    _endDate = DateTime(now.year, now.month, 1).add(const Duration(days: 115));
    _checkPinSupport();
    unawaited(_autoDetectLocale());
  }

  Future<void> _autoDetectLocale() async {
    final detected = await HolidayService.detectDeviceRegionAndTimezone();
    if (!mounted) return;
    setState(() {
      _stateRegion = detected.regionCode;
      _timezoneId = detected.timezoneId;
    });
  }

  Future<void> _checkPinSupport() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final supported = await HomeWidget.isRequestPinWidgetSupported() ?? false;
      if (mounted) setState(() => _pinSupported = supported);
    } catch (_) {}
  }

  @override
  void dispose() {
    _semNameCtrl.dispose();
    _subNameCtrl.dispose();
    _subCodeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const stepTitles = [
      'Semester Bounds',
      'Subject Registry',
      'Weekly Schedule',
      'Alerts & Widget',
    ];

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const FrostedGlassChrome(borderBottom: true),
        title: Row(
          children: [
            const MarkDVectorMark(size: 18),
            const SizedBox(width: 8),
            const MarkDWordmark(fontSize: 20),
            const SizedBox(width: 10),
            CyberBadge(
              label: 'STEP ${_step + 1}/4',
              color: AppTheme.textSecondary,
            ),
          ],
        ),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: List.generate(4, (i) {
                      final active = i <= _step;
                      return Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          height: 3.5,
                          margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
                          decoration: BoxDecoration(
                            color: active
                                ? AppTheme.inkWhite
                                : AppTheme.surfaceFill,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    stepTitles[_step],
                    style: AppTheme.pixel(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0.035, 0),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(_step),
                    child: switch (_step) {
                      0 => _buildStep1Bounds(),
                      1 => _buildStep2Subjects(),
                      2 => _buildStep3Timetable(),
                      _ => _buildStep4Permissions(),
                    },
                  ),
                ),
              ),
            ),
            _buildFooterBar(),
          ],
        ),
      ),
          if (_saving)
            const Positioned.fill(
              child: FrostedGlassChrome(
                child: Center(
                  child: MarkDLoadingIndicator(
                    width: 210,
                    label: 'SYNCING HOLIDAYS & SCHEDULE...',
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFooterBar() {
    return FrostedGlassChrome(
      borderTop: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Row(
          children: [
            if (_step > 0)
              OutlinedButton(
                onPressed: _saving ? null : () => setState(() => _step--),
                child: const Text('Back'),
              )
            else
              const SizedBox.shrink(),
            const Spacer(),
            ElevatedButton(
              onPressed: _saving ? null : _onNextOrFinish,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CupertinoActivityIndicator(
                        color: AppTheme.inkBlack,
                      ),
                    )
                  : Text(
                      _step == 3 ? 'Initialize Command Center' : 'Continue',
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onNextOrFinish() async {
    if (_step == 0) {
      if (_semNameCtrl.text.trim().isEmpty) {
        _showSnack('Enter a semester name to continue.');
        return;
      }
      if (_endDate.isBefore(_startDate)) {
        _showSnack('Last working day cannot be before start date.');
        return;
      }
      setState(() => _step = 1);
      return;
    }
    if (_step == 1) {
      if (_subjects.isEmpty) {
        _showSnack('Add at least one subject first.');
        return;
      }
      setState(() => _step = 2);
      return;
    }
    if (_step == 2) {
      if (_slots.isEmpty) {
        _showSnack('Add at least one timetable slot (class or free).');
        return;
      }
      setState(() => _step = 3);
      return;
    }

    setState(() => _saving = true);
    try {
      final config = SemesterConfig(
        semesterName: _semNameCtrl.text.trim(),
        startDate: AppDateUtils.formatYmd(_startDate),
        endDate: AppDateUtils.formatYmd(_endDate),
        targetPercentage: _targetPct,
        stateRegion: _stateRegion,
        timezoneId: _timezoneId,
        includeSaturdays: _includeSaturdays,
      );
      await ref.read(appStateProvider.notifier).completeOnboarding(
            config: config,
            draftSubjects: _subjects,
            draftSlots: _slots,
          );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _buildStep1Bounds() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Auto-Present by Default',
          style: AppTheme.poppins(
            fontSize: 21,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Set your semester once. Completed scheduled classes are logged '
          'present automatically unless marked Bunked, Cancelled, or Holiday.',
          style: AppTheme.poppins(
            color: AppTheme.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w400,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _semNameCtrl,
          decoration: const InputDecoration(
            labelText: 'Semester Name',
            hintText: 'e.g., Sem 4 • B.Tech CSE',
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _DatePickTile(
                label: 'START DATE',
                value: AppDateUtils.formatDisplayDate(_startDate),
                onTap: () => _pickDate(isStart: true),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _DatePickTile(
                label: 'LAST WORKING DAY',
                value: AppDateUtils.formatDisplayDate(_endDate),
                onTap: () => _pickDate(isStart: false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        RegionTimezonePickerSection(
          selectedRegionCode: _stateRegion,
          selectedTimezoneId: _timezoneId,
          onSelectionChanged: (
            regionCode,
            timezoneId, {
            required reloadHolidays,
          }) {
            setState(() {
              _stateRegion = regionCode;
              _timezoneId = timezoneId;
            });
          },
        ),
        const SizedBox(height: 18),
        CyberCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Target Attendance Threshold',
                    style: AppTheme.poppins(
                      fontWeight: FontWeight.w500,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    '${_targetPct.toStringAsFixed(0)}%',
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
                value: _targetPct,
                onChanged: (v) => setState(() => _targetPct = v.roundToDouble()),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '50%',
                    style: AppTheme.pixel(fontSize: 11, color: AppTheme.textMuted),
                  ),
                  Text(
                    '75% STANDARD',
                    style: AppTheme.pixel(fontSize: 11, color: AppTheme.textSecondary),
                  ),
                  Text(
                    '95%',
                    style: AppTheme.pixel(fontSize: 11, color: AppTheme.textMuted),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        CyberCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Include Saturdays as Working Days',
                      style: AppTheme.poppins(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'OFF = Mon–Fri • ON = Mon–Sat',
                      style: AppTheme.pixel(
                        color: AppTheme.textMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              CupertinoSwitch(
                value: _includeSaturdays,
                activeTrackColor: AppTheme.safeGreen,
                onChanged: (v) => setState(() => _includeSaturdays = v),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2025, 1, 1),
      lastDate: DateTime(2028, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) {
          _endDate = _startDate.add(const Duration(days: 90));
        }
      } else {
        _endDate = picked;
      }
    });
  }

  Widget _buildStep2Subjects() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Add Courses & Labs',
                style: AppTheme.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _addSamplePack,
              icon: const Icon(Icons.bolt_rounded, size: 17),
              label: const Text('Sample Pack'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        CyberCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _subNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Subject Name',
                        hintText: 'Database Systems',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _subCodeCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Code',
                        hintText: 'DBMS',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: AppTheme.subjectColorPalette.map((hex) {
                        final selected = hex == _selectedColor;
                        final c = AppTheme.parseHexColor(hex);
                        return GestureDetector(
                          onTap: () => setState(() => _selectedColor = hex),
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected
                                    ? AppTheme.safeGreen
                                    : AppTheme.surfaceBorder,
                                width: selected ? 2.5 : 1,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  Row(
                    children: [
                      Checkbox(
                        value: _isLab,
                        activeColor: AppTheme.inkWhite,
                        checkColor: AppTheme.inkBlack,
                        onChanged: (v) => setState(() => _isLab = v ?? false),
                      ),
                      Text('Lab', style: AppTheme.pixel(fontSize: 12.5)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _addSubjectFromForm,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add Subject'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_subjects.isEmpty)
          CyberCard(
            padding: const EdgeInsets.all(20),
            child: SizedBox(
              width: double.infinity,
              child: Text(
                'No subjects added yet. Add your courses above or tap Sample Pack.',
                textAlign: TextAlign.center,
                style: AppTheme.poppins(
                  color: AppTheme.textMuted,
                  fontSize: 13,
                ),
              ),
            ),
          )
        else
          ..._subjects.map((sub) {
            final c = AppTheme.monochromeSubjectTone(sub.colorHex);
            return CyberCard(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              radius: 16,
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 32,
                    decoration: BoxDecoration(
                      color: c,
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
                            Flexible(
                              child: Text(
                                sub.shortCode,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.pixel(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.inkWhite,
                                ),
                              ),
                            ),
                            if (sub.isLab) ...[
                              const SizedBox(width: 8),
                              const CyberBadge(
                                label: 'LAB',
                                color: AppTheme.textSecondary,
                              ),
                            ],
                          ],
                        ),
                        Text(
                          sub.name,
                          style: AppTheme.poppins(
                            fontSize: 13,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppTheme.dangerRed,
                    ),
                    onPressed: () {
                      setState(() {
                        _subjects.removeWhere((s) => s.tempId == sub.tempId);
                        _slots.removeWhere((sl) => sl.subjectTempId == sub.tempId);
                      });
                    },
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  void _addSubjectFromForm() {
    final name = _subNameCtrl.text.trim();
    final code = _subCodeCtrl.text.trim().toUpperCase();
    if (name.isEmpty || code.isEmpty) {
      _showSnack('Enter both subject name and short code.');
      return;
    }
    setState(() {
      _subjects.add(
        DraftSubject(
          tempId: 'sub_${_tempIdSeq++}',
          name: name,
          shortCode: code,
          colorHex: _selectedColor,
          isLab: _isLab,
        ),
      );
      _subNameCtrl.clear();
      _subCodeCtrl.clear();
      _isLab = false;
      _selectedColor = AppTheme.subjectColorPalette[
          _subjects.length % AppTheme.subjectColorPalette.length];
    });
  }

  void _addSamplePack() {
    if (_subjects.isNotEmpty) return;
    setState(() {
      final dbms = DraftSubject(
        tempId: 'sub_${_tempIdSeq++}',
        name: 'Database Management Systems',
        shortCode: 'DBMS',
        colorHex: '#FFFFFF',
      );
      final os = DraftSubject(
        tempId: 'sub_${_tempIdSeq++}',
        name: 'Operating Systems',
        shortCode: 'OS',
        colorHex: '#D1D1D6',
      );
      final cn = DraftSubject(
        tempId: 'sub_${_tempIdSeq++}',
        name: 'Computer Networks',
        shortCode: 'CN',
        colorHex: '#AEAEB2',
      );
      final osLab = DraftSubject(
        tempId: 'sub_${_tempIdSeq++}',
        name: 'OS & Networks Lab',
        shortCode: 'OS-LAB',
        colorHex: '#8E8E93',
        isLab: true,
      );
      _subjects.addAll([dbms, os, cn, osLab]);

      for (var day = 1; day <= 5; day++) {
        _slots.addAll([
          DraftTimetableSlot(
            dayOfWeek: day,
            startTime: '09:00',
            endTime: '09:50',
            slotType: SlotType.classSession,
            subjectTempId: day.isOdd ? dbms.tempId : os.tempId,
            periodWeight: 1,
          ),
          DraftTimetableSlot(
            dayOfWeek: day,
            startTime: '10:00',
            endTime: '10:50',
            slotType: SlotType.classSession,
            subjectTempId: cn.tempId,
            periodWeight: 1,
          ),
          DraftTimetableSlot(
            dayOfWeek: day,
            startTime: '11:00',
            endTime: '11:50',
            slotType: SlotType.freeSession,
            periodWeight: 1,
          ),
          if (day == 2 || day == 4)
            DraftTimetableSlot(
              dayOfWeek: day,
              startTime: '14:00',
              endTime: '15:40',
              slotType: SlotType.classSession,
              subjectTempId: osLab.tempId,
              periodWeight: 2,
            ),
        ]);
      }
    });
  }

  Widget _buildStep3Timetable() {
    final daySlots = _slots
        .where((s) => s.dayOfWeek == _selectedDay)
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));

    final subByTemp = {for (final s in _subjects) s.tempId: s};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CyberCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(
                Icons.document_scanner_outlined,
                color: AppTheme.inkWhite,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Upload Timetable Screenshot',
                      style: AppTheme.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      'Gemini 2.5 Flash Vision extracts classes, labs & free hours',
                      style: AppTheme.pixel(
                        color: AppTheme.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton(
                onPressed: _ocrLoading ? null : _runOcrImport,
                child: _ocrLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CupertinoActivityIndicator(
                          color: AppTheme.inkBlack,
                        ),
                      )
                    : const Text('Scan'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 42,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: 6,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, idx) {
              final day = idx + 1;
              final selected = day == _selectedDay;
              final isSatDisabled = day == 6 && !_includeSaturdays;
              return ChoiceChip(
                showCheckmark: false,
                label: Text(
                  AppDateUtils.weekdayShort(day) + (isSatDisabled ? ' (OFF)' : ''),
                  style: AppTheme.pixel(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? AppTheme.inkBlack : AppTheme.textSecondary,
                  ),
                ),
                selected: selected,
                selectedColor: AppTheme.inkWhite,
                backgroundColor: AppTheme.surfaceBg,
                side: BorderSide(
                  color: selected ? AppTheme.inkWhite : AppTheme.surfaceBorder,
                ),
                onSelected: (_) => setState(() => _selectedDay = day),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                '${AppDateUtils.weekdayShort(_selectedDay)} PERIODS (${daySlots.length})',
                style: AppTheme.pixel(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => _showAddSlotDialog(_selectedDay),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('Add Slot / Free'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (daySlots.isEmpty)
          CyberCard(
            padding: const EdgeInsets.all(20),
            child: SizedBox(
              width: double.infinity,
              child: Text(
                'No periods scheduled for this day yet. Tap "Add Slot / Free" above.',
                textAlign: TextAlign.center,
                style: AppTheme.poppins(
                  color: AppTheme.textMuted,
                  fontSize: 13,
                ),
              ),
            ),
          )
        else
          ...daySlots.map((slot) {
            final sub = slot.subjectTempId != null
                ? subByTemp[slot.subjectTempId!]
                : null;

            return CyberCard(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              radius: 16,
              child: Row(
                children: [
                  Text(
                    '${slot.startTime}-${slot.endTime}',
                    style: AppTheme.pixel(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: slot.slotType == SlotType.freeSession
                        ? const CyberBadge(
                            label: 'FREE SESSION',
                            color: AppTheme.textSecondary,
                          )
                        : Row(
                            children: [
                              CyberBadge(
                                label: sub?.shortCode ?? 'CLASS',
                                color: AppTheme.inkWhite,
                              ),
                              if (slot.periodWeight > 1) ...[
                                const SizedBox(width: 6),
                                CyberBadge(
                                  label: '${slot.periodWeight}H LAB',
                                  color: AppTheme.textSecondary,
                                ),
                              ],
                            ],
                          ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppTheme.textMuted,
                    ),
                    onPressed: () {
                      setState(() => _slots.remove(slot));
                    },
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Future<void> _showAddSlotDialog(int day) async {
    var isFree = false;
    var selectedSubTempId = _subjects.first.tempId;
    var startTime = const TimeOfDay(hour: 9, minute: 0);
    var endTime = const TimeOfDay(hour: 9, minute: 50);
    var weight = 1;

    await showAppleDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              title: Text(
                'Add ${AppDateUtils.weekdayShort(day)} Slot',
                style: AppTheme.poppins(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                children: [
                  CupertinoSlidingSegmentedControl<bool>(
                    backgroundColor: AppTheme.surfaceFill,
                    thumbColor: AppTheme.inkWhite,
                    groupValue: isFree,
                    children: {
                      false: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          'Class / Lab',
                          style: AppTheme.pixel(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: !isFree
                                ? AppTheme.inkBlack
                                : AppTheme.textSecondary,
                          ),
                        ),
                      ),
                      true: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          'Free Session',
                          style: AppTheme.pixel(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isFree
                                ? AppTheme.inkBlack
                                : AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    },
                    onValueChanged: (s) {
                      if (s != null) setModalState(() => isFree = s);
                    },
                  ),
                  const SizedBox(height: 14),
                  if (!isFree) ...[
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: selectedSubTempId,
                      dropdownColor: AppTheme.surfaceElevated,
                      decoration: const InputDecoration(labelText: 'Subject'),
                      items: _subjects
                          .map(
                            (s) => DropdownMenuItem(
                              value: s.tempId,
                              child: Text('${s.shortCode} • ${s.name}'),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() {
                            selectedSubTempId = val;
                            final sub =
                                _subjects.firstWhere((e) => e.tempId == val);
                            if (sub.isLab && weight == 1) weight = 2;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Period Weight'),
                        DropdownButton<int>(
                          value: weight,
                          dropdownColor: AppTheme.surfaceElevated,
                          items: const [
                            DropdownMenuItem(value: 1, child: Text('1 hr')),
                            DropdownMenuItem(value: 2, child: Text('2 hrs (Lab)')),
                            DropdownMenuItem(value: 3, child: Text('3 hrs (Lab)')),
                          ],
                          onChanged: (v) {
                            if (v != null) setModalState(() => weight = v);
                          },
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: ctx,
                              initialTime: startTime,
                            );
                            if (picked != null) {
                              setModalState(() => startTime = picked);
                            }
                          },
                          child: Text(
                            'Start ${AppDateUtils.formatHmFromHourMin(startTime.hour, startTime.minute)}',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: ctx,
                              initialTime: endTime,
                            );
                            if (picked != null) {
                              setModalState(() => endTime = picked);
                            }
                          },
                          child: Text(
                            'End ${AppDateUtils.formatHmFromHourMin(endTime.hour, endTime.minute)}',
                          ),
                        ),
                      ),
                    ],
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
                  onPressed: () {
                    final sMin = startTime.hour * 60 + startTime.minute;
                    final eMin = endTime.hour * 60 + endTime.minute;
                    if (eMin <= sMin) {
                      _showSnack('End time must be after start time.');
                      return;
                    }
                    setState(() {
                      _slots.add(
                        DraftTimetableSlot(
                          dayOfWeek: day,
                          startTime: AppDateUtils.formatHmFromHourMin(
                            startTime.hour,
                            startTime.minute,
                          ),
                          endTime: AppDateUtils.formatHmFromHourMin(
                            endTime.hour,
                            endTime.minute,
                          ),
                          slotType: isFree
                              ? SlotType.freeSession
                              : SlotType.classSession,
                          subjectTempId: isFree ? null : selectedSubTempId,
                          periodWeight: isFree ? 1 : weight,
                        ),
                      );
                    });
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Add Slot'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _runOcrImport() async {
    var apiKey = ref.read(appStateProvider).value?.geminiApiKey ?? '';
    if (apiKey.isEmpty) {
      final entered = await _promptApiKeyDialog();
      if (entered == null || entered.trim().isEmpty || !mounted) return;
      apiKey = entered.trim();
      await ref.read(appStateProvider.notifier).setGeminiApiKey(apiKey);
      if (!mounted) return;
    }

    final picker = ImagePicker();
    final file =
        await picker.pickImage(source: ImageSource.gallery, imageQuality: 88);
    if (file == null || !mounted) return;

    setState(() => _ocrLoading = true);
    try {
      final bytes = await file.readAsBytes();
      final mime = file.path.toLowerCase().endsWith('.png')
          ? 'image/png'
          : 'image/jpeg';
      final parsed = await OcrTimetableParser().parseImageWithGemini(
        imageBytes: bytes,
        mimeType: mime,
        apiKey: apiKey,
      );
      if (!mounted) return;

      setState(() {
        final codeToTempId = <String, String>{
          for (final s in _subjects) s.shortCode.toUpperCase(): s.tempId,
        };
        for (final ps in parsed.subjects) {
          if (!codeToTempId.containsKey(ps.shortCode)) {
            final id = 'sub_${_tempIdSeq++}';
            codeToTempId[ps.shortCode] = id;
            _subjects.add(
              DraftSubject(
                tempId: id,
                name: ps.name,
                shortCode: ps.shortCode,
                colorHex: ps.colorHex,
                isLab: ps.isLab,
              ),
            );
          }
        }
        for (final slot in parsed.slots) {
          _slots.add(
            DraftTimetableSlot(
              dayOfWeek: slot.dayOfWeek,
              startTime: slot.startTime,
              endTime: slot.endTime,
              slotType: slot.slotType,
              subjectTempId: slot.subjectCode != null
                  ? codeToTempId[slot.subjectCode!]
                  : null,
              periodWeight: slot.periodWeight,
            ),
          );
        }
      });
      _showSnack(
        'Imported ${parsed.subjects.length} subjects & ${parsed.slots.length} slots.',
      );
    } catch (e) {
      _showSnack('OCR error: $e');
    } finally {
      if (mounted) setState(() => _ocrLoading = false);
    }
  }

  Future<String?> _promptApiKeyDialog() async {
    final ctrl = TextEditingController();
    final key = await showAppleDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Gemini 2.5 Flash API Key',
          style: AppTheme.poppins(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'API Key',
            hintText: 'AIza...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Save & Scan'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return key;
  }

  Widget _buildStep4Permissions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Haptic Alerts & Home Widget',
          style: AppTheme.poppins(
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Enable pre-class alerts with lock-screen Bunk actions and pin the '
          '4x2 live attendance widget to your Home Screen.',
          style: AppTheme.poppins(
            color: AppTheme.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w400,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 18),
        _PermissionCard(
          icon: Icons.notifications_active_outlined,
          title: 'Notifications & Exact Alarms',
          subtitle:
              'Pre-class alerts (5 min before lecture) and 48h/24h/2h task reminders.',
          statusBadge: _notifGranted == true && _exactAlarmGranted == true
              ? const CyberBadge(label: 'GRANTED', color: AppTheme.safeGreen)
              : null,
          buttonLabel: 'Grant Alert Permissions',
          onPressed: () async {
            final res = await NotificationService.instance.requestPermissions();
            if (mounted) {
              setState(() {
                _notifGranted = res.notifications;
                _exactAlarmGranted = res.exactAlarms;
              });
            }
          },
        ),
        const SizedBox(height: 12),
        _PermissionCard(
          icon: Icons.widgets_outlined,
          title: '4x2 Live Home Screen Widget',
          subtitle: _pinSupported
              ? 'View overall %, active slot, next deadline, and tap BUNK from launcher.'
              : 'Add the "markD Live Command" 4x2 widget from your launcher tray.',
          buttonLabel: 'Pin Home Screen Widget',
          onPressed: () async {
            try {
              await HomeWidget.requestPinWidget(
                qualifiedAndroidName: androidWidgetQualifiedName,
              );
            } catch (e) {
              _showSnack('Use launcher widget picker to add markD ($e)');
            }
          },
        ),
      ],
    );
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    showAppleToast(context, msg, dotColor: AppTheme.inkWhite);
  }
}

class _DatePickTile extends StatelessWidget {
  const _DatePickTile({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CyberCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      backgroundColor: AppTheme.surfaceElevated,
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTheme.pixel(fontSize: 10, color: AppTheme.textMuted),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTheme.pixel(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: AppTheme.inkWhite,
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.onPressed,
    this.statusBadge,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String buttonLabel;
  final VoidCallback onPressed;
  final Widget? statusBadge;

  @override
  Widget build(BuildContext context) {
    return CyberCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppTheme.inkWhite, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: AppTheme.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
              ),
              ?statusBadge,
            ],
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: AppTheme.poppins(
              color: AppTheme.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w400,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onPressed,
              child: Text(buttonLabel),
            ),
          ),
        ],
      ),
    );
  }
}

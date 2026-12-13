import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/services/holiday_service.dart';
import '../../core/theme/app_theme.dart';
import 'apple_components.dart';

/// Shared searchable Country / Holiday Region + IANA Timezone selector section
/// used across both Onboarding Step 1 and Settings.
class RegionTimezonePickerSection extends StatelessWidget {
  const RegionTimezonePickerSection({
    super.key,
    required this.selectedRegionCode,
    required this.selectedTimezoneId,
    required this.onSelectionChanged,
    this.onSyncOnline,
    this.syncingOnline = false,
  });

  final String selectedRegionCode;
  final String selectedTimezoneId;
  final FutureOr<void> Function(
    String regionCode,
    String timezoneId, {
    required bool reloadHolidays,
  }) onSelectionChanged;
  final Future<void> Function(String regionCode)? onSyncOnline;
  final bool syncingOnline;

  String _timezoneDisplayName(String id) {
    for (final tz in HolidayService.supportedTimezones) {
      if (tz.id == id) return tz.label;
    }
    return id;
  }

  Future<void> _openRegionPicker(BuildContext context) async {
    final picked = await showModalBottomSheet<RegionOption>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _RegionSearchSheet(selectedCode: selectedRegionCode),
    );
    if (picked == null || !context.mounted) return;
    final nextTz = picked.defaultTimezone.isNotEmpty
        ? picked.defaultTimezone
        : selectedTimezoneId;
    await onSelectionChanged(
      picked.code,
      nextTz,
      reloadHolidays: true,
    );
  }

  Future<void> _openTimezonePicker(BuildContext context) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _TimezoneSearchSheet(selectedId: selectedTimezoneId),
    );
    if (picked == null || picked.trim().isEmpty || !context.mounted) return;
    await onSelectionChanged(
      selectedRegionCode,
      picked.trim(),
      reloadHolidays: false,
    );
  }

  Future<void> _autoDetect(BuildContext context) async {
    final detected = await HolidayService.detectDeviceRegionAndTimezone();
    if (!context.mounted) return;
    await onSelectionChanged(
      detected.regionCode,
      detected.timezoneId,
      reloadHolidays: true,
    );
    if (context.mounted) {
      showAppleToast(
        context,
        'Detected ${detected.regionCode} • ${detected.timezoneId}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'COUNTRY HOLIDAYS & TIMEZONE',
                style: AppTheme.pixel(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
            ApplePressable(
              onTap: () => _autoDetect(context),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppTheme.hairlineLight),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.my_location_rounded,
                      size: 13,
                      color: AppTheme.inkWhite,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Auto-Detect',
                      style: AppTheme.pixel(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.inkWhite,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _SelectorField(
          label: 'Country / Holiday Region',
          value: HolidayService.resolveRegionName(selectedRegionCode),
          trailingBadge: selectedRegionCode,
          icon: Icons.public_rounded,
          onTap: () => _openRegionPicker(context),
        ),
        const SizedBox(height: 10),
        _SelectorField(
          label: 'Timezone (IANA)',
          value: _timezoneDisplayName(selectedTimezoneId),
          trailingBadge: 'TZ',
          icon: Icons.schedule_rounded,
          onTap: () => _openTimezonePicker(context),
        ),
        if (onSyncOnline != null) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: syncingOnline
                  ? null
                  : () => onSyncOnline!(selectedRegionCode),
              icon: syncingOnline
                  ? const CupertinoActivityIndicator(radius: 8)
                  : const Icon(Icons.cloud_download_outlined, size: 17),
              label: Text(
                syncingOnline
                    ? 'Syncing Public Holidays...'
                    : 'Sync Online Holidays ($selectedRegionCode)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SelectorField extends StatelessWidget {
  const _SelectorField({
    required this.label,
    required this.value,
    required this.trailingBadge,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final String trailingBadge;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ApplePressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: AppTheme.appleCardDecoration(
          backgroundColor: AppTheme.surfaceElevated,
          borderColor: AppTheme.surfaceBorder,
          radius: 14,
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppTheme.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppTheme.pixel(
                      fontSize: 10.5,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppTheme.surfaceFill,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.surfaceBorder),
              ),
              child: Text(
                trailingBadge,
                style: AppTheme.pixel(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.inkWhite,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppTheme.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

class _RegionSearchSheet extends StatefulWidget {
  const _RegionSearchSheet({required this.selectedCode});
  final String selectedCode;

  @override
  State<_RegionSearchSheet> createState() => _RegionSearchSheetState();
}

class _RegionSearchSheetState extends State<_RegionSearchSheet> {
  static List<RegionOption>? _cachedOnlineCountries;

  final _searchCtrl = TextEditingController();
  bool _loadingOnline = false;
  String? _onlineError;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchOnlineCountries() async {
    setState(() {
      _loadingOnline = true;
      _onlineError = null;
    });
    final list = await HolidayService().fetchAvailableCountriesOnline();
    if (!mounted) return;
    setState(() {
      _loadingOnline = false;
      if (list.isEmpty) {
        _onlineError = 'Offline or unavailable — using bundled countries.';
      } else {
        _cachedOnlineCountries = list;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bundled = HolidayService.supportedRegions;
    final bundledCodes = bundled.map((e) => e.code).toSet();
    final onlineOnly = (_cachedOnlineCountries ?? const <RegionOption>[])
        .where((e) => !bundledCodes.contains(e.code))
        .toList();

    final q = _query.trim().toLowerCase();
    bool matches(RegionOption r) =>
        q.isEmpty ||
        r.name.toLowerCase().contains(q) ||
        r.code.toLowerCase().contains(q) ||
        r.group.toLowerCase().contains(q);

    final indiaItems =
        bundled.where((r) => r.group == 'India' && matches(r)).toList();
    final globalItems =
        bundled.where((r) => r.group != 'India' && matches(r)).toList();
    final onlineItems = onlineOnly.where(matches).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.92,
        minChildSize: 0.45,
        builder: (_, scrollCtrl) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.surfaceBorder,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Select Country / Region',
                    style: AppTheme.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.inkWhite,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: const InputDecoration(
                      hintText: 'Search country, state, or code (e.g. US, JP)...',
                      prefixIcon: Icon(Icons.search_rounded, size: 19),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _loadingOnline ? null : _fetchOnlineCountries,
                        icon: _loadingOnline
                            ? const CupertinoActivityIndicator(radius: 8)
                            : const Icon(Icons.language_rounded, size: 16),
                        label: Text(
                          _cachedOnlineCountries == null
                              ? 'Browse 100+ Online Countries'
                              : 'Online Countries Loaded (${onlineOnly.length}+)',
                        ),
                      ),
                    ],
                  ),
                  if (_onlineError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _onlineError!,
                      style: AppTheme.pixel(
                        fontSize: 11,
                        color: AppTheme.warnOrange,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  if (indiaItems.isNotEmpty) ...[
                    _groupLabel('INDIA REGIONAL HOLIDAYS (OFFLINE)'),
                    ...indiaItems.map((r) => _buildOption(context, r)),
                  ],
                  if (globalItems.isNotEmpty) ...[
                    _groupLabel('GLOBAL COUNTRIES (OFFLINE BUNDLED)'),
                    ...globalItems.map((r) => _buildOption(context, r)),
                  ],
                  if (onlineItems.isNotEmpty) ...[
                    _groupLabel('LIVE COUNTRIES (DATE.NAGER.AT)'),
                    ...onlineItems.map((r) => _buildOption(context, r)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: Text(
        label,
        style: AppTheme.pixel(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: AppTheme.textMuted,
        ),
      ),
    );
  }

  Widget _buildOption(BuildContext context, RegionOption r) {
    final selected = r.code == widget.selectedCode;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      tileColor: selected ? AppTheme.surfaceElevated : Colors.transparent,
      title: Text(
        r.name,
        style: AppTheme.poppins(
          fontSize: 14,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: AppTheme.inkWhite,
        ),
      ),
      subtitle: r.defaultTimezone.isEmpty
          ? Text(
              'Online nationwide holidays (${r.code})',
              style: AppTheme.pixel(fontSize: 11, color: AppTheme.textMuted),
            )
          : Text(
              '${r.code} • ${r.defaultTimezone}',
              style: AppTheme.pixel(fontSize: 11, color: AppTheme.textMuted),
            ),
      trailing: selected
          ? const Icon(Icons.check_circle_rounded, color: AppTheme.safeGreen)
          : null,
      onTap: () => Navigator.of(context).pop(r),
    );
  }
}

class _TimezoneSearchSheet extends StatefulWidget {
  const _TimezoneSearchSheet({required this.selectedId});
  final String selectedId;

  @override
  State<_TimezoneSearchSheet> createState() => _TimezoneSearchSheetState();
}

class _TimezoneSearchSheetState extends State<_TimezoneSearchSheet> {
  final _ctrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final items = HolidayService.supportedTimezones.where((t) {
      return q.isEmpty ||
          t.id.toLowerCase().contains(q) ||
          t.label.toLowerCase().contains(q);
    }).toList();

    final hasCustomCandidate = _query.trim().contains('/') &&
        !HolidayService.supportedTimezones
            .any((t) => t.id.toLowerCase() == q);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.68,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        builder: (_, scrollCtrl) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.surfaceBorder,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Select Timezone',
                    style: AppTheme.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.inkWhite,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _ctrl,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: const InputDecoration(
                      hintText: 'Search city or IANA ID (e.g. America/New_York)',
                      prefixIcon: Icon(Icons.search_rounded, size: 19),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  if (hasCustomCandidate)
                    ListTile(
                      title: Text(
                        'Use "${_query.trim()}"',
                        style: AppTheme.pixel(
                          fontSize: 13,
                          color: AppTheme.safeGreen,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.arrow_forward_rounded,
                        color: AppTheme.safeGreen,
                      ),
                      onTap: () => Navigator.of(context).pop(_query.trim()),
                    ),
                  ...items.map((t) {
                    final selected = t.id == widget.selectedId;
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      tileColor: selected
                          ? AppTheme.surfaceElevated
                          : Colors.transparent,
                      title: Text(
                        t.label,
                        style: AppTheme.poppins(
                          fontSize: 13.5,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w400,
                          color: AppTheme.inkWhite,
                        ),
                      ),
                      trailing: selected
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: AppTheme.safeGreen,
                            )
                          : null,
                      onTap: () => Navigator.of(context).pop(t.id),
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

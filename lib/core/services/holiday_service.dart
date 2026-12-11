import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:http/http.dart' as http;

import '../database/db_helper.dart';
import '../models/holiday.dart';
import 'auto_attendance_engine.dart';

class RegionOption {
  const RegionOption({
    required this.code,
    required this.name,
    required this.group,
    required this.defaultTimezone,
    this.iso2Country,
    this.isBundled = true,
  });

  final String code;
  final String name;
  final String group;
  final String defaultTimezone;
  final String? iso2Country;
  final bool isBundled;
}

class TimezoneOption {
  const TimezoneOption({required this.id, required this.label});

  final String id;
  final String label;
}

class HolidayService {
  HolidayService({
    DatabaseHelper? db,
    Future<String> Function()? jsonLoader,
  })  : _db = db ?? DatabaseHelper.instance,
        _jsonLoader = jsonLoader ??
            (() => rootBundle.loadString(
                  'assets/holidays/world_holidays_2026_2027.json',
                ));

  final DatabaseHelper _db;
  final Future<String> Function() _jsonLoader;

  static const List<RegionOption> supportedRegions = [
    RegionOption(
      code: 'TN-IN',
      name: 'India • Tamil Nadu',
      group: 'India',
      defaultTimezone: 'Asia/Kolkata',
    ),
    RegionOption(
      code: 'KA-IN',
      name: 'India • Karnataka',
      group: 'India',
      defaultTimezone: 'Asia/Kolkata',
    ),
    RegionOption(
      code: 'MH-IN',
      name: 'India • Maharashtra',
      group: 'India',
      defaultTimezone: 'Asia/Kolkata',
    ),
    RegionOption(
      code: 'DL-IN',
      name: 'India • Delhi NCR',
      group: 'India',
      defaultTimezone: 'Asia/Kolkata',
    ),
    RegionOption(
      code: 'CENTRAL-IN',
      name: 'India • Central Gazetted',
      group: 'India',
      defaultTimezone: 'Asia/Kolkata',
    ),
    RegionOption(
      code: 'US',
      name: 'United States',
      group: 'Global',
      defaultTimezone: 'America/New_York',
      iso2Country: 'US',
    ),
    RegionOption(
      code: 'GB',
      name: 'United Kingdom',
      group: 'Global',
      defaultTimezone: 'Europe/London',
      iso2Country: 'GB',
    ),
    RegionOption(
      code: 'CA',
      name: 'Canada',
      group: 'Global',
      defaultTimezone: 'America/Toronto',
      iso2Country: 'CA',
    ),
    RegionOption(
      code: 'AU',
      name: 'Australia',
      group: 'Global',
      defaultTimezone: 'Australia/Sydney',
      iso2Country: 'AU',
    ),
    RegionOption(
      code: 'DE',
      name: 'Germany',
      group: 'Global',
      defaultTimezone: 'Europe/Berlin',
      iso2Country: 'DE',
    ),
    RegionOption(
      code: 'FR',
      name: 'France',
      group: 'Global',
      defaultTimezone: 'Europe/Paris',
      iso2Country: 'FR',
    ),
    RegionOption(
      code: 'SG',
      name: 'Singapore',
      group: 'Global',
      defaultTimezone: 'Asia/Singapore',
      iso2Country: 'SG',
    ),
    RegionOption(
      code: 'AE',
      name: 'United Arab Emirates',
      group: 'Global',
      defaultTimezone: 'Asia/Dubai',
      iso2Country: 'AE',
    ),
    RegionOption(
      code: 'JP',
      name: 'Japan',
      group: 'Global',
      defaultTimezone: 'Asia/Tokyo',
      iso2Country: 'JP',
    ),
    RegionOption(
      code: 'KR',
      name: 'South Korea',
      group: 'Global',
      defaultTimezone: 'Asia/Seoul',
      iso2Country: 'KR',
    ),
    RegionOption(
      code: 'MY',
      name: 'Malaysia',
      group: 'Global',
      defaultTimezone: 'Asia/Kuala_Lumpur',
      iso2Country: 'MY',
    ),
  ];

  static const List<TimezoneOption> supportedTimezones = [
    TimezoneOption(id: 'Asia/Kolkata', label: 'Asia/Kolkata (IST UTC+5:30)'),
    TimezoneOption(id: 'America/New_York', label: 'America/New_York (EST/EDT)'),
    TimezoneOption(id: 'America/Chicago', label: 'America/Chicago (CST/CDT)'),
    TimezoneOption(
      id: 'America/Los_Angeles',
      label: 'America/Los_Angeles (PST/PDT)',
    ),
    TimezoneOption(id: 'America/Toronto', label: 'America/Toronto (EST/EDT)'),
    TimezoneOption(id: 'Europe/London', label: 'Europe/London (GMT/BST)'),
    TimezoneOption(id: 'Europe/Berlin', label: 'Europe/Berlin (CET/CEST)'),
    TimezoneOption(id: 'Europe/Paris', label: 'Europe/Paris (CET/CEST)'),
    TimezoneOption(id: 'Asia/Dubai', label: 'Asia/Dubai (GST UTC+4)'),
    TimezoneOption(id: 'Asia/Singapore', label: 'Asia/Singapore (SGT UTC+8)'),
    TimezoneOption(id: 'Asia/Kuala_Lumpur', label: 'Asia/Kuala_Lumpur (MYT)'),
    TimezoneOption(id: 'Asia/Tokyo', label: 'Asia/Tokyo (JST UTC+9)'),
    TimezoneOption(id: 'Asia/Seoul', label: 'Asia/Seoul (KST UTC+9)'),
    TimezoneOption(
      id: 'Australia/Sydney',
      label: 'Australia/Sydney (AEST/AEDT)',
    ),
  ];

  static final Map<String, String> _cachedRegionNames = <String, String>{};

  static RegionOption? findRegion(String code) {
    for (final r in supportedRegions) {
      if (r.code == code) return r;
    }
    return null;
  }

  static String resolveRegionName(String code) {
    return findRegion(code)?.name ??
        _cachedRegionNames[code] ??
        'Country ($code)';
  }

  static ({String regionCode, String timezoneId}) detectRegionAndTimezone(
    String rawTimezone,
  ) {
    final tz = rawTimezone.trim();
    if (tz == 'Asia/Kolkata' || tz == 'Asia/Calcutta') {
      return (regionCode: 'TN-IN', timezoneId: 'Asia/Kolkata');
    }
    for (final region in supportedRegions) {
      if (region.defaultTimezone == tz) {
        return (regionCode: region.code, timezoneId: tz);
      }
    }
    if (tz.startsWith('America/') && !tz.contains('Toronto')) {
      return (regionCode: 'US', timezoneId: tz);
    }
    if (tz.startsWith('Australia/')) {
      return (regionCode: 'AU', timezoneId: tz);
    }
    if (tz.startsWith('Europe/')) {
      return (regionCode: 'GB', timezoneId: tz);
    }
    return (
      regionCode: 'CENTRAL-IN',
      timezoneId: tz.isNotEmpty ? tz : 'Asia/Kolkata',
    );
  }

  static Future<({String regionCode, String timezoneId})>
      detectDeviceRegionAndTimezone() async {
    try {
      final tzInfo = await FlutterTimezone.getLocalTimezone();
      return detectRegionAndTimezone(tzInfo.identifier);
    } catch (_) {
      return (regionCode: 'TN-IN', timezoneId: 'Asia/Kolkata');
    }
  }

  Future<List<Holiday>> loadBundledHolidaysForRegion(String regionCode) async {
    final raw = await _jsonLoader();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final regions = decoded['regions'] as Map<String, dynamic>? ?? {};
    final isIndiaSubRegion = const {
      'TN-IN',
      'KA-IN',
      'MH-IN',
      'DL-IN',
      'CENTRAL-IN',
    }.contains(regionCode);
    final regionData = (regions[regionCode] ??
        (isIndiaSubRegion ? regions['CENTRAL-IN'] : null)) as Map<String, dynamic>?;
    if (regionData == null) return const [];

    final list = regionData['holidays'] as List<dynamic>? ?? const [];
    return list.map((item) {
      final map = item as Map<String, dynamic>;
      return Holiday(
        date: map['date'] as String,
        title: map['title'] as String,
        type: HolidayType.government,
      );
    }).toList();
  }

  /// Queries `date.nager.at` public holidays for [isoCountryCode] across 2026
  /// & 2027, importing only nationwide (`global == true`) holidays.
  Future<List<Holiday>> fetchHolidaysOnline(
    String isoCountryCode, {
    http.Client? client,
  }) async {
    final code = isoCountryCode.trim().toUpperCase();
    if (code.length != 2) return const [];
    final httpClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      final out = <Holiday>[];
      for (final year in const [2026, 2027]) {
        final uri = Uri.parse(
          'https://date.nager.at/api/v3/PublicHolidays/$year/$code',
        );
        final res =
            await httpClient.get(uri).timeout(const Duration(seconds: 5));
        if (res.statusCode != 200) continue;
        final list = jsonDecode(res.body);
        if (list is! List) continue;
        for (final rawItem in list) {
          if (rawItem is! Map<String, dynamic>) continue;
          if (rawItem['global'] != true) continue;
          final date = rawItem['date'] as String?;
          final name = (rawItem['name'] ?? rawItem['localName']) as String?;
          if (date == null || date.isEmpty || name == null || name.isEmpty) {
            continue;
          }
          out.add(
            Holiday(
              date: date,
              title: name,
              type: HolidayType.government,
            ),
          );
        }
      }
      return out;
    } catch (_) {
      return const [];
    } finally {
      if (shouldClose) httpClient.close();
    }
  }

  /// Fetches the live list of countries supported by `date.nager.at`.
  Future<List<RegionOption>> fetchAvailableCountriesOnline({
    http.Client? client,
  }) async {
    final httpClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      final uri = Uri.parse('https://date.nager.at/api/v3/AvailableCountries');
      final res =
          await httpClient.get(uri).timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return const [];
      final decoded = jsonDecode(res.body);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map((e) {
            final cc = (e['countryCode'] as String? ?? '').toUpperCase();
            final nm = e['name'] as String? ?? cc;
            if (cc.length == 2 && nm.isNotEmpty) {
              _cachedRegionNames[cc] = nm;
            }
            return RegionOption(
              code: cc,
              name: nm,
              group: 'Online Directory',
              defaultTimezone: '',
              iso2Country: cc,
              isBundled: false,
            );
          })
          .where((r) => r.code.length == 2)
          .toList();
    } catch (_) {
      return const [];
    } finally {
      if (shouldClose) httpClient.close();
    }
  }

  /// Replaces government holidays in SQLite with the chosen region's 2026–2027
  /// list while preserving user-toggled `'CUSTOM'` holidays.
  ///
  /// Bundled regions load offline unless [tryOnline] is explicitly requested
  /// (e.g. via Sync Latest Online or for custom non-bundled ISO-2 codes).
  Future<int> preloadHolidaysForRegion(
    String regionCode, {
    bool tryOnline = false,
    http.Client? client,
  }) async {
    final bundledMatch = findRegion(regionCode);
    final iso2 = bundledMatch?.iso2Country ??
        (regionCode.trim().length == 2 ? regionCode.trim().toUpperCase() : null);

    var holidays = const <Holiday>[];
    if ((tryOnline || bundledMatch == null) && iso2 != null) {
      holidays = await fetchHolidaysOnline(iso2, client: client);
    }
    if (holidays.isEmpty) {
      if (bundledMatch != null) {
        holidays = await loadBundledHolidaysForRegion(regionCode);
      } else {
        // Offline / empty online fetch for a non-bundled ISO country: preserve existing data cleanly.
        return 0;
      }
    }

    await _db.replaceGovernmentHolidays(holidays);
    return holidays.length;
  }

  /// Toggles a calendar date as an Unexpected Holiday (`'CUSTOM'`) or removes
  /// an existing holiday and reconciles auto-attendance.
  Future<bool> toggleUnexpectedHoliday(
    String dateYmd, {
    String title = 'Unexpected Holiday',
  }) async {
    final existing = await _db.getHoliday(dateYmd);
    if (existing != null) {
      await _db.deleteHoliday(dateYmd);
      await AutoAttendanceEngine(db: _db).reconcileAttendance();
      return false;
    }

    await _db.upsertHoliday(
      Holiday(
        date: dateYmd,
        title: title,
        type: HolidayType.custom,
      ),
    );
    await _db.deleteLogsForDate(dateYmd);
    return true;
  }
}

import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class AppDateUtils {
  AppDateUtils._();

  static bool _tzInitialized = false;

  /// Ensures the timezone database is initialized before any location lookup.
  static void ensureTimezoneDbInitialized() {
    if (_tzInitialized) return;
    try {
      tz_data.initializeTimeZones();
    } catch (_) {}
    _tzInitialized = true;
  }

  /// Returns wall-clock [DateTime] components representing "now" inside
  /// [timezoneId], initializing the timezone database lazily on first use.
  static DateTime nowInTimezone(String? timezoneId, {DateTime? clockUtc}) {
    final baseUtc = (clockUtc ?? DateTime.now()).toUtc();
    if (timezoneId != null && timezoneId.trim().isNotEmpty) {
      try {
        ensureTimezoneDbInitialized();
        final location = tz.getLocation(timezoneId.trim());
        final zoned = tz.TZDateTime.from(baseUtc, location);
        return DateTime(
          zoned.year,
          zoned.month,
          zoned.day,
          zoned.hour,
          zoned.minute,
          zoned.second,
          zoned.millisecond,
        );
      } catch (_) {}
    }
    return (clockUtc ?? DateTime.now()).toLocal();
  }

  static String formatYmd(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime parseYmd(String ymd) {
    final parts = ymd.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  static DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static String formatHm(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String formatHmFromHourMin(int hour, int minute) {
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  static int parseHmMinutes(String hm) {
    final parts = hm.split(':');
    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }

  static String formatIsoLocalMinute(DateTime dt) {
    final ymd = formatYmd(dt);
    final hm = formatHm(dt);
    return '${ymd}T$hm:00';
  }

  static bool isWorkingWeekday(int weekday, bool includeSaturdays) {
    if (weekday == DateTime.sunday) return false;
    if (weekday == DateTime.saturday && !includeSaturdays) return false;
    return true;
  }

  static String weekdayShort(int weekday) {
    return switch (weekday) {
      1 => 'MON',
      2 => 'TUE',
      3 => 'WED',
      4 => 'THU',
      5 => 'FRI',
      6 => 'SAT',
      7 => 'SUN',
      _ => '',
    };
  }

  static String formatCountdown(Duration duration) {
    if (duration.isNegative) return '0m';
    final days = duration.inDays;
    final hours = duration.inHours.remainder(24);
    final mins = duration.inMinutes.remainder(60);
    if (days > 0) return '${days}d ${hours}h';
    if (hours > 0) return '${hours}h ${mins}m';
    return '${mins}m';
  }

  static String formatDisplayDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}

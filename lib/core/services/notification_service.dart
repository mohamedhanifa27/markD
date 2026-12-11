import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../database/db_helper.dart';
import '../models/academic_task.dart';
import '../models/attendance_log.dart';
import '../models/attendance_stats.dart';
import '../models/holiday.dart';
import '../models/timetable_slot.dart';
import '../utils/date_utils.dart';
import 'auto_attendance_engine.dart';
import 'widget_sync_service.dart';

const String actionBunk = 'ACTION_BUNK';
const String actionCancelled = 'ACTION_CANCELLED';
const String actionTaskDone = 'ACTION_TASK_DONE';

@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.handleNotificationAction(response);
}

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const _classChannelId = 'markd_class_alerts';
  static const _freeChannelId = 'markd_free_sessions';
  static const _taskChannelId = 'markd_task_deadlines';

  static final Int64List _classVibrationPattern =
      Int64List.fromList([0, 250, 150, 250]);
  static final Int64List _freeVibrationPattern = Int64List.fromList([0, 500]);
  static final Int64List _taskVibrationPattern =
      Int64List.fromList([0, 300, 100, 300, 100, 300]);

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  Future<void>? _initFuture;

  Future<void> initialize({
    void Function(NotificationResponse)? onForegroundAction,
  }) {
    if (_initialized || kIsWeb || !Platform.isAndroid) {
      return Future.value();
    }
    return _initFuture ??= _performInitialize(
      onForegroundAction: onForegroundAction,
    );
  }

  Future<void> _performInitialize({
    void Function(NotificationResponse)? onForegroundAction,
  }) async {
    tz_data.initializeTimeZones();
    try {
      final tzInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(tzInfo.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    }

    const androidInit = AndroidInitializationSettings('ic_notification');
    const initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (response) async {
        await handleNotificationAction(response);
        onForegroundAction?.call(response);
      },
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await Future.wait([
        androidPlugin.createNotificationChannel(
          AndroidNotificationChannel(
            _classChannelId,
            'Class Start Alerts',
            description:
                '5-minute pre-class haptic alerts with Bunk/Cancel actions',
            importance: Importance.high,
            enableVibration: true,
            vibrationPattern: _classVibrationPattern,
          ),
        ),
        androidPlugin.createNotificationChannel(
          AndroidNotificationChannel(
            _freeChannelId,
            'Free Session Nudges',
            description: 'Subtle haptic indicator when a free period starts',
            importance: Importance.defaultImportance,
            enableVibration: true,
            vibrationPattern: _freeVibrationPattern,
          ),
        ),
        androidPlugin.createNotificationChannel(
          AndroidNotificationChannel(
            _taskChannelId,
            'Academic Task Deadlines',
            description: '48h, 24h, and 2h reminders for assignments & exams',
            importance: Importance.high,
            enableVibration: true,
            vibrationPattern: _taskVibrationPattern,
          ),
        ),
      ]);
    }

    _initialized = true;
  }

  Future<({bool notifications, bool exactAlarms})> requestPermissions() async {
    if (kIsWeb || !Platform.isAndroid) {
      return (notifications: true, exactAlarms: true);
    }
    await initialize();
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) {
      return (notifications: false, exactAlarms: false);
    }
    final notif = await androidPlugin.requestNotificationsPermission() ?? false;
    final exact = await androidPlugin.requestExactAlarmsPermission() ?? false;
    return (notifications: notif, exactAlarms: exact);
  }

  static Future<void> handleNotificationAction(
    NotificationResponse response, {
    DatabaseHelper? db,
  }) async {
    final payloadRaw = response.payload;
    if (payloadRaw == null || payloadRaw.isEmpty) return;

    Map<String, dynamic> payload;
    try {
      payload = jsonDecode(payloadRaw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    final database = db ?? DatabaseHelper.instance;
    final type = payload['type'] as String?;

    if (type == 'slot') {
      final date = payload['date'] as String?;
      final slotId = (payload['slot_id'] as num?)?.toInt();
      final subjectId = (payload['subject_id'] as num?)?.toInt();
      if (date != null && slotId != null && subjectId != null) {
        if (response.actionId == actionBunk) {
          await database.setAttendanceStatus(
            date: date,
            slotId: slotId,
            subjectId: subjectId,
            status: AttendanceStatus.bunked,
            isAutoMarked: false,
          );
        } else if (response.actionId == actionCancelled) {
          await database.setAttendanceStatus(
            date: date,
            slotId: slotId,
            subjectId: subjectId,
            status: AttendanceStatus.cancelled,
            isAutoMarked: false,
          );
        }
      }
      await WidgetSyncService(db: database).syncWidgetFromDatabase();
    } else if (type == 'task' && response.actionId == actionTaskDone) {
      final taskId = (payload['task_id'] as num?)?.toInt();
      if (taskId != null) {
        await database.markTaskCompleted(taskId, completed: true);
        await WidgetSyncService(db: database).syncWidgetFromDatabase();
      }
    }
  }

  /// Schedules exact alarms for the next 7 days of class & free sessions
  /// (staying well beneath OEM AlarmManager limits) plus all upcoming
  /// 48h / 24h / 2h task deadline alerts using batched IPC calls.
  Future<void> rescheduleAllAlarms({
    DateTime? now,
    OverallAttendanceStats? precomputedStats,
    List<TimetableSlot>? precomputedSlots,
    List<Holiday>? precomputedHolidays,
    List<AcademicTask>? precomputedTasks,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return;
    await initialize();

    final db = DatabaseHelper.instance;
    final OverallAttendanceStats? stats;
    final List<TimetableSlot> slots;
    final List<Holiday> holidayList;
    final List<AcademicTask> tasks;

    if (precomputedStats != null &&
        precomputedSlots != null &&
        precomputedHolidays != null &&
        precomputedTasks != null) {
      stats = precomputedStats;
      slots = precomputedSlots;
      holidayList = precomputedHolidays;
      tasks = precomputedTasks;
    } else {
      final cfg = await db.getSemesterConfig();
      final current = now ?? AppDateUtils.nowInTimezone(cfg?.timezoneId);
      final snapshot = await AutoAttendanceEngine(db: db)
          .computeDashboardSnapshot(now: current);
      if (snapshot == null) return;
      stats = snapshot.stats;
      slots = snapshot.slots;
      holidayList = snapshot.holidays;
      tasks = snapshot.tasks;
    }

    await _plugin.cancelAllPendingNotifications();

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final canExact =
        await androidPlugin?.canScheduleExactNotifications() ?? false;
    final scheduleMode = canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    final config = stats.config;
    final location = _resolveLocation(config.timezoneId);
    final zonedNow = now ?? AppDateUtils.nowInTimezone(config.timezoneId);
    final tzNow = toTargetTzWallClock(zonedNow, location);
    final holidays = holidayList.map((h) => h.date).toSet();

    final subjectStatsById = <int, SubjectAttendanceStats>{
      for (final s in stats.subjects)
        if (s.subject.id != null) s.subject.id!: s,
    };

    final startDate = AppDateUtils.parseYmd(config.startDate);
    final endDate = AppDateUtils.parseYmd(config.endDate);
    final today = AppDateUtils.dateOnly(zonedNow);

    final horizonEnd = today.add(const Duration(days: 7));
    final effectiveEnd = horizonEnd.isBefore(endDate) ? horizonEnd : endDate;
    final effectiveStart = today.isAfter(startDate) ? today : startDate;

    var notificationId = 1000;
    final tasksToSchedule = <Future<void> Function()>[];

    if (!effectiveEnd.isBefore(effectiveStart)) {
      var cursor = effectiveStart;
      while (!cursor.isAfter(effectiveEnd)) {
        final ymd = AppDateUtils.formatYmd(cursor);
        if (AppDateUtils.isWorkingWeekday(
              cursor.weekday,
              config.includeSaturdays,
            ) &&
            !holidays.contains(ymd)) {
          final daySlots =
              slots.where((s) => s.dayOfWeek == cursor.weekday).toList();
          for (final slot in daySlots) {
            final startMin = AppDateUtils.parseHmMinutes(slot.startTime);
            final endMin = AppDateUtils.parseHmMinutes(slot.endTime);
            final slotStartDt = tz.TZDateTime(
              location,
              cursor.year,
              cursor.month,
              cursor.day,
              startMin ~/ 60,
              startMin % 60,
            );

            if (slot.isClass && slot.subjectId != null && slot.id != null) {
              final alertDt = slotStartDt.subtract(const Duration(minutes: 5));
              if (alertDt.isAfter(tzNow)) {
                final subStat = subjectStatsById[slot.subjectId!];
                if (subStat != null) {
                  final id = notificationId++;
                  tasksToSchedule.add(
                    () => _scheduleClassAlert(
                      id: id,
                      scheduledAt: alertDt,
                      classStartAt: slotStartDt,
                      dateYmd: ymd,
                      slot: slot,
                      stats: subStat,
                      scheduleMode: scheduleMode,
                    ),
                  );
                }
              }
            } else if (slot.isFree) {
              if (slotStartDt.isAfter(tzNow)) {
                final durationMin = (endMin - startMin).clamp(10, 300);
                final slotStartWall = DateTime(
                  cursor.year,
                  cursor.month,
                  cursor.day,
                  startMin ~/ 60,
                  startMin % 60,
                );
                final urgentTask = _findTaskWithin48h(tasks, slotStartWall);
                final id = notificationId++;
                tasksToSchedule.add(
                  () => _scheduleFreeSessionNudge(
                    id: id,
                    scheduledAt: slotStartDt,
                    slotStartWall: slotStartWall,
                    durationMin: durationMin,
                    urgentTask: urgentTask,
                    scheduleMode: scheduleMode,
                  ),
                );
              }
            }
          }
        }
        cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
      }
    }

    // Schedule task deadline alerts (48h, 24h, 2h).
    for (final task in tasks) {
      if (task.isCompleted || task.id == null) continue;
      final dlLocal = task.deadline;
      final dl = tz.TZDateTime(
        location,
        dlLocal.year,
        dlLocal.month,
        dlLocal.day,
        dlLocal.hour,
        dlLocal.minute,
      );
      final offsets = <(bool enabled, Duration offset, String label)>[
        (task.remind48h, const Duration(hours: 48), '48 hours'),
        (task.remind24h, const Duration(hours: 24), '24 hours'),
        (task.remind2h, const Duration(hours: 2), '2 hours'),
      ];
      for (final (enabled, offset, label) in offsets) {
        if (!enabled) continue;
        final fireAt = dl.subtract(offset);
        if (fireAt.isAfter(tzNow)) {
          final id = notificationId++;
          tasksToSchedule.add(
            () => _scheduleTaskReminder(
              id: id,
              scheduledAt: fireAt,
              task: task,
              timeRemainingLabel: label,
              scheduleMode: scheduleMode,
            ),
          );
        }
      }
    }

    // Dispatch in bounded parallel chunks of 8 to keep binder pressure low.
    for (var i = 0; i < tasksToSchedule.length; i += 8) {
      final end = (i + 8) < tasksToSchedule.length ? i + 8 : tasksToSchedule.length;
      await Future.wait(tasksToSchedule.sublist(i, end).map((fn) => fn()));
    }
  }

  static AcademicTask? _findTaskWithin48h(
    List<AcademicTask> tasks,
    DateTime reference,
  ) {
    final horizon = reference.add(const Duration(hours: 48));
    AcademicTask? best;
    for (final task in tasks) {
      if (task.isCompleted) continue;
      final dl = task.deadline;
      if (dl.isAfter(reference) && !dl.isAfter(horizon)) {
        if (best == null || dl.isBefore(best.deadline)) {
          best = task;
        }
      }
    }
    return best;
  }

  /// Constructs a [tz.TZDateTime] using [wallClock]'s calendar/time fields
  /// verbatim inside [location] without re-shifting from device local time.
  @visibleForTesting
  static tz.TZDateTime toTargetTzWallClock(
    DateTime wallClock,
    tz.Location location,
  ) {
    return tz.TZDateTime(
      location,
      wallClock.year,
      wallClock.month,
      wallClock.day,
      wallClock.hour,
      wallClock.minute,
      wallClock.second,
    );
  }

  tz.Location _resolveLocation(String timezoneId) {
    try {
      return tz.getLocation(timezoneId);
    } catch (_) {
      return tz.local;
    }
  }

  Future<void> _scheduleClassAlert({
    required int id,
    required tz.TZDateTime scheduledAt,
    required tz.TZDateTime classStartAt,
    required String dateYmd,
    required TimetableSlot slot,
    required SubjectAttendanceStats stats,
    required AndroidScheduleMode scheduleMode,
  }) async {
    final safeLeft =
        stats.remainingSafeBunks >= 0 ? stats.remainingSafeBunks : 0;
    final pct = stats.currentPercentage.toStringAsFixed(1);
    final body = stats.isBelowTarget
        ? 'Current: $pct% • Need ${stats.recoveryClassesNeeded} classes to hit ${stats.targetPercentage.toStringAsFixed(0)}%'
        : 'Current: $pct% • Safe Bunks Left: $safeLeft';

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _classChannelId,
        'Class Start Alerts',
        channelDescription:
            '5-minute pre-class haptic alerts with Bunk/Cancel actions',
        importance: Importance.high,
        priority: Priority.high,
        enableVibration: true,
        vibrationPattern: _classVibrationPattern,
        visibility: NotificationVisibility.public,
        usesChronometer: true,
        chronometerCountDown: true,
        when: classStartAt.millisecondsSinceEpoch,
        actions: const [
          AndroidNotificationAction(
            actionBunk,
            'Bunk Class',
            showsUserInterface: false,
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            actionCancelled,
            'Class Cancelled',
            showsUserInterface: false,
            cancelNotification: true,
          ),
        ],
      ),
    );

    await _zonedScheduleSafe(
      id: id,
      title:
          'Upcoming: ${stats.subject.shortCode} (${slot.startTime} - ${slot.endTime})',
      body: body,
      scheduledDate: scheduledAt,
      notificationDetails: details,
      scheduleMode: scheduleMode,
      payload: jsonEncode({
        'type': 'slot',
        'date': dateYmd,
        'slot_id': slot.id,
        'subject_id': slot.subjectId,
      }),
    );
  }

  Future<void> _scheduleFreeSessionNudge({
    required int id,
    required tz.TZDateTime scheduledAt,
    required DateTime slotStartWall,
    required int durationMin,
    required AcademicTask? urgentTask,
    required AndroidScheduleMode scheduleMode,
  }) async {
    final String title;
    final String body;
    if (urgentTask != null) {
      final hours = urgentTask.deadline
          .difference(slotStartWall)
          .inHours
          .clamp(1, 48);
      title = 'Free Session Active (${durationMin}m)';
      body =
          "Great time to finish '${urgentTask.title}' due in ${hours}h.";
    } else {
      title = 'Free Session Active (${durationMin}m)';
      body = 'No urgent deadlines in the next 48h. Recharge or review.';
    }

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _freeChannelId,
        'Free Session Nudges',
        channelDescription: 'Subtle haptic indicator when a free period starts',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        enableVibration: true,
        vibrationPattern: _freeVibrationPattern,
      ),
    );

    await _zonedScheduleSafe(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledAt,
      notificationDetails: details,
      scheduleMode: scheduleMode,
      payload: jsonEncode({'type': 'free'}),
    );
  }

  Future<void> _scheduleTaskReminder({
    required int id,
    required tz.TZDateTime scheduledAt,
    required AcademicTask task,
    required String timeRemainingLabel,
    required AndroidScheduleMode scheduleMode,
  }) async {
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _taskChannelId,
        'Academic Task Deadlines',
        channelDescription: '48h, 24h, and 2h reminders for assignments & exams',
        importance: Importance.high,
        priority: Priority.high,
        enableVibration: true,
        vibrationPattern: _taskVibrationPattern,
        visibility: NotificationVisibility.public,
        actions: const [
          AndroidNotificationAction(
            actionTaskDone,
            'Mark Done',
            showsUserInterface: false,
            cancelNotification: true,
          ),
        ],
      ),
    );

    await _zonedScheduleSafe(
      id: id,
      title: 'Deadline in $timeRemainingLabel: ${task.title}',
      body: task.description?.isNotEmpty == true
          ? task.description!
          : 'Due ${AppDateUtils.formatDisplayDate(task.deadline)} at ${AppDateUtils.formatHm(task.deadline)}',
      scheduledDate: scheduledAt,
      notificationDetails: details,
      scheduleMode: scheduleMode,
      payload: jsonEncode({
        'type': 'task',
        'task_id': task.id,
      }),
    );
  }

  Future<void> _zonedScheduleSafe({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode scheduleMode,
    required String payload,
  }) async {
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: notificationDetails,
        androidScheduleMode: scheduleMode,
        payload: payload,
      );
    } catch (_) {
      if (scheduleMode != AndroidScheduleMode.inexactAllowWhileIdle) {
        try {
          await _plugin.zonedSchedule(
            id: id,
            title: title,
            body: body,
            scheduledDate: scheduledDate,
            notificationDetails: notificationDetails,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            payload: payload,
          );
        } catch (_) {}
      }
    }
  }
}

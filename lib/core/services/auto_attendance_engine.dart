import 'dart:math' as math;

import '../database/db_helper.dart';
import '../models/academic_task.dart';
import '../models/attendance_log.dart';
import '../models/attendance_stats.dart';
import '../models/holiday.dart';
import '../models/semester_config.dart';
import '../models/subject.dart';
import '../models/timetable_slot.dart';
import '../utils/date_utils.dart';

class DashboardSnapshot {
  const DashboardSnapshot({
    required this.stats,
    required this.subjects,
    required this.slots,
    required this.holidays,
    required this.logs,
    required this.tasks,
  });

  final OverallAttendanceStats stats;
  final List<Subject> subjects;
  final List<TimetableSlot> slots;
  final List<Holiday> holidays;
  final List<AttendanceLog> logs;
  final List<AcademicTask> tasks;
}

class AutoAttendanceEngine {
  AutoAttendanceEngine({DatabaseHelper? db})
      : _db = db ?? DatabaseHelper.instance;

  final DatabaseHelper _db;

  /// Reconciles attendance from `semester_config.start_date` up to
  /// `min(today, semester_config.end_date)`.
  ///
  /// Inserts `'PRESENT'` with `is_auto_marked = 1` using `INSERT OR IGNORE`
  /// for every completed working slot not on a Sunday, excluded Saturday, or
  /// recorded holiday. Returns the number of candidate slots processed.
  Future<int> reconcileAttendance({DateTime? now}) async {
    final config = await _db.getSemesterConfig();
    if (config == null) return 0;
    final current = now ?? AppDateUtils.nowInTimezone(config.timezoneId);

    final startDate = AppDateUtils.parseYmd(config.startDate);
    final endDate = AppDateUtils.parseYmd(config.endDate);
    final today = AppDateUtils.dateOnly(current);
    final effectiveEnd = today.isBefore(endDate) ? today : endDate;

    final results = await Future.wait<dynamic>([
      _db.getAllHolidays(),
      _db.getAllSlots(),
    ]);
    final holidays = results[0] as List<Holiday>;
    final allSlots = results[1] as List<TimetableSlot>;
    final holidayDates = holidays.map((h) => h.date).toSet();

    await _db.pruneAutoMarkedLogsOutsideConfig(
      startDate: config.startDate,
      endDate: config.endDate,
      includeSaturdays: config.includeSaturdays,
      holidayDates: holidayDates,
    );

    if (effectiveEnd.isBefore(startDate)) return 0;

    final classSlotsByWeekday = <int, List<TimetableSlot>>{};
    for (final slot in allSlots) {
      if (slot.isClass && slot.id != null && slot.subjectId != null) {
        classSlotsByWeekday.putIfAbsent(slot.dayOfWeek, () => []).add(slot);
      }
    }
    if (classSlotsByWeekday.isEmpty) return 0;

    final currentHm = AppDateUtils.formatHm(current);
    final toInsert = <({String date, int slotId, int subjectId})>[];

    var cursor = startDate;
    while (!cursor.isAfter(effectiveEnd)) {
      final ymd = AppDateUtils.formatYmd(cursor);
      final isWorkingDay = AppDateUtils.isWorkingWeekday(
        cursor.weekday,
        config.includeSaturdays,
      );
      if (isWorkingDay && !holidayDates.contains(ymd)) {
        final daySlots = classSlotsByWeekday[cursor.weekday];
        if (daySlots != null) {
          final isToday = cursor.year == today.year &&
              cursor.month == today.month &&
              cursor.day == today.day;
          for (final slot in daySlots) {
            if (isToday && slot.endTime.compareTo(currentHm) > 0) {
              continue;
            }
            toInsert.add((
              date: ymd,
              slotId: slot.id!,
              subjectId: slot.subjectId!,
            ));
          }
        }
      }
      cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
    }

    await _db.insertAutoPresentLogs(toInsert);
    return toInsert.length;
  }

  /// Computes overall statistics alongside the underlying DB entities in a
  /// single parallel query pass to eliminate startup double-scans.
  Future<DashboardSnapshot?> computeDashboardSnapshot({DateTime? now}) async {
    final config = await _db.getSemesterConfig();
    if (config == null) return null;
    final current = now ?? AppDateUtils.nowInTimezone(config.timezoneId);

    final results = await Future.wait<dynamic>([
      _db.getAllSubjects(),
      _db.getAllSlots(),
      _db.getAllHolidays(),
      _db.getAllAttendanceLogs(),
      _db.getAllTasks(),
    ]);
    final subjects = results[0] as List<Subject>;
    final slots = results[1] as List<TimetableSlot>;
    final holidays = results[2] as List<Holiday>;
    final logs = results[3] as List<AttendanceLog>;
    final tasks = results[4] as List<AcademicTask>;

    final stats = computeStatsFromRecords(
      config: config,
      subjects: subjects,
      slots: slots,
      holidays: holidays,
      logs: logs,
      tasks: tasks,
      now: current,
    );

    return DashboardSnapshot(
      stats: stats,
      subjects: subjects,
      slots: slots,
      holidays: holidays,
      logs: logs,
      tasks: tasks,
    );
  }

  /// Computes live attendance metrics, whole-semester safe bunk projections,
  /// recovery counts, daily calendar summaries, weekly trends, active slot,
  /// and next academic task deadline.
  Future<OverallAttendanceStats?> computeOverallStats({DateTime? now}) async {
    final snapshot = await computeDashboardSnapshot(now: now);
    return snapshot?.stats;
  }

  OverallAttendanceStats computeStatsFromRecords({
    required SemesterConfig config,
    required List<Subject> subjects,
    required List<TimetableSlot> slots,
    required List<Holiday> holidays,
    required List<AttendanceLog> logs,
    required List<AcademicTask> tasks,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();

    final startDate = AppDateUtils.parseYmd(config.startDate);
    final endDate = AppDateUtils.parseYmd(config.endDate);
    final today = AppDateUtils.dateOnly(current);
    final todayYmd = AppDateUtils.formatYmd(today);
    final currentHm = AppDateUtils.formatHm(current);

    final subjectsById = <int, Subject>{
      for (final s in subjects)
        if (s.id != null) s.id!: s,
    };
    final slotsById = <int, TimetableSlot>{
      for (final slot in slots)
        if (slot.id != null) slot.id!: slot,
    };
    final holidayByDate = <String, Holiday>{
      for (final h in holidays) h.date: h,
    };
    final holidayDates = holidayByDate.keys.toSet();

    final classSlotsByWeekday = <int, List<TimetableSlot>>{};
    var totalWeeklyClassWeight = 0;
    final weekdaysWithClasses = <int>{};
    for (final slot in slots) {
      if (slot.isClass && slot.subjectId != null) {
        if (!AppDateUtils.isWorkingWeekday(
          slot.dayOfWeek,
          config.includeSaturdays,
        )) {
          continue;
        }
        classSlotsByWeekday.putIfAbsent(slot.dayOfWeek, () => []).add(slot);
        totalWeeklyClassWeight += slot.periodWeight;
        weekdaysWithClasses.add(slot.dayOfWeek);
      }
    }

    final avgWeightPerDay = weekdaysWithClasses.isEmpty
        ? 1.0
        : totalWeeklyClassWeight / weekdaysWithClasses.length;

    // Group logs by subject and by date.
    final logsByDate = <String, List<AttendanceLog>>{};
    final loggedSlotKeysToday = <int>{};
    final attendedBySub = <int, int>{};
    final conductedBySub = <int, int>{};
    final bunkedBySub = <int, int>{};
    final cancelledBySub = <int, int>{};
    final onDutyBySub = <int, int>{};

    for (final log in logs) {
      logsByDate.putIfAbsent(log.date, () => []).add(log);
      if (log.date == todayYmd) {
        loggedSlotKeysToday.add(log.slotId);
      }

      final weight = slotsById[log.slotId]?.periodWeight ?? 1;
      switch (log.status) {
        case AttendanceStatus.present:
          attendedBySub[log.subjectId] =
              (attendedBySub[log.subjectId] ?? 0) + weight;
          conductedBySub[log.subjectId] =
              (conductedBySub[log.subjectId] ?? 0) + weight;
        case AttendanceStatus.onDuty:
          attendedBySub[log.subjectId] =
              (attendedBySub[log.subjectId] ?? 0) + weight;
          conductedBySub[log.subjectId] =
              (conductedBySub[log.subjectId] ?? 0) + weight;
          onDutyBySub[log.subjectId] =
              (onDutyBySub[log.subjectId] ?? 0) + weight;
        case AttendanceStatus.bunked:
          conductedBySub[log.subjectId] =
              (conductedBySub[log.subjectId] ?? 0) + weight;
          bunkedBySub[log.subjectId] =
              (bunkedBySub[log.subjectId] ?? 0) + weight;
        case AttendanceStatus.cancelled:
          cancelledBySub[log.subjectId] =
              (cancelledBySub[log.subjectId] ?? 0) + weight;
      }
    }

    // Count future working slots per subject from today (unlogged slots) to endDate.
    final futureWeightBySub = <int, int>{};
    final subjectWeeklyWeight = <int, int>{};
    for (final entry in classSlotsByWeekday.entries) {
      for (final slot in entry.value) {
        final sid = slot.subjectId!;
        subjectWeeklyWeight[sid] =
            (subjectWeeklyWeight[sid] ?? 0) + slot.periodWeight;
      }
    }

    final futureStart = today.isBefore(startDate) ? startDate : today;
    var workingDaysElapsed = 0;
    var workingDaysRemaining = 0;

    // Count elapsed working days from startDate..min(today, endDate)
    final elapsedCap = today.isBefore(endDate) ? today : endDate;
    if (!elapsedCap.isBefore(startDate)) {
      var d = startDate;
      while (!d.isAfter(elapsedCap)) {
        final ymd = AppDateUtils.formatYmd(d);
        if (AppDateUtils.isWorkingWeekday(d.weekday, config.includeSaturdays) &&
            !holidayDates.contains(ymd)) {
          workingDaysElapsed++;
        }
        d = DateTime(d.year, d.month, d.day + 1);
      }
    }

    if (!endDate.isBefore(futureStart)) {
      var d = futureStart;
      while (!d.isAfter(endDate)) {
        final ymd = AppDateUtils.formatYmd(d);
        final isWorking = AppDateUtils.isWorkingWeekday(
          d.weekday,
          config.includeSaturdays,
        );
        if (isWorking && !holidayDates.contains(ymd)) {
          final isToday = ymd == todayYmd;
          if (!isToday) workingDaysRemaining++;
          final daySlots = classSlotsByWeekday[d.weekday] ?? const [];
          for (final slot in daySlots) {
            final sid = slot.subjectId!;
            if (isToday) {
              // Include today's remaining/unlogged slots only if not yet logged.
              if (slot.id != null &&
                  !loggedSlotKeysToday.contains(slot.id) &&
                  slot.endTime.compareTo(currentHm) > 0) {
                futureWeightBySub[sid] =
                    (futureWeightBySub[sid] ?? 0) + slot.periodWeight;
              }
            } else {
              futureWeightBySub[sid] =
                  (futureWeightBySub[sid] ?? 0) + slot.periodWeight;
            }
          }
        }
        d = DateTime(d.year, d.month, d.day + 1);
      }
    }

    // Upcoming tasks within 72h for Bunk Guard badge on subject cards.
    final taskSoonHorizon = current.add(const Duration(hours: 72));
    final tasksByDateCount = <String, int>{};
    final subjectHasTaskSoon = <int, bool>{};
    AcademicTask? nextDeadline;

    for (final task in tasks) {
      tasksByDateCount[task.deadlineDateYmd] =
          (tasksByDateCount[task.deadlineDateYmd] ?? 0) + (task.isCompleted ? 0 : 1);
      if (!task.isCompleted) {
        final dl = task.deadline;
        if (dl.isAfter(current) && !dl.isAfter(taskSoonHorizon)) {
          if (task.subjectId != null) {
            subjectHasTaskSoon[task.subjectId!] = true;
          }
        }
        if (!dl.isBefore(current.subtract(const Duration(minutes: 1)))) {
          if (nextDeadline == null || dl.isBefore(nextDeadline.deadline)) {
            nextDeadline = task;
          }
        }
      }
    }

    final target = config.targetPercentage;
    final subjectStatsList = <SubjectAttendanceStats>[];

    var totalAttended = 0;
    var totalConducted = 0;
    var totalBunked = 0;
    var totalFuture = 0;

    for (final subject in subjects) {
      final sid = subject.id;
      if (sid == null) continue;
      final attended = attendedBySub[sid] ?? 0;
      final conducted = conductedBySub[sid] ?? 0;
      final bunked = bunkedBySub[sid] ?? 0;
      final cancelled = cancelledBySub[sid] ?? 0;
      final onDuty = onDutyBySub[sid] ?? 0;
      final future = futureWeightBySub[sid] ?? 0;
      final tSem = conducted + future;

      totalAttended += attended;
      totalConducted += conducted;
      totalBunked += bunked;
      totalFuture += future;

      final currentPct = conducted == 0 ? 100.0 : (attended / conducted) * 100.0;
      final maxAllowed =
          ((tSem * (100.0 - target) / 100.0) + 1e-9).floor();
      final remainingSafe = maxAllowed - bunked;

      final subAvgPerDay = subjectWeeklyWeight[sid] != null &&
              weekdaysWithClasses.isNotEmpty
          ? subjectWeeklyWeight[sid]! / weekdaysWithClasses.length
          : 1.0;
      final estSafeDays = remainingSafe > 0 && subAvgPerDay > 0
          ? remainingSafe / subAvgPerDay
          : 0.0;

      final recoveryNeeded = computeRecoveryClasses(
        attended: attended,
        conducted: conducted,
        targetPercentage: target,
      );

      subjectStatsList.add(
        SubjectAttendanceStats(
          subject: subject,
          attendedWeight: attended,
          conductedWeight: conducted,
          bunkedWeight: bunked,
          cancelledWeight: cancelled,
          onDutyWeight: onDuty,
          futureScheduledWeight: future,
          totalSemesterWeight: tSem,
          currentPercentage: currentPct,
          maxAllowedAbsences: maxAllowed,
          remainingSafeBunks: remainingSafe,
          estimatedSafeDays: estSafeDays,
          recoveryClassesNeeded: recoveryNeeded,
          targetPercentage: target,
          hasUpcomingTaskSoon: subjectHasTaskSoon[sid] ?? false,
        ),
      );
    }

    final overallPct =
        totalConducted == 0 ? 100.0 : (totalAttended / totalConducted) * 100.0;
    final totalSemesterWeight = totalConducted + totalFuture;
    final overallMaxAllowed =
        ((totalSemesterWeight * (100.0 - target) / 100.0) + 1e-9).floor();
    final overallRemainingSafe = overallMaxAllowed - totalBunked;
    final overallEstDays = overallRemainingSafe > 0 && avgWeightPerDay > 0
        ? overallRemainingSafe / avgWeightPerDay
        : 0.0;
    final overallRecovery = computeRecoveryClasses(
      attended: totalAttended,
      conducted: totalConducted,
      targetPercentage: target,
    );

    // Build daily summaries across semester bounds + any task/holiday dates.
    final dailySummaries = <String, DayAttendanceSummary>{};
    final allRelevantDates = <String>{
      ...holidayByDate.keys,
      ...logsByDate.keys,
      ...tasksByDateCount.keys,
    };

    var dayCursor = startDate;
    while (!dayCursor.isAfter(endDate)) {
      allRelevantDates.add(AppDateUtils.formatYmd(dayCursor));
      dayCursor = DateTime(dayCursor.year, dayCursor.month, dayCursor.day + 1);
    }

    for (final ymd in allRelevantDates) {
      final dt = AppDateUtils.parseYmd(ymd);
      final holiday = holidayByDate[ymd];
      final taskCount = tasksByDateCount[ymd] ?? 0;

      if (holiday != null) {
        dailySummaries[ymd] = DayAttendanceSummary(
          dateYmd: ymd,
          state: DayAttendanceState.holiday,
          holiday: holiday,
          taskCount: taskCount,
        );
        continue;
      }

      if (!AppDateUtils.isWorkingWeekday(dt.weekday, config.includeSaturdays)) {
        dailySummaries[ymd] = DayAttendanceSummary(
          dateYmd: ymd,
          state: DayAttendanceState.noClasses,
          taskCount: taskCount,
        );
        continue;
      }

      final dayLogs = logsByDate[ymd] ?? const [];
      if (dayLogs.isNotEmpty) {
        var present = 0;
        var bunked = 0;
        var cancelled = 0;
        var onDuty = 0;
        for (final log in dayLogs) {
          switch (log.status) {
            case AttendanceStatus.present:
              present++;
            case AttendanceStatus.onDuty:
              onDuty++;
            case AttendanceStatus.bunked:
              bunked++;
            case AttendanceStatus.cancelled:
              cancelled++;
          }
        }
        final activeLogs = present + onDuty + bunked;
        final DayAttendanceState state;
        if (activeLogs == 0) {
          state = DayAttendanceState.noClasses;
        } else if (bunked == activeLogs) {
          state = DayAttendanceState.fullBunk;
        } else if (bunked > 0) {
          state = DayAttendanceState.partialBunk;
        } else {
          state = DayAttendanceState.allPresent;
        }
        dailySummaries[ymd] = DayAttendanceSummary(
          dateYmd: ymd,
          state: state,
          presentCount: present,
          bunkedCount: bunked,
          cancelledCount: cancelled,
          onDutyCount: onDuty,
          taskCount: taskCount,
        );
      } else {
        final hasClasses = (classSlotsByWeekday[dt.weekday] ?? const []).isNotEmpty;
        final isTodayOrFuture = !dt.isBefore(today);
        dailySummaries[ymd] = DayAttendanceSummary(
          dateYmd: ymd,
          state: (isTodayOrFuture && hasClasses)
              ? DayAttendanceState.futureScheduled
              : DayAttendanceState.noClasses,
          taskCount: taskCount,
        );
      }
    }

    // Build weekly bunk trends across elapsed semester weeks.
    final weeklyTrends = _computeWeeklyTrends(
      startDate: startDate,
      endDate: elapsedCap,
      logsByDate: logsByDate,
      slotsById: slotsById,
    );

    final activeOrNext = findActiveOrNextSlot(
      config: config,
      slots: slots,
      subjectsById: subjectsById,
      holidayDates: holidayDates,
      todayLogs: logsByDate[todayYmd] ?? const [],
      now: current,
    );

    return OverallAttendanceStats(
      config: config,
      subjects: subjectStatsList,
      attendedWeight: totalAttended,
      conductedWeight: totalConducted,
      bunkedWeight: totalBunked,
      futureScheduledWeight: totalFuture,
      totalSemesterWeight: totalSemesterWeight,
      overallPercentage: overallPct,
      maxAllowedAbsences: overallMaxAllowed,
      remainingSafeBunks: overallRemainingSafe,
      estimatedSafeDays: overallEstDays,
      recoveryClassesNeeded: overallRecovery,
      dailySummaries: dailySummaries,
      weeklyTrends: weeklyTrends,
      activeOrNextSlot: activeOrNext,
      nextDeadline: nextDeadline,
      totalScheduledDaysElapsed: workingDaysElapsed,
      totalScheduledDaysRemaining: workingDaysRemaining,
    );
  }

  static int computeRecoveryClasses({
    required int attended,
    required int conducted,
    required double targetPercentage,
  }) {
    if (conducted == 0) return 0;
    final currentPct = (attended / conducted) * 100.0;
    if (currentPct + 1e-9 >= targetPercentage) return 0;
    if (targetPercentage >= 100.0) return conducted - attended;

    final raw = ((targetPercentage * conducted) - (100.0 * attended)) /
        (100.0 - targetPercentage);
    return math.max(0, (raw - 1e-9).ceil());
  }

  List<WeeklyTrendPoint> _computeWeeklyTrends({
    required DateTime startDate,
    required DateTime endDate,
    required Map<String, List<AttendanceLog>> logsByDate,
    required Map<int, TimetableSlot> slotsById,
  }) {
    if (endDate.isBefore(startDate)) return const [];
    final points = <WeeklyTrendPoint>[];
    var weekIndex = 1;
    var cursor = startDate;
    while (!cursor.isAfter(endDate)) {
      final weekEndCandidate =
          DateTime(cursor.year, cursor.month, cursor.day + 6);
      final weekEnd =
          weekEndCandidate.isAfter(endDate) ? endDate : weekEndCandidate;
      var bunked = 0;
      var attended = 0;
      var conducted = 0;
      var d = cursor;
      while (!d.isAfter(weekEnd)) {
        final ymd = AppDateUtils.formatYmd(d);
        for (final log in logsByDate[ymd] ?? const <AttendanceLog>[]) {
          final w = slotsById[log.slotId]?.periodWeight ?? 1;
          if (log.status == AttendanceStatus.bunked) {
            bunked += w;
            conducted += w;
          } else if (log.status.countsAsAttended) {
            attended += w;
            conducted += w;
          }
        }
        d = DateTime(d.year, d.month, d.day + 1);
      }
      final pct = conducted == 0 ? 100.0 : (attended / conducted) * 100.0;
      points.add(
        WeeklyTrendPoint(
          weekIndex: weekIndex,
          label: 'W$weekIndex',
          bunkedWeight: bunked,
          conductedWeight: conducted,
          attendancePercentage: pct,
        ),
      );
      weekIndex++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day + 7);
    }
    return points;
  }

  ActiveSlotInfo? findActiveOrNextSlot({
    required SemesterConfig config,
    required List<TimetableSlot> slots,
    required Map<int, Subject> subjectsById,
    required Set<String> holidayDates,
    required List<AttendanceLog> todayLogs,
    required DateTime now,
  }) {
    final today = AppDateUtils.dateOnly(now);
    final startDate = AppDateUtils.parseYmd(config.startDate);
    final endDate = AppDateUtils.parseYmd(config.endDate);
    if (today.isBefore(startDate) || today.isAfter(endDate)) return null;

    final todayYmd = AppDateUtils.formatYmd(today);
    if (holidayDates.contains(todayYmd)) return null;
    if (!AppDateUtils.isWorkingWeekday(now.weekday, config.includeSaturdays)) {
      return null;
    }

    final todaySlots = slots
        .where((s) => s.dayOfWeek == now.weekday)
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    if (todaySlots.isEmpty) return null;

    final logBySlotId = <int, AttendanceStatus>{
      for (final l in todayLogs) l.slotId: l.status,
    };

    final nowMinutes = now.hour * 60 + now.minute;
    for (final slot in todaySlots) {
      final startMin = AppDateUtils.parseHmMinutes(slot.startTime);
      final endMin = AppDateUtils.parseHmMinutes(slot.endTime);
      if (nowMinutes >= startMin && nowMinutes < endMin) {
        final endDt = DateTime(
          now.year,
          now.month,
          now.day,
          endMin ~/ 60,
          endMin % 60,
        );
        return ActiveSlotInfo(
          slot: slot,
          dateYmd: todayYmd,
          isCurrentlyActive: true,
          remainingDuration: endDt.difference(now),
          subject: slot.subjectId != null ? subjectsById[slot.subjectId!] : null,
          logStatus: slot.id != null ? logBySlotId[slot.id!] : null,
        );
      }
    }

    for (final slot in todaySlots) {
      final startMin = AppDateUtils.parseHmMinutes(slot.startTime);
      if (startMin > nowMinutes) {
        final startDt = DateTime(
          now.year,
          now.month,
          now.day,
          startMin ~/ 60,
          startMin % 60,
        );
        return ActiveSlotInfo(
          slot: slot,
          dateYmd: todayYmd,
          isCurrentlyActive: false,
          remainingDuration: startDt.difference(now),
          subject: slot.subjectId != null ? subjectsById[slot.subjectId!] : null,
          logStatus: slot.id != null ? logBySlotId[slot.id!] : null,
        );
      }
    }
    return null;
  }

  /// Returns uncompleted academic tasks due on [dateYmd], prioritizing tasks
  /// linked to [subjectId] for Smart Bunk Guard warnings.
  Future<List<AcademicTask>> getBunkGuardBlockingTasks({
    required String dateYmd,
    int? subjectId,
  }) async {
    final tasks = await _db.getTasksForDate(dateYmd);
    final pending = tasks.where((t) => !t.isCompleted).toList();
    pending.sort((a, b) {
      final aMatches = subjectId != null && a.subjectId == subjectId ? 0 : 1;
      final bMatches = subjectId != null && b.subjectId == subjectId ? 0 : 1;
      if (aMatches != bMatches) return aMatches.compareTo(bMatches);
      return a.deadlineDatetime.compareTo(b.deadlineDatetime);
    });
    return pending;
  }
}

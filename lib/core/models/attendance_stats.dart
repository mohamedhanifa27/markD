import 'academic_task.dart';
import 'attendance_log.dart';
import 'holiday.dart';
import 'semester_config.dart';
import 'subject.dart';
import 'timetable_slot.dart';

enum DayAttendanceState {
  holiday,
  allPresent,
  partialBunk,
  fullBunk,
  noClasses,
  futureScheduled,
}

class DayAttendanceSummary {
  const DayAttendanceSummary({
    required this.dateYmd,
    required this.state,
    this.holiday,
    this.presentCount = 0,
    this.bunkedCount = 0,
    this.cancelledCount = 0,
    this.onDutyCount = 0,
    this.taskCount = 0,
  });

  final String dateYmd;
  final DayAttendanceState state;
  final Holiday? holiday;
  final int presentCount;
  final int bunkedCount;
  final int cancelledCount;
  final int onDutyCount;
  final int taskCount;
}

class SubjectAttendanceStats {
  const SubjectAttendanceStats({
    required this.subject,
    required this.attendedWeight,
    required this.conductedWeight,
    required this.bunkedWeight,
    required this.cancelledWeight,
    required this.onDutyWeight,
    required this.futureScheduledWeight,
    required this.totalSemesterWeight,
    required this.currentPercentage,
    required this.maxAllowedAbsences,
    required this.remainingSafeBunks,
    required this.estimatedSafeDays,
    required this.recoveryClassesNeeded,
    required this.targetPercentage,
    required this.hasUpcomingTaskSoon,
  });

  final Subject subject;
  final int attendedWeight;
  final int conductedWeight;
  final int bunkedWeight;
  final int cancelledWeight;
  final int onDutyWeight;
  final int futureScheduledWeight;
  final int totalSemesterWeight;
  final double currentPercentage;
  final int maxAllowedAbsences;
  final int remainingSafeBunks;
  final double estimatedSafeDays;
  final int recoveryClassesNeeded;
  final double targetPercentage;
  final bool hasUpcomingTaskSoon;

  bool get isBelowTarget =>
      conductedWeight > 0 && currentPercentage + 1e-9 < targetPercentage;

  bool get isNearThreshold =>
      !isBelowTarget &&
      conductedWeight > 0 &&
      currentPercentage < targetPercentage + 5.0;
}

class ActiveSlotInfo {
  const ActiveSlotInfo({
    required this.slot,
    required this.dateYmd,
    required this.isCurrentlyActive,
    required this.remainingDuration,
    this.subject,
    this.logStatus,
  });

  final TimetableSlot slot;
  final String dateYmd;
  final bool isCurrentlyActive;
  final Duration remainingDuration;
  final Subject? subject;
  final AttendanceStatus? logStatus;
}

class WeeklyTrendPoint {
  const WeeklyTrendPoint({
    required this.weekIndex,
    required this.label,
    required this.bunkedWeight,
    required this.conductedWeight,
    required this.attendancePercentage,
  });

  final int weekIndex;
  final String label;
  final int bunkedWeight;
  final int conductedWeight;
  final double attendancePercentage;
}

class OverallAttendanceStats {
  const OverallAttendanceStats({
    required this.config,
    required this.subjects,
    required this.attendedWeight,
    required this.conductedWeight,
    required this.bunkedWeight,
    required this.futureScheduledWeight,
    required this.totalSemesterWeight,
    required this.overallPercentage,
    required this.maxAllowedAbsences,
    required this.remainingSafeBunks,
    required this.estimatedSafeDays,
    required this.recoveryClassesNeeded,
    required this.dailySummaries,
    required this.weeklyTrends,
    this.activeOrNextSlot,
    this.nextDeadline,
    this.totalScheduledDaysElapsed = 0,
    this.totalScheduledDaysRemaining = 0,
  });

  final SemesterConfig config;
  final List<SubjectAttendanceStats> subjects;
  final int attendedWeight;
  final int conductedWeight;
  final int bunkedWeight;
  final int futureScheduledWeight;
  final int totalSemesterWeight;
  final double overallPercentage;
  final int maxAllowedAbsences;
  final int remainingSafeBunks;
  final double estimatedSafeDays;
  final int recoveryClassesNeeded;
  final Map<String, DayAttendanceSummary> dailySummaries;
  final List<WeeklyTrendPoint> weeklyTrends;
  final ActiveSlotInfo? activeOrNextSlot;
  final AcademicTask? nextDeadline;
  final int totalScheduledDaysElapsed;
  final int totalScheduledDaysRemaining;

  bool get isBelowTarget =>
      conductedWeight > 0 &&
      overallPercentage + 1e-9 < config.targetPercentage;
}

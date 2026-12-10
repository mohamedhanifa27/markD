class SemesterConfig {
  const SemesterConfig({
    this.id = 1,
    required this.semesterName,
    required this.startDate,
    required this.endDate,
    this.targetPercentage = 75.0,
    this.stateRegion = 'TN-IN',
    this.timezoneId = 'Asia/Kolkata',
    this.includeSaturdays = false,
  });

  final int id;
  final String semesterName;
  final String startDate; // YYYY-MM-DD
  final String endDate; // YYYY-MM-DD
  final double targetPercentage;
  final String stateRegion;
  final String timezoneId;
  final bool includeSaturdays;

  factory SemesterConfig.fromMap(Map<String, Object?> map) {
    final rawTz = map['timezone_id'] as String?;
    return SemesterConfig(
      id: (map['id'] as int?) ?? 1,
      semesterName: map['semester_name'] as String,
      startDate: map['start_date'] as String,
      endDate: map['end_date'] as String,
      targetPercentage: (map['target_percentage'] as num).toDouble(),
      stateRegion: map['state_region'] as String,
      timezoneId: (rawTz != null && rawTz.isNotEmpty) ? rawTz : 'Asia/Kolkata',
      includeSaturdays: (map['include_saturdays'] as int? ?? 0) == 1,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': 1,
      'semester_name': semesterName,
      'start_date': startDate,
      'end_date': endDate,
      'target_percentage': targetPercentage,
      'state_region': stateRegion,
      'timezone_id': timezoneId,
      'include_saturdays': includeSaturdays ? 1 : 0,
    };
  }

  SemesterConfig copyWith({
    String? semesterName,
    String? startDate,
    String? endDate,
    double? targetPercentage,
    String? stateRegion,
    String? timezoneId,
    bool? includeSaturdays,
  }) {
    return SemesterConfig(
      id: id,
      semesterName: semesterName ?? this.semesterName,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      targetPercentage: targetPercentage ?? this.targetPercentage,
      stateRegion: stateRegion ?? this.stateRegion,
      timezoneId: timezoneId ?? this.timezoneId,
      includeSaturdays: includeSaturdays ?? this.includeSaturdays,
    );
  }
}

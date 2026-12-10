enum SlotType {
  classSession('CLASS'),
  freeSession('FREE');

  const SlotType(this.dbValue);
  final String dbValue;

  static SlotType fromDb(String value) {
    return value == 'FREE' ? SlotType.freeSession : SlotType.classSession;
  }
}

class TimetableSlot {
  const TimetableSlot({
    this.id,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    required this.slotType,
    this.subjectId,
    this.periodWeight = 1,
  });

  final int? id;
  final int dayOfWeek; // 1 = Mon ... 6 = Sat
  final String startTime; // HH:MM
  final String endTime; // HH:MM
  final SlotType slotType;
  final int? subjectId;
  final int periodWeight;

  bool get isFree => slotType == SlotType.freeSession;
  bool get isClass => slotType == SlotType.classSession;

  factory TimetableSlot.fromMap(Map<String, Object?> map) {
    final slotType = SlotType.fromDb(map['slot_type'] as String);
    return TimetableSlot(
      id: map['id'] as int?,
      dayOfWeek: map['day_of_week'] as int,
      startTime: map['start_time'] as String,
      endTime: map['end_time'] as String,
      slotType: slotType,
      subjectId: slotType == SlotType.freeSession
          ? null
          : map['subject_id'] as int?,
      periodWeight: (map['period_weight'] as int?) ?? 1,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'day_of_week': dayOfWeek,
      'start_time': startTime,
      'end_time': endTime,
      'slot_type': slotType.dbValue,
      'subject_id': isFree ? null : subjectId,
      'period_weight': periodWeight,
    };
  }

  TimetableSlot copyWith({
    int? id,
    int? dayOfWeek,
    String? startTime,
    String? endTime,
    SlotType? slotType,
    int? subjectId,
    bool clearSubject = false,
    int? periodWeight,
  }) {
    final nextType = slotType ?? this.slotType;
    return TimetableSlot(
      id: id ?? this.id,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      slotType: nextType,
      subjectId: (clearSubject || nextType == SlotType.freeSession)
          ? null
          : (subjectId ?? this.subjectId),
      periodWeight: periodWeight ?? this.periodWeight,
    );
  }
}

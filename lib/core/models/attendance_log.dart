enum AttendanceStatus {
  present('PRESENT'),
  bunked('BUNKED'),
  cancelled('CANCELLED'),
  onDuty('ON_DUTY');

  const AttendanceStatus(this.dbValue);
  final String dbValue;

  bool get countsAsAttended =>
      this == AttendanceStatus.present || this == AttendanceStatus.onDuty;

  bool get countsAsConducted => this != AttendanceStatus.cancelled;

  String get displayLabel => switch (this) {
        AttendanceStatus.present => 'PRESENT',
        AttendanceStatus.bunked => 'BUNKED',
        AttendanceStatus.cancelled => 'CANCELLED',
        AttendanceStatus.onDuty => 'ON DUTY',
      };

  static AttendanceStatus fromDb(String value) {
    return AttendanceStatus.values.firstWhere(
      (s) => s.dbValue == value,
      orElse: () => AttendanceStatus.present,
    );
  }
}

class AttendanceLog {
  const AttendanceLog({
    this.id,
    required this.date,
    required this.slotId,
    required this.subjectId,
    required this.status,
    this.isAutoMarked = true,
  });

  final int? id;
  final String date; // YYYY-MM-DD
  final int slotId;
  final int subjectId;
  final AttendanceStatus status;
  final bool isAutoMarked;

  factory AttendanceLog.fromMap(Map<String, Object?> map) {
    return AttendanceLog(
      id: map['id'] as int?,
      date: map['date'] as String,
      slotId: map['slot_id'] as int,
      subjectId: map['subject_id'] as int,
      status: AttendanceStatus.fromDb(map['status'] as String),
      isAutoMarked: (map['is_auto_marked'] as int? ?? 1) == 1,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'date': date,
      'slot_id': slotId,
      'subject_id': subjectId,
      'status': status.dbValue,
      'is_auto_marked': isAutoMarked ? 1 : 0,
    };
  }

  AttendanceLog copyWith({
    int? id,
    String? date,
    int? slotId,
    int? subjectId,
    AttendanceStatus? status,
    bool? isAutoMarked,
  }) {
    return AttendanceLog(
      id: id ?? this.id,
      date: date ?? this.date,
      slotId: slotId ?? this.slotId,
      subjectId: subjectId ?? this.subjectId,
      status: status ?? this.status,
      isAutoMarked: isAutoMarked ?? this.isAutoMarked,
    );
  }
}

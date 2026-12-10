enum TaskPriority {
  normal('NORMAL'),
  high('HIGH');

  const TaskPriority(this.dbValue);
  final String dbValue;

  static TaskPriority fromDb(String value) {
    return value == 'NORMAL' ? TaskPriority.normal : TaskPriority.high;
  }
}

class AcademicTask {
  const AcademicTask({
    this.id,
    required this.title,
    this.description,
    this.subjectId,
    required this.deadlineDatetime,
    this.priority = TaskPriority.high,
    this.remind48h = true,
    this.remind24h = true,
    this.remind2h = true,
    this.isCompleted = false,
  });

  final int? id;
  final String title;
  final String? description;
  final int? subjectId;
  final String deadlineDatetime; // ISO-8601 YYYY-MM-DDTHH:MM:00
  final TaskPriority priority;
  final bool remind48h;
  final bool remind24h;
  final bool remind2h;
  final bool isCompleted;

  DateTime get deadline => DateTime.parse(deadlineDatetime);

  String get deadlineDateYmd => deadlineDatetime.substring(0, 10);

  factory AcademicTask.fromMap(Map<String, Object?> map) {
    return AcademicTask(
      id: map['id'] as int?,
      title: map['title'] as String,
      description: map['description'] as String?,
      subjectId: map['subject_id'] as int?,
      deadlineDatetime: map['deadline_datetime'] as String,
      priority: TaskPriority.fromDb((map['priority'] as String?) ?? 'HIGH'),
      remind48h: (map['remind_48h'] as int? ?? 1) == 1,
      remind24h: (map['remind_24h'] as int? ?? 1) == 1,
      remind2h: (map['remind_2h'] as int? ?? 1) == 1,
      isCompleted: (map['is_completed'] as int? ?? 0) == 1,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'description': description,
      'subject_id': subjectId,
      'deadline_datetime': deadlineDatetime,
      'priority': priority.dbValue,
      'remind_48h': remind48h ? 1 : 0,
      'remind_24h': remind24h ? 1 : 0,
      'remind_2h': remind2h ? 1 : 0,
      'is_completed': isCompleted ? 1 : 0,
    };
  }

  AcademicTask copyWith({
    int? id,
    String? title,
    String? description,
    int? subjectId,
    bool clearSubject = false,
    String? deadlineDatetime,
    TaskPriority? priority,
    bool? remind48h,
    bool? remind24h,
    bool? remind2h,
    bool? isCompleted,
  }) {
    return AcademicTask(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      subjectId: clearSubject ? null : (subjectId ?? this.subjectId),
      deadlineDatetime: deadlineDatetime ?? this.deadlineDatetime,
      priority: priority ?? this.priority,
      remind48h: remind48h ?? this.remind48h,
      remind24h: remind24h ?? this.remind24h,
      remind2h: remind2h ?? this.remind2h,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }
}

enum HolidayType {
  government('GOVERNMENT'),
  custom('CUSTOM');

  const HolidayType(this.dbValue);
  final String dbValue;

  static HolidayType fromDb(String value) {
    return value == 'CUSTOM' ? HolidayType.custom : HolidayType.government;
  }
}

class Holiday {
  const Holiday({
    required this.date,
    required this.title,
    required this.type,
  });

  final String date; // YYYY-MM-DD
  final String title;
  final HolidayType type;

  factory Holiday.fromMap(Map<String, Object?> map) {
    return Holiday(
      date: map['date'] as String,
      title: map['title'] as String,
      type: HolidayType.fromDb(map['type'] as String),
    );
  }

  Map<String, Object?> toMap() {
    return {
      'date': date,
      'title': title,
      'type': type.dbValue,
    };
  }
}

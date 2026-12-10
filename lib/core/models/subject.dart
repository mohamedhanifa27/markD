class Subject {
  const Subject({
    this.id,
    required this.name,
    required this.shortCode,
    required this.colorHex,
    this.isLab = false,
  });

  final int? id;
  final String name;
  final String shortCode;
  final String colorHex;
  final bool isLab;

  factory Subject.fromMap(Map<String, Object?> map) {
    return Subject(
      id: map['id'] as int?,
      name: map['name'] as String,
      shortCode: map['short_code'] as String,
      colorHex: map['color_hex'] as String,
      isLab: (map['is_lab'] as int? ?? 0) == 1,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'short_code': shortCode,
      'color_hex': colorHex,
      'is_lab': isLab ? 1 : 0,
    };
  }

  Subject copyWith({
    int? id,
    String? name,
    String? shortCode,
    String? colorHex,
    bool? isLab,
  }) {
    return Subject(
      id: id ?? this.id,
      name: name ?? this.name,
      shortCode: shortCode ?? this.shortCode,
      colorHex: colorHex ?? this.colorHex,
      isLab: isLab ?? this.isLab,
    );
  }
}

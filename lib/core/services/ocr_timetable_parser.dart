import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/timetable_slot.dart';

class OcrParsedSubject {
  const OcrParsedSubject({
    required this.shortCode,
    required this.name,
    required this.isLab,
    required this.colorHex,
  });

  final String shortCode;
  final String name;
  final bool isLab;
  final String colorHex;
}

class OcrParsedSlot {
  const OcrParsedSlot({
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    required this.slotType,
    this.subjectCode,
    this.periodWeight = 1,
  });

  final int dayOfWeek;
  final String startTime;
  final String endTime;
  final SlotType slotType;
  final String? subjectCode;
  final int periodWeight;
}

class OcrParsedTimetable {
  const OcrParsedTimetable({
    required this.subjects,
    required this.slots,
  });

  final List<OcrParsedSubject> subjects;
  final List<OcrParsedSlot> slots;
}

class OcrTimetableParser {
  OcrTimetableParser({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  static const _defaultColors = [
    '#FFFFFF',
    '#E5E5EA',
    '#D1D1D6',
    '#AEAEB2',
    '#8E8E93',
    '#636366',
    '#C7C7CC',
    '#98989D',
  ];

  /// Calls Gemini 2.5 Flash Vision API with an uploaded college timetable image
  /// and returns validated subjects and weekly timetable slots.
  Future<OcrParsedTimetable> parseImageWithGemini({
    required Uint8List imageBytes,
    required String mimeType,
    required String apiKey,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw StateError(
        'Gemini API key not configured. Add it in Settings or edit the timetable manually.',
      );
    }

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$trimmedKey',
    );

    const prompt = '''
Extract the weekly college timetable from this image into strict JSON matching:
{
  "subjects": [
    { "short_code": "DBMS", "name": "Database Management Systems", "is_lab": false }
  ],
  "slots": [
    { "day_of_week": 1, "start_time": "09:00", "end_time": "09:50", "slot_type": "CLASS", "subject_code": "DBMS", "period_weight": 1 },
    { "day_of_week": 1, "start_time": "10:00", "end_time": "10:50", "slot_type": "FREE", "subject_code": null, "period_weight": 1 }
  ]
}
Rules:
- day_of_week: 1=Monday, 2=Tuesday, 3=Wednesday, 4=Thursday, 5=Friday, 6=Saturday.
- Times must be 24-hour HH:MM format.
- Multi-hour lab blocks must have is_lab=true and period_weight=2 or 3.
- Unscheduled / Library / Free hours must use slot_type="FREE" and subject_code=null.
Return JSON only.
''';

    final body = jsonEncode({
      'contents': [
        {
          'parts': [
            {'text': prompt},
            {
              'inline_data': {
                'mime_type': mimeType,
                'data': base64Encode(imageBytes),
              },
            },
          ],
        },
      ],
      'generationConfig': {
        'temperature': 0.1,
        'responseMimeType': 'application/json',
      },
    });

    final response = await _client
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: body,
        )
        .timeout(const Duration(seconds: 45));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Gemini Vision API failed (${response.statusCode}): ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = decoded['candidates'] as List<dynamic>? ?? const [];
    if (candidates.isEmpty) {
      throw const FormatException('Gemini returned no candidates.');
    }

    final content =
        (candidates.first as Map<String, dynamic>)['content'] as Map<String, dynamic>?;
    final parts = content?['parts'] as List<dynamic>? ?? const [];
    if (parts.isEmpty) {
      throw const FormatException('Gemini returned empty response parts.');
    }
    final rawText = (parts.first as Map<String, dynamic>)['text'] as String? ?? '';
    return parseTimetableJson(rawText);
  }

  /// Parses structured JSON returned by Gemini or manual JSON import.
  static OcrParsedTimetable parseTimetableJson(String rawText) {
    var cleaned = rawText.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned
          .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
          .replaceFirst(RegExp(r'\s*```$'), '')
          .trim();
    }

    final decoded = jsonDecode(cleaned) as Map<String, dynamic>;
    final rawSubjects = decoded['subjects'] as List<dynamic>? ?? const [];
    final rawSlots = decoded['slots'] as List<dynamic>? ?? const [];

    final subjects = <OcrParsedSubject>[];
    final seenCodes = <String>{};

    for (var i = 0; i < rawSubjects.length; i++) {
      final item = rawSubjects[i] as Map<String, dynamic>;
      final code = (item['short_code'] as String? ?? '')
          .trim()
          .toUpperCase();
      final name = (item['name'] as String? ?? code).trim();
      if (code.isEmpty || seenCodes.contains(code)) continue;
      seenCodes.add(code);
      subjects.add(
        OcrParsedSubject(
          shortCode: code,
          name: name,
          isLab: item['is_lab'] as bool? ?? false,
          colorHex: (item['color_hex'] as String?) ??
              _defaultColors[subjects.length % _defaultColors.length],
        ),
      );
    }

    final slots = <OcrParsedSlot>[];
    for (final raw in rawSlots) {
      final item = raw as Map<String, dynamic>;
      final day = (item['day_of_week'] as num?)?.toInt() ?? 1;
      if (day < 1 || day > 6) continue;

      final start = _normalizeHm(item['start_time'] as String? ?? '09:00');
      final end = _normalizeHm(item['end_time'] as String? ?? '09:50');
      final rawType = (item['slot_type'] as String? ?? 'CLASS').toUpperCase();
      final slotType =
          rawType == 'FREE' ? SlotType.freeSession : SlotType.classSession;
      final code = (item['subject_code'] as String?)?.trim().toUpperCase();
      final weight = ((item['period_weight'] as num?)?.toInt() ?? 1).clamp(1, 4);

      if (slotType == SlotType.classSession && (code == null || code.isEmpty)) {
        continue;
      }

      if (slotType == SlotType.classSession &&
          code != null &&
          !seenCodes.contains(code)) {
        seenCodes.add(code);
        subjects.add(
          OcrParsedSubject(
            shortCode: code,
            name: code,
            isLab: weight > 1,
            colorHex: _defaultColors[subjects.length % _defaultColors.length],
          ),
        );
      }

      slots.add(
        OcrParsedSlot(
          dayOfWeek: day,
          startTime: start,
          endTime: end,
          slotType: slotType,
          subjectCode: slotType == SlotType.freeSession ? null : code,
          periodWeight: weight,
        ),
      );
    }

    return OcrParsedTimetable(subjects: subjects, slots: slots);
  }

  static String _normalizeHm(String input) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(input.trim());
    if (match == null) return '09:00';
    final h = int.parse(match.group(1)!).clamp(0, 23);
    final m = int.parse(match.group(2)!).clamp(0, 59);
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }
}

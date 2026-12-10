import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/academic_task.dart';
import '../models/attendance_log.dart';
import '../models/holiday.dart';
import '../models/semester_config.dart';
import '../models/subject.dart';
import '../models/timetable_slot.dart';

class DatabaseHelper {
  DatabaseHelper._internal();

  static final DatabaseHelper instance = DatabaseHelper._internal();

  static const String dbName = 'markd_attendance.db';
  static const int _dbVersion = 2;

  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }
    _database = await _openAppDatabase();
    return _database!;
  }

  @visibleForTesting
  void attachTestDatabase(Database db) {
    _database = db;
  }

  @visibleForTesting
  Future<void> closeDatabase() async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
    }
    _database = null;
  }

  Future<String> getDatabasePath() async {
    final dir = await getDatabasesPath();
    return p.join(dir, dbName);
  }

  Future<Database> _openAppDatabase() async {
    final dbPath = await getDatabasePath();
    return openDatabase(
      dbPath,
      version: _dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: createSchema,
      onUpgrade: upgradeSchema,
    );
  }

  static Future<void> upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      final cols = await db.rawQuery('PRAGMA table_info(semester_config)');
      final hasTz = cols.any((row) => row['name'] == 'timezone_id');
      if (!hasTz) {
        await db.execute(
          "ALTER TABLE semester_config ADD COLUMN timezone_id TEXT NOT NULL DEFAULT 'Asia/Kolkata'",
        );
      }
    }
  }

  static Future<void> createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE semester_config (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        semester_name TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        target_percentage REAL NOT NULL DEFAULT 75.0,
        state_region TEXT NOT NULL DEFAULT 'TN-IN',
        timezone_id TEXT NOT NULL DEFAULT 'Asia/Kolkata',
        include_saturdays INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE subjects (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        short_code TEXT NOT NULL,
        color_hex TEXT NOT NULL,
        is_lab INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE timetable_slots (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        day_of_week INTEGER NOT NULL,
        start_time TEXT NOT NULL,
        end_time TEXT NOT NULL,
        slot_type TEXT NOT NULL,
        subject_id INTEGER,
        period_weight INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (subject_id) REFERENCES subjects(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE holidays (
        date TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        type TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE attendance_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL,
        slot_id INTEGER NOT NULL,
        subject_id INTEGER NOT NULL,
        status TEXT NOT NULL,
        is_auto_marked INTEGER NOT NULL DEFAULT 1,
        UNIQUE(date, slot_id),
        FOREIGN KEY (slot_id) REFERENCES timetable_slots(id) ON DELETE CASCADE,
        FOREIGN KEY (subject_id) REFERENCES subjects(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE academic_tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        description TEXT,
        subject_id INTEGER,
        deadline_datetime TEXT NOT NULL,
        priority TEXT NOT NULL DEFAULT 'HIGH',
        remind_48h INTEGER NOT NULL DEFAULT 1,
        remind_24h INTEGER NOT NULL DEFAULT 1,
        remind_2h INTEGER NOT NULL DEFAULT 1,
        is_completed INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (subject_id) REFERENCES subjects(id) ON DELETE SET NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_slots_day ON timetable_slots(day_of_week, start_time)',
    );
    await db.execute(
      'CREATE INDEX idx_logs_date ON attendance_logs(date)',
    );
    await db.execute(
      'CREATE INDEX idx_logs_subject ON attendance_logs(subject_id)',
    );
    await db.execute(
      'CREATE INDEX idx_tasks_deadline ON academic_tasks(deadline_datetime)',
    );
  }

  // --- Semester Config ---

  Future<SemesterConfig?> getSemesterConfig() async {
    final db = await database;
    final rows = await db.query(
      'semester_config',
      where: 'id = 1',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return SemesterConfig.fromMap(rows.first);
  }

  Future<void> saveSemesterConfig(SemesterConfig config) async {
    final db = await database;
    await db.insert(
      'semester_config',
      config.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // --- Subjects ---

  Future<List<Subject>> getAllSubjects() async {
    final db = await database;
    final rows = await db.query('subjects', orderBy: 'id ASC');
    return rows.map(Subject.fromMap).toList();
  }

  Future<Subject> insertSubject(Subject subject) async {
    final db = await database;
    final id = await db.insert('subjects', subject.toMap());
    return subject.copyWith(id: id);
  }

  Future<void> updateSubject(Subject subject) async {
    if (subject.id == null) return;
    final db = await database;
    await db.update(
      'subjects',
      subject.toMap(),
      where: 'id = ?',
      whereArgs: [subject.id],
    );
  }

  Future<void> deleteSubject(int id) async {
    final db = await database;
    await db.delete('subjects', where: 'id = ?', whereArgs: [id]);
  }

  // --- Timetable Slots ---

  Future<List<TimetableSlot>> getAllSlots() async {
    final db = await database;
    final rows = await db.query(
      'timetable_slots',
      orderBy: 'day_of_week ASC, start_time ASC',
    );
    return rows.map(TimetableSlot.fromMap).toList();
  }

  Future<List<TimetableSlot>> getSlotsForWeekday(int dayOfWeek) async {
    final db = await database;
    final rows = await db.query(
      'timetable_slots',
      where: 'day_of_week = ?',
      whereArgs: [dayOfWeek],
      orderBy: 'start_time ASC',
    );
    return rows.map(TimetableSlot.fromMap).toList();
  }

  Future<TimetableSlot> insertSlot(TimetableSlot slot) async {
    final db = await database;
    final id = await db.insert('timetable_slots', slot.toMap());
    return slot.copyWith(id: id);
  }

  Future<void> replaceAllSlots(List<TimetableSlot> slots) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('timetable_slots');
      for (final slot in slots) {
        await txn.insert('timetable_slots', slot.copyWith(id: null).toMap());
      }
    });
  }

  Future<void> deleteSlot(int id) async {
    final db = await database;
    await db.delete('timetable_slots', where: 'id = ?', whereArgs: [id]);
  }

  // --- Holidays ---

  Future<List<Holiday>> getAllHolidays() async {
    final db = await database;
    final rows = await db.query('holidays', orderBy: 'date ASC');
    return rows.map(Holiday.fromMap).toList();
  }

  Future<Holiday?> getHoliday(String dateYmd) async {
    final db = await database;
    final rows = await db.query(
      'holidays',
      where: 'date = ?',
      whereArgs: [dateYmd],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Holiday.fromMap(rows.first);
  }

  Future<void> upsertHoliday(Holiday holiday) async {
    final db = await database;
    await db.insert(
      'holidays',
      holiday.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> replaceGovernmentHolidays(List<Holiday> holidays) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'holidays',
        where: 'type = ?',
        whereArgs: [HolidayType.government.dbValue],
      );
      for (final h in holidays) {
        await txn.insert(
          'holidays',
          h.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    });
  }

  Future<void> deleteHoliday(String dateYmd) async {
    final db = await database;
    await db.delete('holidays', where: 'date = ?', whereArgs: [dateYmd]);
  }

  // --- Attendance Logs ---

  Future<List<AttendanceLog>> getAllAttendanceLogs() async {
    final db = await database;
    final rows = await db.query(
      'attendance_logs',
      orderBy: 'date ASC, slot_id ASC',
    );
    return rows.map(AttendanceLog.fromMap).toList();
  }

  Future<List<AttendanceLog>> getLogsForDate(String dateYmd) async {
    final db = await database;
    final rows = await db.query(
      'attendance_logs',
      where: 'date = ?',
      whereArgs: [dateYmd],
      orderBy: 'slot_id ASC',
    );
    return rows.map(AttendanceLog.fromMap).toList();
  }

  Future<void> insertAutoPresentLogs(
    List<({String date, int slotId, int subjectId})> entries,
  ) async {
    if (entries.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final entry in entries) {
        batch.rawInsert(
          '''
          INSERT OR IGNORE INTO attendance_logs
            (date, slot_id, subject_id, status, is_auto_marked)
          VALUES (?, ?, ?, 'PRESENT', 1)
          ''',
          [entry.date, entry.slotId, entry.subjectId],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> setAttendanceStatus({
    required String date,
    required int slotId,
    required int subjectId,
    required AttendanceStatus status,
    bool isAutoMarked = false,
  }) async {
    final db = await database;
    await db.rawInsert(
      '''
      INSERT INTO attendance_logs
        (date, slot_id, subject_id, status, is_auto_marked)
      VALUES (?, ?, ?, ?, ?)
      ON CONFLICT(date, slot_id) DO UPDATE SET
        subject_id = excluded.subject_id,
        status = excluded.status,
        is_auto_marked = excluded.is_auto_marked
      ''',
      [date, slotId, subjectId, status.dbValue, isAutoMarked ? 1 : 0],
    );
  }

  Future<void> deleteLogsForDate(String dateYmd) async {
    final db = await database;
    await db.delete(
      'attendance_logs',
      where: 'date = ?',
      whereArgs: [dateYmd],
    );
  }

  Future<void> pruneAutoMarkedLogsOutsideConfig({
    required String startDate,
    required String endDate,
    required bool includeSaturdays,
    required Set<String> holidayDates,
  }) async {
    final db = await database;
    final autoRows = await db.query(
      'attendance_logs',
      columns: ['id', 'date'],
      where: 'is_auto_marked = 1',
    );
    final idsToDelete = <int>[];
    for (final row in autoRows) {
      final id = row['id'] as int;
      final date = row['date'] as String;
      if (date.compareTo(startDate) < 0 ||
          date.compareTo(endDate) > 0 ||
          holidayDates.contains(date)) {
        idsToDelete.add(id);
        continue;
      }
      final parts = date.split('-');
      final dt = DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );
      if (dt.weekday == DateTime.sunday ||
          (!includeSaturdays && dt.weekday == DateTime.saturday)) {
        idsToDelete.add(id);
      }
    }
    if (idsToDelete.isEmpty) return;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final id in idsToDelete) {
        batch.delete('attendance_logs', where: 'id = ?', whereArgs: [id]);
      }
      await batch.commit(noResult: true);
    });
  }

  // --- Academic Tasks ---

  Future<List<AcademicTask>> getAllTasks() async {
    final db = await database;
    final rows = await db.query(
      'academic_tasks',
      orderBy: 'is_completed ASC, deadline_datetime ASC',
    );
    return rows.map(AcademicTask.fromMap).toList();
  }

  Future<List<AcademicTask>> getTasksForDate(String dateYmd) async {
    final db = await database;
    final rows = await db.query(
      'academic_tasks',
      where: 'substr(deadline_datetime, 1, 10) = ?',
      whereArgs: [dateYmd],
      orderBy: 'is_completed ASC, deadline_datetime ASC',
    );
    return rows.map(AcademicTask.fromMap).toList();
  }

  Future<AcademicTask> insertTask(AcademicTask task) async {
    final db = await database;
    final id = await db.insert('academic_tasks', task.toMap());
    return task.copyWith(id: id);
  }

  Future<void> updateTask(AcademicTask task) async {
    if (task.id == null) return;
    final db = await database;
    await db.update(
      'academic_tasks',
      task.toMap(),
      where: 'id = ?',
      whereArgs: [task.id],
    );
  }

  Future<void> markTaskCompleted(int taskId, {bool completed = true}) async {
    final db = await database;
    await db.update(
      'academic_tasks',
      {'is_completed': completed ? 1 : 0},
      where: 'id = ?',
      whereArgs: [taskId],
    );
  }

  Future<void> deleteTask(int taskId) async {
    final db = await database;
    await db.delete('academic_tasks', where: 'id = ?', whereArgs: [taskId]);
  }

  // --- Reset & Backup ---

  Future<void> resetSemesterData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('attendance_logs');
      await txn.delete('academic_tasks');
      await txn.delete('timetable_slots');
      await txn.delete('subjects');
      await txn.delete('holidays');
      await txn.delete('semester_config');
    });
  }

  Future<File> exportDatabaseCopy(String destinationPath) async {
    final db = await database;
    // Flush WAL if active so exported .db file is self-contained.
    await db.rawQuery('PRAGMA wal_checkpoint(FULL)');
    final srcPath = await getDatabasePath();
    return File(srcPath).copy(destinationPath);
  }
}

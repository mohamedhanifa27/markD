import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markd/core/database/db_helper.dart';
import 'package:markd/core/models/academic_task.dart';
import 'package:markd/core/models/semester_config.dart';
import 'package:markd/core/models/subject.dart';
import 'package:markd/core/models/timetable_slot.dart';
import 'package:markd/core/providers/attendance_provider.dart';
import 'package:markd/core/theme/app_theme.dart';
import 'package:markd/core/utils/date_utils.dart';
import 'package:markd/main.dart';
import 'package:markd/ui/widgets/dynamic_island_banner.dart';
import 'package:markd/ui/widgets/markd_brand.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> _initInMemoryTestDb() async {
  SharedPreferences.setMockInitialValues({});
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: DatabaseHelper.createSchema,
    ),
  );
  DatabaseHelper.instance.attachTestDatabase(db);
  return db;
}

void main() {
  testWidgets('launches Onboarding Wizard when no semester is configured',
      (tester) async {
    await tester.runAsync(() async {
      await _initInMemoryTestDb();
    });

    final container = ProviderContainer();
    await tester.runAsync(() => container.read(appStateProvider.future));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MarkdApp(showIntro: false),
      ),
    );
    await tester.pump();

    expect(find.text('markD'), findsOneWidget);
    expect(find.text('Semester Bounds'), findsOneWidget);
    expect(find.text('Auto-Present by Default'), findsOneWidget);
    final matTheme = tester.widget<MaterialApp>(find.byType(MaterialApp)).theme;
    expect(matTheme?.scaffoldBackgroundColor, AppTheme.scaffoldBg);
    expect(matTheme?.textTheme.bodyMedium?.fontFamily, 'PixelCode');

    container.dispose();
    await tester.runAsync(() => DatabaseHelper.instance.closeDatabase());
  });

  testWidgets('launches Command Dashboard, switches tabs, and triggers Bunk Guard',
      (tester) async {
    await tester.runAsync(() async {
      await _initInMemoryTestDb();
      final helper = DatabaseHelper.instance;
      final now = DateTime.now();
      final todayYmd = AppDateUtils.formatYmd(now);
      await helper.saveSemesterConfig(
        SemesterConfig(
          semesterName: 'Even Sem 2026',
          startDate: '${now.year}-${now.month.toString().padLeft(2, '0')}-01',
          endDate: '${now.year + 1}-03-31',
          targetPercentage: 75.0,
          stateRegion: 'TN-IN',
          includeSaturdays: true,
        ),
      );
      final sub = await helper.insertSubject(
        const Subject(
          name: 'Database Systems',
          shortCode: 'DBMS',
          colorHex: '#9D4EDD',
        ),
      );
      // Add an active/upcoming slot covering today's weekday so Mark Bunked shows.
      final weekday = now.weekday == 7 ? 1 : now.weekday;
      await helper.insertSlot(
        TimetableSlot(
          dayOfWeek: weekday,
          startTime: '00:00',
          endTime: '23:59',
          slotType: SlotType.classSession,
          subjectId: sub.id,
        ),
      );
      await helper.insertTask(
        AcademicTask(
          title: 'DBMS ER Diagram',
          subjectId: sub.id,
          deadlineDatetime: '${todayYmd}T23:00:00',
        ),
      );
    });

    final container = ProviderContainer();
    await tester.runAsync(() => container.read(appStateProvider.future));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MarkdApp(showIntro: false),
      ),
    );
    await tester.pump();

    expect(find.byType(DynamicIslandBanner), findsOneWidget);
    expect(find.text('markD'), findsWidgets);
    expect(find.text('AUTO-PRESENT'), findsOneWidget);
    expect(find.text('DBMS'), findsNWidgets(2));

    // If today is Mon-Sat, test Smart Bunk Guard dialog directly.
    if (DateTime.now().weekday != DateTime.sunday) {
      expect(find.text('Mark Bunked'), findsOneWidget);
      await tester.tap(find.text('Mark Bunked'));
      await tester.pump();
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
        if (find.text('BUNK GUARD ALERT').evaluate().isNotEmpty) break;
      }
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.text('BUNK GUARD ALERT'), findsOneWidget);
      expect(find.textContaining('DBMS ER Diagram'), findsWidgets);
      await tester.tap(find.text('Cancel Bunk'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('BUNK GUARD ALERT'), findsNothing);
    }

    await tester.tap(find.text('Calendar'));
    await tester.pump();
    expect(find.text('Calendar & Task Hub'), findsOneWidget);

    await tester.tap(find.text('Analytics'));
    await tester.pump();
    expect(find.text('Analytics & Telemetry'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pump();
    expect(find.text('Settings & Semester'), findsOneWidget);

    container.dispose();
    await tester.runAsync(() => DatabaseHelper.instance.closeDatabase());
  });

  testWidgets('MarkdApp launches with particle intro overlay and enters cleanly on tap',
      (tester) async {
    await tester.runAsync(() async {
      await _initInMemoryTestDb();
    });

    final container = ProviderContainer();
    await tester.runAsync(() => container.read(appStateProvider.future));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MarkdApp(playIntroAudio: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1600));

    expect(find.byType(MarkDIntroOverlay), findsOneWidget);
    expect(find.text('Replay'), findsNothing);

    await tester.tap(find.byType(MarkDIntroOverlay));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(MarkDIntroOverlay), findsNothing);
    expect(find.text('Semester Bounds'), findsOneWidget);

    container.dispose();
    await tester.runAsync(() => DatabaseHelper.instance.closeDatabase());
  });
}

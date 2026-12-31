import 'package:drift/native.dart';
import 'package:fitness_app/data/exercise_catalog.dart';
import 'package:fitness_app/database/app_database.dart';
import 'package:fitness_app/screens/arena_screen.dart';
import 'package:fitness_app/services/arena_service.dart';
import 'package:fitness_app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.skipGoogleFonts = true;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('ArenaStatsCalculator computes XP, streak, and weekly volume', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final benchId = await db.exerciseIdByName(ExerciseCatalog.all.first.name);
    final now = DateTime.now();

    await db.insertWorkoutWithSets(
      startTime: now.subtract(const Duration(days: 1)),
      duration: const Duration(minutes: 40),
      sets: [
        NewSetLog(exerciseId: benchId, setNumber: 1, reps: 10, weightKg: 80),
      ],
    );
    await db.insertWorkoutWithSets(
      startTime: now,
      duration: const Duration(minutes: 45),
      sets: [
        NewSetLog(exerciseId: benchId, setNumber: 1, reps: 10, weightKg: 100),
      ],
    );

    final rows = await db.watchAllWorkouts().first;
    await db.close();

    final me = ArenaStatsCalculator.computeMe(
      name: 'Alex',
      handle: '@alex',
      workouts: rows,
      now: now,
    );

    expect(me.dayStreak, 2);
    expect(me.weeklySessions, 2);
    expect(me.weeklyVolumeKg, 1800);
    expect(me.bestSetKg, 100);
    expect(me.prCount, 1);
    expect(me.xp, greaterThan(0));
  });

  test('LocalArenaService encodes and decodes HIT1 friend cards', () async {
    final service = LocalArenaService.instance;
    await service.init();

    const athlete = ArenaAthlete(
      id: 'me',
      name: 'Sam',
      handle: '@sam_lifts',
      xp: 4200,
      dayStreak: 6,
      weeklyVolumeKg: 12000,
      weeklySessions: 4,
      totalSessions: 20,
      bestSetKg: 120,
      prCount: 3,
      lastWorkoutLabel: 'Deadlift',
    );

    final code = service.encodeFriendCard(athlete);
    expect(code.startsWith('HIT1:'), isTrue);

    final decoded = service.decodeFriendCard(code);
    expect(decoded, isNotNull);
    expect(decoded!.name, 'Sam');
    expect(decoded.handle, '@sam_lifts');
    expect(decoded.xp, 4200);
    expect(decoded.dayStreak, 6);
  });

  testWidgets('ArenaScreen renders ranks, duels, feed, and squad tabs',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const ArenaScreen(
          workoutsStream: Stream.empty(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Arena'), findsOneWidget);
    expect(find.text('XP'), findsNWidgets(2));
    expect(find.text('Ranks'), findsOneWidget);
    expect(find.text('Duels'), findsOneWidget);
    expect(find.text('Feed'), findsOneWidget);
    expect(find.text('Squad'), findsOneWidget);

    await tester.tap(find.text('Duels'));
    await tester.pumpAndSettle();
    expect(find.text('New duel'), findsOneWidget);

    await tester.tap(find.text('Squad'));
    await tester.pumpAndSettle();
    expect(find.text('Invite QR'), findsOneWidget);
    expect(find.text('Demo squad rivals'), findsOneWidget);
    expect(find.textContaining('YOUR ARENA CARD'), findsOneWidget);
  });
}

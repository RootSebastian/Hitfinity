import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fitness_app/data/exercise_catalog.dart';
import 'package:fitness_app/database/app_database.dart';
import 'package:fitness_app/screens/readiness_screen.dart';
import 'package:fitness_app/services/secure_launcher.dart';
import 'package:fitness_app/theme/app_theme.dart';
import 'package:fitness_app/theme/glass_card.dart';
import 'package:fitness_app/widgets/hit_widgets.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    AppTheme.skipGoogleFonts = true;
  });
  group('SecureLauncher.isAllowed', () {
    test('allows HTTPS URLs on allowlisted hosts', () {
      expect(
          SecureLauncher.isAllowed('https://github.com/owner/repo'), isTrue);
      expect(
          SecureLauncher.isAllowed(
              'https://raw.githubusercontent.com/owner/repo/main/README.md'),
          isTrue);
      expect(SecureLauncher.isAllowed('https://play.google.com/store/apps'),
          isTrue);
    });

    test('rejects cleartext HTTP', () {
      expect(
          SecureLauncher.isAllowed('http://github.com/owner/repo'), isFalse);
    });

    test('rejects hosts outside the allowlist', () {
      expect(SecureLauncher.isAllowed('https://evil.example.com'), isFalse);
      expect(SecureLauncher.isAllowed('https://github.com.evil.example.com'),
          isFalse);
    });

    test('rejects malformed input', () {
      expect(SecureLauncher.isAllowed('not a url'), isFalse);
      expect(SecureLauncher.isAllowed(''), isFalse);
    });
  });

  group('AppTheme', () {
    test('default skin is the lime identity', () {
      expect(AppTheme.lime, AppTheme.limeDefault);
      expect(AppTheme.canvas, const Color(0xFF0A0E08));
      expect(AppTheme.surface, const Color(0xFF141A10));
      expect(AppTheme.lightPaper, const Color(0xFFF1F4E9));
    });

    test('dark, amoled, and light themes provide HitPalette extension', () {
      final dark = AppTheme.dark();
      final amoled = AppTheme.dark(amoled: true);
      final light = AppTheme.light();

      final darkPal = dark.extension<HitPalette>();
      final amoledPal = amoled.extension<HitPalette>();
      final lightPal = light.extension<HitPalette>();

      expect(darkPal, isNotNull);
      expect(amoledPal, isNotNull);
      expect(lightPal, isNotNull);
      expect(amoledPal!.bg, AppTheme.canvasDeep);
      expect(lightPal!.bg, AppTheme.lightPaper);
      // Light mode accentText should be darkened for contrast on light paper.
      expect(lightPal.accentText.computeLuminance(), lessThan(0.35));
    });
  });

  group('Core UI widgets', () {
    testWidgets('GreetingHeader renders clean salutation without emojis',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: const Scaffold(
            body: GreetingHeader(
              name: 'Alex',
              subtitle: '2 sessions this week',
            ),
          ),
        ),
      );

      expect(find.textContaining('Alex'), findsOneWidget);
      expect(find.textContaining('👋'), findsNothing);
      expect(find.text('2 sessions this week'), findsOneWidget);
    });

    testWidgets('HitBottomNav switches tabs cleanly in light and dark modes',
        (tester) async {
      var selected = 2;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: GlassCard(child: Text('Tab $selected')),
              bottomNavigationBar: HitBottomNav(
                items: const [
                  HitNavItem(Icons.fitness_center_outlined, 'Train'),
                  HitNavItem(Icons.calendar_today_outlined, 'Plan'),
                  HitNavItem(Icons.grid_view_outlined, 'Summary'),
                  HitNavItem(Icons.monitor_weight_outlined, 'Body'),
                  HitNavItem(Icons.directions_walk_outlined, 'Steps'),
                ],
                selectedIndex: selected,
                onChanged: (i) => setState(() => selected = i),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Tab 2'), findsOneWidget);
      await tester.tap(find.text('Train'));
      await tester.pumpAndSettle();
      expect(find.text('Tab 0'), findsOneWidget);
    });

    testWidgets('SegmentSwitch calls onChanged when tapped', (tester) async {
      var idx = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: SegmentSwitch(
                options: const ['Day', 'Week', 'Month'],
                index: idx,
                onChanged: (i) => setState(() => idx = i),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(idx, 1);
    });

    testWidgets('ReadinessScreen computes live score from workout logged today',
        (tester) async {
      late List<WorkoutSessionWithSets> rows;
      await tester.runAsync(() async {
        final db = AppDatabase(NativeDatabase.memory());
        final benchId =
            await db.exerciseIdByName(ExerciseCatalog.all.first.name);
        await db.insertWorkoutWithSets(
          startTime: DateTime.now(),
          duration: const Duration(minutes: 45),
          sets: [
            NewSetLog(
              exerciseId: benchId,
              setNumber: 1,
              reps: 15,
              weightKg: 300,
            ),
          ],
        );
        rows = await db.watchAllWorkouts().first;
        await db.close();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: ReadinessScreen(
                  embedded: true,
                  workoutsStream: Stream.value(rows),
                  weightsStream: const Stream.empty(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('READINESS'), findsOneWidget);
      expect(find.text('CALIBRATING'), findsNothing);
      expect(find.text('STEADY'), findsNWidgets(2)); // badge + coach header
      expect(find.text('50'), findsOneWidget);
      expect(find.text('4.5t'), findsAtLeastNWidgets(2));
      expect(find.text('7D LOAD'), findsOneWidget);
      expect(find.text('28D LOAD'), findsOneWidget);
      expect(find.text('SESSIONS'), findsOneWidget);
      expect(find.text('SESSION...'), findsNothing);
    });
  });
}

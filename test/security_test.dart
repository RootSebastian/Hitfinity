import 'package:fitness_app/screens/arena_screen.dart';
import 'package:fitness_app/screens/auth_screen.dart';
import 'package:fitness_app/services/rate_limiter.dart';
import 'package:fitness_app/theme/app_theme.dart';
import 'package:fitness_app/widgets/hit_widgets.dart';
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

  group('Security & Rate Limiting', () {
    test('RateLimiter enforces exponential lockout after maxAttempts and resets',
        () async {
      final limiter = RateLimiter(
        scope: 'test_auth',
        maxAttempts: 3,
        baseCooldown: const Duration(seconds: 10),
      );

      expect(await limiter.remainingLockout(), isNull);
      expect(await limiter.recordFailure(), isNull); // 1
      expect(await limiter.recordFailure(), isNull); // 2

      final lock1 = await limiter.recordFailure(); // 3 -> 10s
      expect(lock1, isNotNull);
      expect(lock1!.inSeconds, 10);
      expect(await limiter.remainingLockout(), isNotNull);

      final lock2 = await limiter.recordFailure(); // 4 -> 20s
      expect(lock2!.inSeconds, 20);

      await limiter.reset();
      expect(await limiter.remainingLockout(), isNull);
    });

    test('ActionThrottle blocks rapid repeated calls within cooldown', () {
      final throttle = ActionThrottle(const Duration(seconds: 5));
      expect(throttle.allow('sync'), isTrue);
      expect(throttle.allow('sync'), isFalse);
      expect(throttle.allow('other'), isTrue);
    });

    test('InputSanitizer validates email, password strength, and cleans handles',
        () {
      expect(InputSanitizer.isValidEmail('athlete@gym.com'), isTrue);
      expect(InputSanitizer.isValidEmail('bad-email'), isFalse);

      expect(
        InputSanitizer.validatePassword('abc123', isSignUp: true),
        isNotNull,
      );
      expect(
        InputSanitizer.validatePassword('onlyletters', isSignUp: true),
        isNotNull,
      );
      expect(
        InputSanitizer.validatePassword('IronLift2026', isSignUp: true),
        isNull,
      );

      expect(InputSanitizer.cleanHandle('  @@Alex!! '), '@_alex__');
      expect(
        InputSanitizer.cleanDisplayName('  Alex\x00\n '),
        'Alex',
      );
    });
  });

  group('Responsive Screen Sizes', () {
    for (final size in [
      const Size(320, 568), // iPhone SE 1st gen / compact
      const Size(390, 844), // Standard phone
      const Size(1024, 768), // Tablet / desktop
    ]) {
      testWidgets(
          'AuthScreen, ArenaScreen & HitBottomNav render without overflow at ${size.width.toInt()}x${size.height.toInt()}',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: const AuthScreen(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('HITFINITY ARENA'), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: const ArenaScreen(workoutsStream: Stream.empty()),
              bottomNavigationBar: HitBottomNav(
                items: const [
                  HitNavItem(Icons.fitness_center, 'Train'),
                  HitNavItem(Icons.restaurant, 'Diet'),
                  HitNavItem(Icons.grid_view, 'Summary'),
                  HitNavItem(Icons.directions_walk, 'Steps'),
                  HitNavItem(Icons.emoji_events, 'Arena'),
                ],
                selectedIndex: 2,
                centerIndex: 2,
                onChanged: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Arena'), findsNWidgets(2));
        expect(tester.takeException(), isNull);
      });
    }
  });
}

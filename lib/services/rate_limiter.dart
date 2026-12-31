import 'package:shared_preferences/shared_preferences.dart';

/// Persistent exponential-backoff rate limiter to block brute-force
/// authentication attempts and rapid-fire API abuse.
class RateLimiter {
  RateLimiter({
    required this.scope,
    this.maxAttempts = 5,
    this.baseCooldown = const Duration(seconds: 15),
    this.maxCooldown = const Duration(minutes: 5),
  });

  final String scope;
  final int maxAttempts;
  final Duration baseCooldown;
  final Duration maxCooldown;

  String get _attemptsKey => 'rl_${scope}_attempts';
  String get _lockedUntilKey => 'rl_${scope}_locked_until';

  Future<Duration?> remainingLockout() async {
    final prefs = await SharedPreferences.getInstance();
    final untilMs = prefs.getInt(_lockedUntilKey) ?? 0;
    if (untilMs <= 0) return null;
    final remaining = untilMs - DateTime.now().millisecondsSinceEpoch;
    if (remaining <= 0) return null;
    return Duration(milliseconds: remaining);
  }

  Future<Duration?> recordFailure() async {
    final prefs = await SharedPreferences.getInstance();
    final attempts = (prefs.getInt(_attemptsKey) ?? 0) + 1;
    await prefs.setInt(_attemptsKey, attempts);

    if (attempts < maxAttempts) return null;

    final exponent = attempts - maxAttempts;
    final factor = 1 << exponent.clamp(0, 6);
    final rawMs = baseCooldown.inMilliseconds * factor;
    final clampedMs = rawMs.clamp(
      baseCooldown.inMilliseconds,
      maxCooldown.inMilliseconds,
    );
    final lockedUntil = DateTime.now().millisecondsSinceEpoch + clampedMs;
    await prefs.setInt(_lockedUntilKey, lockedUntil);
    return Duration(milliseconds: clampedMs);
  }

  Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_attemptsKey);
    await prefs.remove(_lockedUntilKey);
  }
}

/// Lightweight in-memory action throttle to prevent spam taps on network calls.
class ActionThrottle {
  ActionThrottle(this.cooldown);

  final Duration cooldown;
  final Map<String, int> _lastRunMs = {};

  bool allow(String key) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final prev = _lastRunMs[key] ?? 0;
    if (now - prev < cooldown.inMilliseconds) {
      return false;
    }
    _lastRunMs[key] = now;
    return true;
  }
}

/// Strict input validation and sanitization for auth and social profiles.
class InputSanitizer {
  const InputSanitizer._();

  static final _emailRx = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _handleCharRx = RegExp(r'[^a-z0-9_]');
  static final _controlCharRx = RegExp(r'[\x00-\x1F\x7F]');

  static bool isValidEmail(String email) =>
      email.length <= 254 && _emailRx.hasMatch(email.trim());

  /// Returns an error message if weak, or `null` if acceptable.
  static String? validatePassword(String password, {bool isSignUp = false}) {
    if (password.length < (isSignUp ? 8 : 6)) {
      return isSignUp
          ? 'Password must be at least 8 characters.'
          : 'Password must be at least 6 characters.';
    }
    if (password.length > 128) {
      return 'Password is too long.';
    }
    if (isSignUp) {
      final hasLetter = RegExp(r'[A-Za-z]').hasMatch(password);
      final hasDigit = RegExp(r'[0-9]').hasMatch(password);
      if (!hasLetter || !hasDigit) {
        return 'Use at least 1 letter and 1 number.';
      }
    }
    return null;
  }

  static String cleanDisplayName(String raw) {
    final stripped = raw.replaceAll(_controlCharRx, '').trim();
    if (stripped.isEmpty) return 'You';
    return stripped.length > 32 ? stripped.substring(0, 32) : stripped;
  }

  static String cleanHandle(String raw) {
    var body = raw.trim().toLowerCase();
    if (body.startsWith('@')) body = body.substring(1);
    body = body.replaceAll(_handleCharRx, '_');
    if (body.length > 24) body = body.substring(0, 24);
    if (body.length < 2) body = 'iron_you';
    return '@$body';
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'arena_service.dart';
import 'rate_limiter.dart';
import 'supabase_arena_service.dart';
import 'supabase_config.dart';

/// Handles Supabase Email/Password and Google OAuth authentication,
/// with persistent brute-force rate limiting and offline fallback.
class AuthService extends ChangeNotifier {
  AuthService._();
  static final AuthService instance = AuthService._();

  static const oauthRedirectUrl = 'io.supabase.hitfinity://login-callback/';
  final RateLimiter _authLimiter = RateLimiter(scope: 'auth');

  StreamSubscription<AuthState>? _sub;
  bool _guestMode = false;

  bool get isSupabaseReady => SupabaseConfig.isInitialized;
  bool get isGuestMode => _guestMode;
  User? get currentUser => SupabaseConfig.client?.auth.currentUser;
  bool get isSignedIn => currentUser != null;

  bool get shouldShowAuthGate =>
      isSupabaseReady && !isSignedIn && !_guestMode;

  void init() {
    final client = SupabaseConfig.client;
    if (client == null || _sub != null) return;

    _syncProfileDefaults(client.auth.currentUser);
    _sub = client.auth.onAuthStateChange.listen((data) {
      if (data.session?.user != null) {
        _guestMode = false;
        _syncProfileDefaults(data.session!.user);
      }
      notifyListeners();
    });
  }

  Future<void> _syncProfileDefaults(User? user) async {
    if (user == null) return;
    await LocalArenaService.instance.init();
    // Preserve custom Arena name/handle if the user already set one.
    if (LocalArenaService.instance.myName != 'You') return;

    final meta = user.userMetadata ?? const <String, dynamic>{};
    final fullName = (meta['full_name'] ?? meta['name'] ?? '').toString().trim();
    final fallbackName = (user.email ?? 'You').split('@').first;
    final name = InputSanitizer.cleanDisplayName(
      fullName.isNotEmpty ? fullName : fallbackName,
    );
    final handle = InputSanitizer.cleanHandle(name);
    await LocalArenaService.instance.updateProfile(name: name, handle: handle);
  }

  void enterGuestMode() {
    _guestMode = true;
    notifyListeners();
  }

  void leaveGuestMode() {
    _guestMode = false;
    notifyListeners();
  }

  Future<void> _guardRateLimit() async {
    final wait = await _authLimiter.remainingLockout();
    if (wait != null) {
      final secs = wait.inSeconds.clamp(1, 300);
      throw AuthException('Too many attempts. Try again in ${secs}s.');
    }
  }

  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final client = SupabaseConfig.client;
    if (client == null) {
      throw StateError('Supabase is not configured in .env yet.');
    }
    await _guardRateLimit();
    try {
      await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      await _authLimiter.reset();
    } catch (e) {
      await _authLimiter.recordFailure();
      rethrow;
    }
  }

  Future<bool> signUpWithEmail({
    required String email,
    required String password,
    required String name,
  }) async {
    final client = SupabaseConfig.client;
    if (client == null) {
      throw StateError('Supabase is not configured in .env yet.');
    }
    await _guardRateLimit();
    final cleanName = InputSanitizer.cleanDisplayName(
      name.trim().isEmpty ? email.split('@').first : name,
    );
    try {
      final res = await client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': cleanName},
        emailRedirectTo: kIsWeb ? null : oauthRedirectUrl,
      );
      await _authLimiter.reset();
      // Returns true when email confirmation is required before a session is active.
      return res.session == null;
    } catch (e) {
      await _authLimiter.recordFailure();
      rethrow;
    }
  }

  Future<void> signInWithGoogle() async {
    final client = SupabaseConfig.client;
    if (client == null) {
      throw StateError('Supabase is not configured in .env yet.');
    }
    try {
      await client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? null : oauthRedirectUrl,
      );
    } on AuthException catch (e) {
      if (e.message.toLowerCase().contains('not enabled') ||
          e.statusCode == '400') {
        throw const AuthException(
          'Google Sign-In is not enabled in Supabase yet. Enable Google under Authentication > Providers in your Supabase Dashboard.',
        );
      }
      rethrow;
    }
  }

  Future<void> deleteAccountAndData() async {
    await SupabaseArenaSync.instance.deleteCloudData();
    await LocalArenaService.instance.resetLocalArena();
    await signOut();
  }

  Future<void> signOut() async {
    _guestMode = false;
    await SupabaseConfig.client?.auth.signOut();
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';

import 'arena_service.dart';
import 'rate_limiter.dart';
import 'supabase_arena_service.dart';

/// Listens for invite deep links such as:
/// `https://rootsebastian.github.io/Hitfinity/?add=@handle`
/// or `hitfinity://add?handle=@handle`
class DeepLinkService {
  DeepLinkService._();
  static final DeepLinkService instance = DeepLinkService._();

  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _sub;

  void init() {
    if (_sub != null) return;
    _appLinks.getInitialLink().then((uri) {
      if (uri != null) _handleUri(uri);
    }).catchError((Object e) {
      debugPrint('DeepLinkService.getInitialLink error: $e');
    });
    _sub = _appLinks.uriLinkStream.listen(
      _handleUri,
      onError: (Object e) => debugPrint('DeepLinkService.stream error: $e'),
    );
  }

  Future<void> _handleUri(Uri uri) async {
    final rawAdd = uri.queryParameters['add'] ?? uri.queryParameters['handle'];
    if (rawAdd == null || rawAdd.trim().isEmpty) return;
    await _addHandle(rawAdd);
  }

  /// Parses either an invite URL (`https://.../?add=@handle`) or a raw `@handle`
  /// from an in-app QR scan and adds the friend.
  ///
  /// Returns `(handle: '@...', error: null)` on success, or
  /// `(handle: null, error: '...')` if the QR code is invalid or the handle
  /// does not exist in Supabase.
  Future<({String? handle, String? error})> addFriendFromScan(String raw) async {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return (handle: null, error: 'Not a valid Hitfinity friend QR code.');
    }

    final uri = Uri.tryParse(trimmed);
    String? candidate;
    if (uri != null && uri.hasScheme) {
      candidate = uri.queryParameters['add'] ?? uri.queryParameters['handle'];
      if (candidate == null || candidate.trim().isEmpty) {
        return (handle: null, error: 'Not a valid Hitfinity friend QR code.');
      }
    } else {
      candidate = trimmed;
    }

    return _addHandle(candidate);
  }

  Future<({String? handle, String? error})> _addHandle(String rawHandle) async {
    final handle = InputSanitizer.cleanHandle(rawHandle);
    if (handle == '@' || handle.length < 2) {
      return (handle: null, error: 'Not a valid Hitfinity handle.');
    }

    await LocalArenaService.instance.init();

    if (SupabaseArenaSync.instance.isEnabled) {
      final linked = await SupabaseArenaSync.instance.addFriendByHandle(handle);
      if (!linked) {
        return (handle: null, error: 'Handle $handle does not exist.');
      }
      return (handle: handle, error: null);
    }

    final cleanName = handle.replaceFirst('@', '').replaceAll('_', ' ');
    await LocalArenaService.instance.addFriend(
      ArenaAthlete(
        id: 'invite_${handle.replaceAll('@', '')}',
        name: cleanName.isEmpty ? 'Gym Partner' : cleanName,
        handle: handle,
        xp: 500,
        dayStreak: 1,
        weeklyVolumeKg: 0,
        weeklySessions: 0,
        totalSessions: 0,
        bestSetKg: 0,
        prCount: 0,
        lastWorkoutLabel: 'Invited via link',
        lastActiveAt: DateTime.now(),
      ),
    );
    return (handle: handle, error: null);
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}

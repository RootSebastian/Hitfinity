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

    final handle = InputSanitizer.cleanHandle(rawAdd);
    await LocalArenaService.instance.init();

    if (SupabaseArenaSync.instance.isEnabled) {
      final linked = await SupabaseArenaSync.instance.addFriendByHandle(handle);
      if (linked) return;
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
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}

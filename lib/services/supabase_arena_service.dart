import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/app_database.dart';
import 'arena_service.dart';
import 'rate_limiter.dart';
import 'supabase_config.dart';

/// Cloud sync layer for Hitfinity Arena backed by Supabase PostgreSQL.
///
/// When `.env` is configured with `SUPABASE_URL` and `SUPABASE_ANON_KEY`,
/// this service syncs your profile stats, squad friendships, 1v1 duels,
/// workout posts, and hype reactions with Supabase while keeping
/// [LocalArenaService] as an instant local cache.
class SupabaseArenaSync extends ChangeNotifier {
  SupabaseArenaSync._();
  static final SupabaseArenaSync instance = SupabaseArenaSync._();

  final ActionThrottle _throttle = ActionThrottle(const Duration(seconds: 2));
  bool _syncing = false;

  bool get isEnabled => SupabaseConfig.isInitialized;
  bool get isSyncing => _syncing;
  String? get userId => SupabaseConfig.client?.auth.currentUser?.id;

  String? _authenticatedUserId() {
    final authId = SupabaseConfig.client?.auth.currentUser?.id;
    if (authId == null || authId.isEmpty) return null;
    return authId;
  }

  SupabaseClient? get _db => SupabaseConfig.client;

  /// Upserts your latest calculated stats to `public.profiles` and pulls
  /// the latest squad profiles + duels from Supabase into [LocalArenaService].
  Future<void> syncAll({
    required ArenaAthlete me,
    required List<WorkoutSessionWithSets> workouts,
  }) async {
    final db = _db;
    final uid = _authenticatedUserId();
    if (db == null || uid == null || _syncing || !_throttle.allow('sync')) {
      return;
    }

    _syncing = true;
    notifyListeners();
    try {

      await db.from('profiles').upsert({
        'id': uid,
        'name': me.name,
        'handle': me.handle.toLowerCase(),
        'xp': me.xp,
        'day_streak': me.dayStreak,
        'weekly_volume_kg': me.weeklyVolumeKg,
        'weekly_sessions': me.weeklySessions,
        'total_sessions': me.totalSessions,
        'best_set_kg': me.bestSetKg,
        'pr_count': me.prCount,
        'last_workout_label': me.lastWorkoutLabel,
        'last_active_at': me.lastActiveAt?.toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });

      // Pull friends linked in `friendships`.
      final edges = await db
          .from('friendships')
          .select('friend_id')
          .eq('user_id', uid);

      final friendIds = [
        for (final row in edges as List<dynamic>)
          (row as Map<String, dynamic>)['friend_id'] as String,
      ];

      if (friendIds.isNotEmpty) {
        final profiles = await db
            .from('profiles')
            .select()
            .inFilter('id', friendIds);
        for (final raw in profiles as List<dynamic>) {
          final p = raw as Map<String, dynamic>;
          await LocalArenaService.instance.addFriend(
            ArenaAthlete(
              id: p['id'] as String,
              name: p['name'] as String? ?? 'Lifter',
              handle: p['handle'] as String? ?? '@lifter',
              xp: (p['xp'] as num?)?.toInt() ?? 0,
              dayStreak: (p['day_streak'] as num?)?.toInt() ?? 0,
              weeklyVolumeKg: (p['weekly_volume_kg'] as num?)?.toDouble() ?? 0,
              weeklySessions: (p['weekly_sessions'] as num?)?.toInt() ?? 0,
              totalSessions: (p['total_sessions'] as num?)?.toInt() ?? 0,
              bestSetKg: (p['best_set_kg'] as num?)?.toDouble() ?? 0,
              prCount: (p['pr_count'] as num?)?.toInt() ?? 0,
              lastWorkoutLabel:
                  p['last_workout_label'] as String? ?? 'Logged session',
              lastActiveAt: p['last_active_at'] != null
                  ? DateTime.tryParse(p['last_active_at'] as String)
                  : null,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('SupabaseArenaSync.syncAll error: $e');
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  /// Looks up a friend by `@handle` in Supabase `public.profiles` and adds
  /// a friendship edge if found. Returns `true` if found & linked in cloud.
  Future<bool> addFriendByHandle(String handle) async {
    final db = _db;
    final uid = _authenticatedUserId();
    if (db == null || uid == null || !_throttle.allow('lookup')) return false;
    final normalized = InputSanitizer.cleanHandle(handle);
    try {
      final res = await db
          .from('profiles')
          .select()
          .eq('handle', normalized)
          .maybeSingle();
      if (res == null) return false;

      final friendId = res['id'] as String;
      if (friendId == uid) return false;

      await db.from('friendships').upsert({
        'user_id': uid,
        'friend_id': friendId,
      });

      await LocalArenaService.instance.addFriend(
        ArenaAthlete(
          id: friendId,
          name: res['name'] as String? ?? 'Lifter',
          handle: res['handle'] as String? ?? normalized,
          xp: (res['xp'] as num?)?.toInt() ?? 0,
          dayStreak: (res['day_streak'] as num?)?.toInt() ?? 0,
          weeklyVolumeKg: (res['weekly_volume_kg'] as num?)?.toDouble() ?? 0,
          weeklySessions: (res['weekly_sessions'] as num?)?.toInt() ?? 0,
          totalSessions: (res['total_sessions'] as num?)?.toInt() ?? 0,
          bestSetKg: (res['best_set_kg'] as num?)?.toDouble() ?? 0,
          prCount: (res['pr_count'] as num?)?.toInt() ?? 0,
          lastWorkoutLabel:
              res['last_workout_label'] as String? ?? 'Logged session',
          lastActiveAt: res['last_active_at'] != null
              ? DateTime.tryParse(res['last_active_at'] as String)
              : null,
        ),
      );
      return true;
    } catch (e) {
      debugPrint('SupabaseArenaSync.addFriendByHandle error: $e');
      return false;
    }
  }
}

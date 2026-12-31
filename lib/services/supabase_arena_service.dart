import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/app_database.dart';
import 'arena_service.dart';
import 'rate_limiter.dart';
import 'supabase_config.dart';

/// Full cloud sync layer for Hitfinity Arena backed by Supabase PostgreSQL:
/// syncs `profiles`, `friendships`, `duels`, `workout_posts`, and `post_hypes`.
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
        'name': InputSanitizer.cleanDisplayName(me.name),
        'handle': InputSanitizer.cleanHandle(me.handle),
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

      // Publish up to 5 recent workouts to `workout_posts` so friends see PRs/feed.
      final sorted = [...workouts]
        ..sort((a, b) => b.startTime.compareTo(a.startTime));
      for (final w in sorted.take(5)) {
        var vol = 0.0;
        var topWt = 0.0;
        for (final s in w.sets) {
          final wt = s.setLog.weightKg ?? 0;
          vol += (wt > 0 ? wt : 30.0) * s.setLog.reps;
          if (wt > topWt) topWt = wt;
        }
        final exNames = w.sets.map((s) => s.exercise.name).toSet().toList();
        final title = exNames.isEmpty
            ? 'Workout Session'
            : exNames.take(2).join(' & ');
        final summary = topWt > 0
            ? '${w.sets.length} sets · Top set ${topWt.toStringAsFixed(0)} kg'
            : '${w.sets.length} bodyweight sets';
        await db.from('workout_posts').upsert({
          'id': 'post_${uid}_${w.id}',
          'athlete_id': uid,
          'athlete_name': InputSanitizer.cleanDisplayName(me.name),
          'athlete_handle': InputSanitizer.cleanHandle(me.handle),
          'title': title,
          'summary': summary,
          'volume_kg': vol,
          'duration_minutes': math.max(1, w.duration.inMinutes),
          'is_pr': topWt >= 100,
          'created_at': w.startTime.toIso8601String(),
        });
      }

      // 1. Pull friends linked in `friendships` (either direction).
      final edges = await db
          .from('friendships')
          .select('user_id, friend_id')
          .or('user_id.eq.$uid,friend_id.eq.$uid');

      final friendIds = <String>{};
      for (final row in edges as List<dynamic>) {
        final m = row as Map<String, dynamic>;
        final u = m['user_id'] as String;
        final f = m['friend_id'] as String;
        if (u != uid) friendIds.add(u);
        if (f != uid) friendIds.add(f);
      }

      final remoteFriends = <ArenaAthlete>[];
      if (friendIds.isNotEmpty) {
        final profiles = await db
            .from('profiles')
            .select()
            .inFilter('id', friendIds.toList());
        for (final raw in profiles as List<dynamic>) {
          final p = raw as Map<String, dynamic>;
          remoteFriends.add(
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

      // 2. Pull active 1v1 duels involving me.
      final rawDuels = await db
          .from('duels')
          .select()
          .or('challenger_id.eq.$uid,friend_id.eq.$uid');

      final remoteDuels = <ArenaDuel>[];
      for (final raw in rawDuels as List<dynamic>) {
        final d = raw as Map<String, dynamic>;
        final typeName = d['duel_type'] as String? ?? DuelType.volume.name;
        final type = DuelType.values.firstWhere(
          (e) => e.name == typeName,
          orElse: () => DuelType.volume,
        );
        final challengerId = d['challenger_id'] as String;
        final opponentId =
            challengerId == uid ? (d['friend_id'] as String) : challengerId;
        final matchedFriend =
            remoteFriends.where((f) => f.id == opponentId).firstOrNull;
        remoteDuels.add(
          ArenaDuel(
            id: d['id'] as String,
            friendId: opponentId,
            friendName: matchedFriend?.name ??
                (d['friend_name'] as String? ?? 'Rival'),
            friendHandle: matchedFriend?.handle ??
                (d['friend_handle'] as String? ?? '@rival'),
            type: type,
            createdAt: DateTime.parse(d['created_at'] as String),
            endsAt: DateTime.parse(d['ends_at'] as String),
          ),
        );
      }

      // 3. Pull workout_posts + post_hypes for squad.
      final squadIds = [uid, ...friendIds];
      final rawPosts = await db
          .from('workout_posts')
          .select()
          .inFilter('athlete_id', squadIds)
          .order('created_at', ascending: false)
          .limit(30);

      final postIds = [
        for (final p in rawPosts as List<dynamic>)
          (p as Map<String, dynamic>)['id'] as String,
      ];

      final hypeCounts = <String, int>{};
      final myHypedIds = <String>{};
      if (postIds.isNotEmpty) {
        final rawHypes = await db
            .from('post_hypes')
            .select('post_id, user_id')
            .inFilter('post_id', postIds);
        for (final h in rawHypes as List<dynamic>) {
          final m = h as Map<String, dynamic>;
          final pid = m['post_id'] as String;
          hypeCounts[pid] = (hypeCounts[pid] ?? 0) + 1;
          if (m['user_id'] == uid) myHypedIds.add(pid);
        }
      }

      final remotePosts = <ArenaFeedPost>[];
      for (final p in rawPosts) {
        final pid = p['id'] as String;
        final aid = p['athlete_id'] as String;
        remotePosts.add(
          ArenaFeedPost(
            id: pid,
            athleteId: aid,
            athleteName: p['athlete_name'] as String? ?? 'Lifter',
            athleteHandle: p['athlete_handle'] as String? ?? '@lifter',
            title: p['title'] as String? ?? 'Workout Session',
            summary: p['summary'] as String? ?? '',
            volumeKg: (p['volume_kg'] as num?)?.toDouble() ?? 0,
            durationMinutes: (p['duration_minutes'] as num?)?.toInt() ?? 45,
            timestamp: DateTime.parse(p['created_at'] as String),
            isPr: p['is_pr'] as bool? ?? false,
            isMe: aid == uid,
            hypeCount: hypeCounts[pid] ?? 0,
            hypedByMe: myHypedIds.contains(pid),
          ),
        );
      }

      await LocalArenaService.instance.mergeRemoteSync(
        remoteFriends: remoteFriends,
        remoteDuels: remoteDuels,
        remotePosts: remotePosts,
        remoteHypedPostIds: myHypedIds,
      );
    } catch (e) {
      debugPrint('SupabaseArenaSync.syncAll error: $e');
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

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

  Future<void> pushDuel(ArenaDuel duel) async {
    final db = _db;
    final uid = _authenticatedUserId();
    if (db == null || uid == null) return;
    try {
      await db.from('duels').upsert({
        'id': duel.id,
        'challenger_id': uid,
        'friend_id': duel.friendId,
        'friend_name': duel.friendName,
        'friend_handle': duel.friendHandle,
        'duel_type': duel.type.name,
        'created_at': duel.createdAt.toIso8601String(),
        'ends_at': duel.endsAt.toIso8601String(),
      });
    } catch (e) {
      debugPrint('SupabaseArenaSync.pushDuel error: $e');
    }
  }

  Future<void> deleteDuel(String duelId) async {
    final db = _db;
    final uid = _authenticatedUserId();
    if (db == null || uid == null) return;
    try {
      await db.from('duels').delete().eq('id', duelId);
    } catch (e) {
      debugPrint('SupabaseArenaSync.deleteDuel error: $e');
    }
  }

  Future<void> toggleHype(String postId, bool hyped) async {
    final db = _db;
    final uid = _authenticatedUserId();
    if (db == null || uid == null) return;
    try {
      if (hyped) {
        await db.from('post_hypes').upsert({
          'post_id': postId,
          'user_id': uid,
        });
      } else {
        await db
            .from('post_hypes')
            .delete()
            .eq('post_id', postId)
            .eq('user_id', uid);
      }
    } catch (e) {
      debugPrint('SupabaseArenaSync.toggleHype error: $e');
    }
  }

  Future<void> deleteCloudData() async {
    final db = _db;
    final uid = _authenticatedUserId();
    if (db == null || uid == null) return;
    await db.from('post_hypes').delete().eq('user_id', uid);
    await db.from('workout_posts').delete().eq('athlete_id', uid);
    await db.from('duels').delete().eq('challenger_id', uid);
    await db.from('friendships').delete().eq('user_id', uid);
    await db.from('profiles').delete().eq('id', uid);
  }
}

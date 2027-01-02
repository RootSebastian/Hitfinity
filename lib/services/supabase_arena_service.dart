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
  List<ArenaAthlete> _incomingRequests = const [];
  List<ArenaAthlete> _outgoingRequests = const [];

  bool get isEnabled => SupabaseConfig.isInitialized;
  bool get isSyncing => _syncing;
  String? get userId => SupabaseConfig.client?.auth.currentUser?.id;
  List<ArenaAthlete> get incomingRequests =>
      List.unmodifiable(_incomingRequests);
  List<ArenaAthlete> get outgoingRequests =>
      List.unmodifiable(_outgoingRequests);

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

      // 1. Pull friendships (`pending` and `accepted`) involving me.
      final edges = await db
          .from('friendships')
          .select('user_id, friend_id, status')
          .or('user_id.eq.$uid,friend_id.eq.$uid');

      final acceptedIds = <String>{};
      final incomingIds = <String>{};
      final outgoingIds = <String>{};
      for (final row in edges as List<dynamic>) {
        final m = row as Map<String, dynamic>;
        final u = m['user_id'] as String;
        final f = m['friend_id'] as String;
        final status = m['status'] as String? ?? 'accepted';
        final other = u == uid ? f : u;
        if (other == uid) continue;
        if (status == 'accepted') {
          acceptedIds.add(other);
        } else if (f == uid) {
          incomingIds.add(other);
        } else {
          outgoingIds.add(other);
        }
      }

      final allLookupIds = <String>{
        ...acceptedIds,
        ...incomingIds,
        ...outgoingIds,
      };

      final byId = <String, ArenaAthlete>{};
      if (allLookupIds.isNotEmpty) {
        final profiles = await db
            .from('public_profiles')
            .select()
            .inFilter('id', allLookupIds.toList());
        for (final raw in profiles as List<dynamic>) {
          final p = raw as Map<String, dynamic>;
          final athlete = _athleteFromPublicProfile(p);
          byId[athlete.id] = athlete;
        }
      }

      final remoteFriends = [
        for (final id in acceptedIds)
          if (byId.containsKey(id)) byId[id]!,
      ];
      _incomingRequests = [
        for (final id in incomingIds)
          if (byId.containsKey(id)) byId[id]!,
      ];
      _outgoingRequests = [
        for (final id in outgoingIds)
          if (byId.containsKey(id)) byId[id]!,
      ];
      final friendIds = acceptedIds;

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

  ArenaAthlete _athleteFromPublicProfile(Map<String, dynamic> p) {
    return ArenaAthlete(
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
      lastWorkoutLabel: p['last_workout_label'] as String? ?? 'Logged session',
      lastActiveAt: p['last_active_at'] != null
          ? DateTime.tryParse(p['last_active_at'] as String)
          : null,
    );
  }

  Future<bool> addFriendByHandle(String handle) async {
    final db = _db;
    final uid = _authenticatedUserId();
    if (db == null || uid == null || !_throttle.allow('lookup')) return false;
    final normalized = InputSanitizer.cleanHandle(handle);
    try {
      final res = await db
          .from('public_profiles')
          .select()
          .eq('handle', normalized)
          .maybeSingle();
      if (res == null) return false;

      final friendId = res['id'] as String;
      if (friendId == uid) return false;

      // If the other user already sent us a pending request, accept it.
      if (_incomingRequests.any((r) => r.id == friendId)) {
        return await acceptFriendRequest(friendId);
      }

      await db.from('friendships').insert({
        'user_id': uid,
        'friend_id': friendId,
        'status': 'pending',
      });

      final athlete = _athleteFromPublicProfile(res);
      if (!_outgoingRequests.any((r) => r.id == friendId)) {
        _outgoingRequests = [..._outgoingRequests, athlete];
        notifyListeners();
      }
      return true;
    } catch (e) {
      debugPrint('SupabaseArenaSync.addFriendByHandle error: $e');
      return false;
    }
  }

  Future<bool> acceptFriendRequest(String requesterId) async {
    final db = _db;
    final uid = _authenticatedUserId();
    if (db == null || uid == null) return false;
    try {
      await db
          .from('friendships')
          .update({'status': 'accepted'})
          .eq('user_id', requesterId)
          .eq('friend_id', uid)
          .eq('status', 'pending');

      final matched =
          _incomingRequests.where((r) => r.id == requesterId).firstOrNull;
      _incomingRequests =
          _incomingRequests.where((r) => r.id != requesterId).toList();
      if (matched != null) {
        await LocalArenaService.instance.addFriend(matched);
      }
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('SupabaseArenaSync.acceptFriendRequest error: $e');
      return false;
    }
  }

  Future<void> declineOrRemoveFriend(String otherUserId) async {
    final db = _db;
    final uid = _authenticatedUserId();
    if (db == null || uid == null) return;
    try {
      await db
          .from('friendships')
          .delete()
          .or('and(user_id.eq.$uid,friend_id.eq.$otherUserId),'
              'and(user_id.eq.$otherUserId,friend_id.eq.$uid)');
      _incomingRequests =
          _incomingRequests.where((r) => r.id != otherUserId).toList();
      _outgoingRequests =
          _outgoingRequests.where((r) => r.id != otherUserId).toList();
      notifyListeners();
    } catch (e) {
      debugPrint('SupabaseArenaSync.declineOrRemoveFriend error: $e');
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

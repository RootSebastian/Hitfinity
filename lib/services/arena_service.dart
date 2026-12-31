import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';

enum ArenaTier {
  bronze('Bronze', 0, 1000),
  silver('Silver', 1000, 3000),
  gold('Gold', 3000, 7000),
  platinum('Platinum', 7000, 14000),
  diamond('Diamond', 14000, 25000),
  apex('Apex', 25000, 50000);

  const ArenaTier(this.label, this.minXp, this.nextXp);

  final String label;
  final int minXp;
  final int nextXp;

  static ArenaTier forXp(int xp) {
    for (var i = values.length - 1; i >= 0; i--) {
      if (xp >= values[i].minXp) return values[i];
    }
    return bronze;
  }
}

enum DuelType {
  volume('7-Day Volume War', 'Most kg lifted in 7 days', 'kg'),
  streak('Streak Survival', 'Longest consecutive training streak', 'd'),
  sessions('Session Sprint', 'Most workouts logged in 7 days', 'sessions'),
  topSet('Top Set Showdown', 'Heaviest single set lifted', 'kg');

  const DuelType(this.title, this.subtitle, this.unit);

  final String title;
  final String subtitle;
  final String unit;
}

class ArenaBadge {
  const ArenaBadge({
    required this.id,
    required this.title,
    required this.description,
    required this.unlocked,
  });

  final String id;
  final String title;
  final String description;
  final bool unlocked;
}

class ArenaAthlete {
  const ArenaAthlete({
    required this.id,
    required this.name,
    required this.handle,
    required this.xp,
    required this.dayStreak,
    required this.weeklyVolumeKg,
    required this.weeklySessions,
    required this.totalSessions,
    required this.bestSetKg,
    required this.prCount,
    this.isMe = false,
    this.lastWorkoutLabel = 'Rest day',
    this.lastActiveAt,
  });

  final String id;
  final String name;
  final String handle;
  final int xp;
  final int dayStreak;
  final double weeklyVolumeKg;
  final int weeklySessions;
  final int totalSessions;
  final double bestSetKg;
  final int prCount;
  final bool isMe;
  final String lastWorkoutLabel;
  final DateTime? lastActiveAt;

  ArenaTier get tier => ArenaTier.forXp(xp);

  double get tierProgress {
    final t = tier;
    if (t == ArenaTier.apex) return 1.0;
    final span = (t.nextXp - t.minXp).clamp(1, 1000000);
    return ((xp - t.minXp) / span).clamp(0.0, 1.0);
  }

  double get streakMultiplier {
    if (dayStreak >= 14) return 1.5;
    if (dayStreak >= 7) return 1.25;
    if (dayStreak >= 3) return 1.15;
    return 1.0;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'handle': handle,
        'xp': xp,
        'dayStreak': dayStreak,
        'weeklyVolumeKg': weeklyVolumeKg,
        'weeklySessions': weeklySessions,
        'totalSessions': totalSessions,
        'bestSetKg': bestSetKg,
        'prCount': prCount,
        'lastWorkoutLabel': lastWorkoutLabel,
        'lastActiveAt': lastActiveAt?.toIso8601String(),
      };

  factory ArenaAthlete.fromJson(Map<String, dynamic> j, {bool isMe = false}) {
    return ArenaAthlete(
      id: j['id'] as String? ?? 'friend_${DateTime.now().millisecondsSinceEpoch}',
      name: j['name'] as String? ?? 'Lifter',
      handle: j['handle'] as String? ?? '@lifter',
      xp: (j['xp'] as num?)?.toInt() ?? 0,
      dayStreak: (j['dayStreak'] as num?)?.toInt() ?? 0,
      weeklyVolumeKg: (j['weeklyVolumeKg'] as num?)?.toDouble() ?? 0,
      weeklySessions: (j['weeklySessions'] as num?)?.toInt() ?? 0,
      totalSessions: (j['totalSessions'] as num?)?.toInt() ?? 0,
      bestSetKg: (j['bestSetKg'] as num?)?.toDouble() ?? 0,
      prCount: (j['prCount'] as num?)?.toInt() ?? 0,
      isMe: isMe,
      lastWorkoutLabel: j['lastWorkoutLabel'] as String? ?? 'Logged session',
      lastActiveAt: j['lastActiveAt'] != null
          ? DateTime.tryParse(j['lastActiveAt'] as String)
          : null,
    );
  }
}

class ArenaDuel {
  const ArenaDuel({
    required this.id,
    required this.friendId,
    required this.friendName,
    required this.friendHandle,
    required this.type,
    required this.createdAt,
    required this.endsAt,
    this.myBaseline = 0,
    this.friendOffset = 0,
  });

  final String id;
  final String friendId;
  final String friendName;
  final String friendHandle;
  final DuelType type;
  final DateTime createdAt;
  final DateTime endsAt;
  final double myBaseline;
  final double friendOffset;

  int get daysLeft {
    final diff = endsAt.difference(DateTime.now()).inDays;
    return diff < 0 ? 0 : diff;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'friendId': friendId,
        'friendName': friendName,
        'friendHandle': friendHandle,
        'type': type.name,
        'createdAt': createdAt.toIso8601String(),
        'endsAt': endsAt.toIso8601String(),
        'myBaseline': myBaseline,
        'friendOffset': friendOffset,
      };

  factory ArenaDuel.fromJson(Map<String, dynamic> j) {
    final typeName = j['type'] as String? ?? DuelType.volume.name;
    final type = DuelType.values.firstWhere(
      (e) => e.name == typeName,
      orElse: () => DuelType.volume,
    );
    return ArenaDuel(
      id: j['id'] as String,
      friendId: j['friendId'] as String,
      friendName: j['friendName'] as String,
      friendHandle: j['friendHandle'] as String,
      type: type,
      createdAt: DateTime.parse(j['createdAt'] as String),
      endsAt: DateTime.parse(j['endsAt'] as String),
      myBaseline: (j['myBaseline'] as num?)?.toDouble() ?? 0,
      friendOffset: (j['friendOffset'] as num?)?.toDouble() ?? 0,
    );
  }
}

class ArenaFeedPost {
  const ArenaFeedPost({
    required this.id,
    required this.athleteId,
    required this.athleteName,
    required this.athleteHandle,
    required this.title,
    required this.summary,
    required this.volumeKg,
    required this.durationMinutes,
    required this.timestamp,
    this.isPr = false,
    this.isMe = false,
    this.hypeCount = 0,
    this.hypedByMe = false,
  });

  final String id;
  final String athleteId;
  final String athleteName;
  final String athleteHandle;
  final String title;
  final String summary;
  final double volumeKg;
  final int durationMinutes;
  final DateTime timestamp;
  final bool isPr;
  final bool isMe;
  final int hypeCount;
  final bool hypedByMe;
}

/// Pure calculation engine turning local SQLite workouts into live XP,
/// streaks, PRs, and competitive athlete stats.
class ArenaStatsCalculator {
  const ArenaStatsCalculator._();

  static ArenaAthlete computeMe({
    required String name,
    required String handle,
    required List<WorkoutSessionWithSets> workouts,
    int wonDuels = 0,
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    final today = DateTime(clock.year, clock.month, clock.day);
    final weekCutoff = today.subtract(const Duration(days: 6));

    final activeDays = <DateTime>{};
    var weeklyVolumeKg = 0.0;
    var totalVolumeKg = 0.0;
    var weeklySessions = 0;
    var bestSetKg = 0.0;

    // Track per-exercise running best weight to count PR sessions.
    final sorted = [...workouts]
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final bestByExercise = <int, double>{};
    var prCount = 0;

    for (final w in sorted) {
      final d = DateTime(w.startTime.year, w.startTime.month, w.startTime.day);
      activeDays.add(d);

      var sessionVol = 0.0;
      var sessionHadPr = false;
      for (final s in w.sets) {
        final wt = s.setLog.weightKg ?? 0;
        final reps = s.setLog.reps;
        if (wt > 0) {
          sessionVol += wt * reps;
          if (wt > bestSetKg) bestSetKg = wt;
          final prevBest = bestByExercise[s.exercise.id] ?? 0;
          if (prevBest > 0 && wt > prevBest) {
            sessionHadPr = true;
          }
          if (wt > prevBest) {
            bestByExercise[s.exercise.id] = wt;
          }
        } else {
          // Bodyweight credit (~30kg equivalent per rep for XP/tonnage).
          sessionVol += 30.0 * reps;
        }
      }
      if (sessionHadPr) prCount++;
      totalVolumeKg += sessionVol;
      if (!d.isBefore(weekCutoff)) {
        weeklyVolumeKg += sessionVol;
        weeklySessions++;
      }
    }

    // Active streak: consecutive days ending today or yesterday.
    var streak = 0;
    var cursor = activeDays.contains(today)
        ? today
        : today.subtract(const Duration(days: 1));
    while (activeDays.contains(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    final rawXp = workouts.length * 120 +
        (totalVolumeKg / 100).round() +
        streak * 60 +
        prCount * 150 +
        wonDuels * 250;

    String lastLabel = 'No sessions yet';
    DateTime? lastAt;
    if (sorted.isNotEmpty) {
      final latest = sorted.last;
      lastAt = latest.startTime;
      final exNames = latest.sets.map((e) => e.exercise.name).toSet().toList();
      if (exNames.isEmpty) {
        lastLabel = '${latest.duration.inMinutes}m session';
      } else {
        final head = exNames.take(2).join(' · ');
        lastLabel = exNames.length > 2 ? '$head +${exNames.length - 2}' : head;
      }
    }

    return ArenaAthlete(
      id: 'me',
      name: name,
      handle: handle,
      xp: rawXp,
      dayStreak: streak,
      weeklyVolumeKg: weeklyVolumeKg,
      weeklySessions: weeklySessions,
      totalSessions: workouts.length,
      bestSetKg: bestSetKg,
      prCount: prCount,
      isMe: true,
      lastWorkoutLabel: lastLabel,
      lastActiveAt: lastAt,
    );
  }

  static List<ArenaBadge> badgesFor(ArenaAthlete me, int duelCount) {
    return [
      ArenaBadge(
        id: 'first_blood',
        title: 'First Blood',
        description: 'Log your first gym session',
        unlocked: me.totalSessions >= 1,
      ),
      ArenaBadge(
        id: 'iron_streak',
        title: '7-Day Iron',
        description: 'Hold a 7+ day training streak',
        unlocked: me.dayStreak >= 7,
      ),
      ArenaBadge(
        id: 'tonnage_10t',
        title: '10t Club',
        description: 'Move 10,000 kg in 7 days',
        unlocked: me.weeklyVolumeKg >= 10000,
      ),
      ArenaBadge(
        id: 'heavy_metal',
        title: 'Heavy Metal',
        description: 'Hit a 100+ kg top set',
        unlocked: me.bestSetKg >= 100,
      ),
      ArenaBadge(
        id: 'pr_hunter',
        title: 'PR Hunter',
        description: 'Set 3+ personal records',
        unlocked: me.prCount >= 3,
      ),
      ArenaBadge(
        id: 'duelist',
        title: 'Arena Duelist',
        description: 'Challenge a friend in a 1v1 duel',
        unlocked: duelCount >= 1,
      ),
    ];
  }
}

/// Abstract repository so a future Supabase/Firebase adapter can drop in
/// cleanly without changing the Arena UI.
abstract class ArenaRepository {
  Future<void> init();
  List<ArenaAthlete> get friends;
  List<ArenaDuel> get duels;
  String get myName;
  String get myHandle;
  Set<String> get hypedPostIds;
  List<ArenaFeedPost> buildFeed(
    List<WorkoutSessionWithSets> myWorkouts,
    ArenaAthlete me,
  );
  Future<void> updateProfile({required String name, required String handle});
  Future<void> addFriend(ArenaAthlete friend);
  Future<void> removeFriend(String friendId);
  Future<void> createDuel(ArenaAthlete friend, DuelType type);
  Future<void> deleteDuel(String duelId);
  Future<void> toggleHype(String postId);
  String encodeFriendCard(ArenaAthlete me);
  ArenaAthlete? decodeFriendCard(String raw);
}

class LocalArenaService extends ChangeNotifier implements ArenaRepository {
  LocalArenaService._();
  static final LocalArenaService instance = LocalArenaService._();

  static const _kNameKey = 'arena_my_name';
  static const _kHandleKey = 'arena_my_handle';
  static const _kFriendsKey = 'arena_friends_v1';
  static const _kDuelsKey = 'arena_duels_v1';
  static const _kHypedKey = 'arena_hyped_v1';
  static const _kShowDemoKey = 'arena_show_demo_v1';
  static const _cardPrefix = 'HIT1:';
  static const Set<String> _seedFriendIds = {'marcus', 'elena', 'devon', 'kai'};
  static const Set<String> _seedDuelIds = {'duel_seed_1', 'duel_seed_2'};

  bool _initialized = false;
  bool _showDemoRivals = true;
  String _myName = 'You';
  String _myHandle = '@iron_you';
  List<ArenaAthlete> _friends = [];
  List<ArenaDuel> _duels = [];
  List<ArenaFeedPost> _remotePosts = [];
  Set<String> _hypedPostIds = {};

  @override
  String get myName => _myName;
  @override
  String get myHandle => _myHandle;
  bool get showDemoRivals => _showDemoRivals;

  @override
  List<ArenaAthlete> get friends => List.unmodifiable(
        _showDemoRivals
            ? _friends
            : _friends.where((f) => !_seedFriendIds.contains(f.id)),
      );

  @override
  List<ArenaDuel> get duels => List.unmodifiable(
        _showDemoRivals
            ? _duels
            : _duels.where((d) => !_seedDuelIds.contains(d.id)),
      );

  @override
  Set<String> get hypedPostIds => Set.unmodifiable(_hypedPostIds);

  String inviteUrlFor(ArenaAthlete me) =>
      'https://rootsebastian.github.io/Hitfinity/?add=${Uri.encodeComponent(me.handle)}';

  @override
  Future<void> init() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();
    _myName = prefs.getString(_kNameKey) ?? 'You';
    _myHandle = prefs.getString(_kHandleKey) ?? '@iron_you';

    final friendsRaw = prefs.getString(_kFriendsKey);
    if (friendsRaw != null) {
      final list = jsonDecode(friendsRaw) as List<dynamic>;
      _friends = list
          .map((e) => ArenaAthlete.fromJson(e as Map<String, dynamic>))
          .toList();
    } else {
      _friends = _seedFriends();
      await _saveFriends(prefs);
    }

    final duelsRaw = prefs.getString(_kDuelsKey);
    if (duelsRaw != null) {
      final list = jsonDecode(duelsRaw) as List<dynamic>;
      _duels = list
          .map((e) => ArenaDuel.fromJson(e as Map<String, dynamic>))
          .toList();
    } else {
      _duels = _seedDuels();
      await _saveDuels(prefs);
    }

    _hypedPostIds = (prefs.getStringList(_kHypedKey) ?? const []).toSet();
    _showDemoRivals = prefs.getBool(_kShowDemoKey) ?? true;
    _initialized = true;
    notifyListeners();
  }

  Future<void> setShowDemoRivals(bool show) async {
    _showDemoRivals = show;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kShowDemoKey, show);
    notifyListeners();
  }

  Future<void> mergeRemoteSync({
    required List<ArenaAthlete> remoteFriends,
    required List<ArenaDuel> remoteDuels,
    required List<ArenaFeedPost> remotePosts,
    required Set<String> remoteHypedPostIds,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (remoteFriends.isNotEmpty) {
      for (final rf in remoteFriends) {
        final idx = _friends.indexWhere(
          (f) => f.id == rf.id || f.handle.toLowerCase() == rf.handle.toLowerCase(),
        );
        if (idx >= 0) {
          _friends[idx] = rf;
        } else {
          _friends = [..._friends, rf];
        }
      }
      // Auto-hide demo rivals once a real friend is connected.
      if (!prefs.containsKey(_kShowDemoKey)) {
        _showDemoRivals = false;
        await prefs.setBool(_kShowDemoKey, false);
      }
      await _saveFriends(prefs);
    }

    if (remoteDuels.isNotEmpty) {
      final byId = {for (final d in _duels) d.id: d};
      for (final rd in remoteDuels) {
        byId[rd.id] = rd;
      }
      _duels = byId.values.toList();
      await _saveDuels(prefs);
    }

    _remotePosts = remotePosts;
    _hypedPostIds = {..._hypedPostIds, ...remoteHypedPostIds};
    await prefs.setStringList(_kHypedKey, _hypedPostIds.toList());
    notifyListeners();
  }

  Future<void> resetLocalArena() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kNameKey);
    await prefs.remove(_kHandleKey);
    await prefs.remove(_kFriendsKey);
    await prefs.remove(_kDuelsKey);
    await prefs.remove(_kHypedKey);
    await prefs.remove(_kShowDemoKey);
    _myName = 'You';
    _myHandle = '@iron_you';
    _showDemoRivals = true;
    _friends = _seedFriends();
    _duels = _seedDuels();
    _remotePosts = [];
    _hypedPostIds = {};
    notifyListeners();
  }

  List<ArenaAthlete> _seedFriends() {
    final now = DateTime.now();
    return [
      ArenaAthlete(
        id: 'marcus',
        name: 'Marcus Vance',
        handle: '@marcus_lifts',
        xp: 8420,
        dayStreak: 11,
        weeklyVolumeKg: 18450,
        weeklySessions: 5,
        totalSessions: 48,
        bestSetKg: 135,
        prCount: 7,
        lastWorkoutLabel: 'Bench Press · Incline DB',
        lastActiveAt: now.subtract(const Duration(hours: 3)),
      ),
      ArenaAthlete(
        id: 'elena',
        name: 'Elena Rostova',
        handle: '@elena_pr',
        xp: 6150,
        dayStreak: 9,
        weeklyVolumeKg: 14200,
        weeklySessions: 4,
        totalSessions: 36,
        bestSetKg: 115,
        prCount: 6,
        lastWorkoutLabel: 'Back Squat · RDL',
        lastActiveAt: now.subtract(const Duration(hours: 8)),
      ),
      ArenaAthlete(
        id: 'devon',
        name: 'Devon Brooks',
        handle: '@devon_iron',
        xp: 3780,
        dayStreak: 5,
        weeklyVolumeKg: 9850,
        weeklySessions: 3,
        totalSessions: 24,
        bestSetKg: 110,
        prCount: 4,
        lastWorkoutLabel: 'Deadlift · Barbell Row',
        lastActiveAt: now.subtract(const Duration(days: 1, hours: 2)),
      ),
      ArenaAthlete(
        id: 'kai',
        name: 'Kai Tanaka',
        handle: '@kai_squats',
        xp: 1920,
        dayStreak: 3,
        weeklyVolumeKg: 6400,
        weeklySessions: 2,
        totalSessions: 14,
        bestSetKg: 90,
        prCount: 2,
        lastWorkoutLabel: 'Overhead Press · Dips',
        lastActiveAt: now.subtract(const Duration(days: 2)),
      ),
    ];
  }

  List<ArenaDuel> _seedDuels() {
    final now = DateTime.now();
    return [
      ArenaDuel(
        id: 'duel_seed_1',
        friendId: 'devon',
        friendName: 'Devon Brooks',
        friendHandle: '@devon_iron',
        type: DuelType.volume,
        createdAt: now.subtract(const Duration(days: 2)),
        endsAt: now.add(const Duration(days: 5)),
      ),
      ArenaDuel(
        id: 'duel_seed_2',
        friendId: 'kai',
        friendName: 'Kai Tanaka',
        friendHandle: '@kai_squats',
        type: DuelType.streak,
        createdAt: now.subtract(const Duration(days: 1)),
        endsAt: now.add(const Duration(days: 6)),
      ),
    ];
  }

  Future<void> _saveFriends(SharedPreferences prefs) async {
    await prefs.setString(
      _kFriendsKey,
      jsonEncode(_friends.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _saveDuels(SharedPreferences prefs) async {
    await prefs.setString(
      _kDuelsKey,
      jsonEncode(_duels.map((e) => e.toJson()).toList()),
    );
  }

  @override
  Future<void> updateProfile({
    required String name,
    required String handle,
  }) async {
    final cleanName = name.trim().isEmpty ? 'You' : name.trim();
    var cleanHandle = handle.trim().isEmpty ? '@iron_you' : handle.trim();
    if (!cleanHandle.startsWith('@')) cleanHandle = '@$cleanHandle';
    _myName = cleanName;
    _myHandle = cleanHandle;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kNameKey, _myName);
    await prefs.setString(_kHandleKey, _myHandle);
    notifyListeners();
  }

  @override
  Future<void> addFriend(ArenaAthlete friend) async {
    final idx = _friends.indexWhere(
      (f) =>
          f.id == friend.id ||
          f.handle.toLowerCase() == friend.handle.toLowerCase(),
    );
    if (idx >= 0) {
      _friends[idx] = friend;
    } else {
      _friends = [..._friends, friend];
    }
    final prefs = await SharedPreferences.getInstance();
    if (!_seedFriendIds.contains(friend.id) && !prefs.containsKey(_kShowDemoKey)) {
      _showDemoRivals = false;
      await prefs.setBool(_kShowDemoKey, false);
    }
    await _saveFriends(prefs);
    notifyListeners();
  }

  @override
  Future<void> removeFriend(String friendId) async {
    _friends = _friends.where((f) => f.id != friendId).toList();
    _duels = _duels.where((d) => d.friendId != friendId).toList();
    final prefs = await SharedPreferences.getInstance();
    await _saveFriends(prefs);
    await _saveDuels(prefs);
    notifyListeners();
  }

  @override
  Future<void> createDuel(ArenaAthlete friend, DuelType type) async {
    final now = DateTime.now();
    final duel = ArenaDuel(
      id: 'duel_${now.millisecondsSinceEpoch}',
      friendId: friend.id,
      friendName: friend.name,
      friendHandle: friend.handle,
      type: type,
      createdAt: now,
      endsAt: now.add(const Duration(days: 7)),
    );
    _duels = [duel, ..._duels];
    final prefs = await SharedPreferences.getInstance();
    await _saveDuels(prefs);
    notifyListeners();
  }

  @override
  Future<void> deleteDuel(String duelId) async {
    _duels = _duels.where((d) => d.id != duelId).toList();
    final prefs = await SharedPreferences.getInstance();
    await _saveDuels(prefs);
    notifyListeners();
  }

  @override
  Future<void> toggleHype(String postId) async {
    if (_hypedPostIds.contains(postId)) {
      _hypedPostIds = {..._hypedPostIds}..remove(postId);
    } else {
      _hypedPostIds = {..._hypedPostIds, postId};
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kHypedKey, _hypedPostIds.toList());
    notifyListeners();
  }

  @override
  String encodeFriendCard(ArenaAthlete me) {
    final payload = {
      ...me.toJson(),
      'id': 'card_${me.handle.replaceAll('@', '').toLowerCase()}',
    };
    final b64 = base64UrlEncode(utf8.encode(jsonEncode(payload)));
    return '$_cardPrefix$b64';
  }

  @override
  ArenaAthlete? decodeFriendCard(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith(_cardPrefix)) return null;
    try {
      final b64 = trimmed.substring(_cardPrefix.length);
      final jsonStr = utf8.decode(base64Url.decode(b64));
      final map = jsonDecode(jsonStr) as Map<String, dynamic>;
      return ArenaAthlete.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  double duelValueFor(ArenaAthlete athlete, DuelType type) {
    return switch (type) {
      DuelType.volume => athlete.weeklyVolumeKg,
      DuelType.streak => athlete.dayStreak.toDouble(),
      DuelType.sessions => athlete.weeklySessions.toDouble(),
      DuelType.topSet => athlete.bestSetKg,
    };
  }

  int countWonDuels(ArenaAthlete me) {
    var wins = 0;
    for (final d in _duels) {
      final friend = _friends.where((f) => f.id == d.friendId).firstOrNull;
      if (friend == null) continue;
      final myVal = duelValueFor(me, d.type);
      final friendVal = duelValueFor(friend, d.type);
      if (myVal > friendVal && d.daysLeft == 0) wins++;
    }
    return wins;
  }

  @override
  List<ArenaFeedPost> buildFeed(
    List<WorkoutSessionWithSets> myWorkouts,
    ArenaAthlete me,
  ) {
    final posts = <ArenaFeedPost>[];

    // Add up to 6 recent real workouts from the user.
    final sorted = [...myWorkouts]
      ..sort((a, b) => b.startTime.compareTo(a.startTime));
    for (final w in sorted.take(6)) {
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
      final id = 'my_w_${w.id}';
      final hyped = _hypedPostIds.contains(id);
      posts.add(
        ArenaFeedPost(
          id: id,
          athleteId: me.id,
          athleteName: me.name,
          athleteHandle: me.handle,
          title: title,
          summary: summary,
          volumeKg: vol,
          durationMinutes: math.max(1, w.duration.inMinutes),
          timestamp: w.startTime,
          isPr: topWt >= 100,
          isMe: true,
          hypeCount: hyped ? 1 : 0,
          hypedByMe: hyped,
        ),
      );
    }

    // Add remote cloud workout posts if synced, plus demo friend posts when visible.
    final seenIds = posts.map((p) => p.id).toSet();
    for (final rp in _remotePosts) {
      if (seenIds.add(rp.id)) {
        final hyped = _hypedPostIds.contains(rp.id) || rp.hypedByMe;
        posts.add(
          ArenaFeedPost(
            id: rp.id,
            athleteId: rp.athleteId,
            athleteName: rp.athleteName,
            athleteHandle: rp.athleteHandle,
            title: rp.title,
            summary: rp.summary,
            volumeKg: rp.volumeKg,
            durationMinutes: rp.durationMinutes,
            timestamp: rp.timestamp,
            isPr: rp.isPr,
            isMe: rp.isMe,
            hypeCount: rp.hypeCount +
                (_hypedPostIds.contains(rp.id) && !rp.hypedByMe ? 1 : 0),
            hypedByMe: hyped,
          ),
        );
      }
    }

    for (var i = 0; i < friends.length; i++) {
      final f = friends[i];
      if (_remotePosts.any((rp) => rp.athleteId == f.id)) continue;
      final id = 'friend_post_${f.id}';
      final hyped = _hypedPostIds.contains(id);
      final baseHype = (f.prCount + i) % 5 + 2;
      posts.add(
        ArenaFeedPost(
          id: id,
          athleteId: f.id,
          athleteName: f.name,
          athleteHandle: f.handle,
          title: f.lastWorkoutLabel,
          summary:
              '${f.dayStreak}d streak · Top set ${f.bestSetKg.toStringAsFixed(0)} kg',
          volumeKg: (f.weeklyVolumeKg / math.max(1, f.weeklySessions)),
          durationMinutes: 48 + (i * 7),
          timestamp: f.lastActiveAt ??
              DateTime.now().subtract(Duration(hours: (i + 1) * 5)),
          isPr: f.prCount >= 5,
          isMe: false,
          hypeCount: baseHype + (hyped ? 1 : 0),
          hypedByMe: hyped,
        ),
      );
    }

    posts.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return posts;
  }
}

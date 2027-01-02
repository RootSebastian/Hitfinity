import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../services/arena_service.dart';
import '../services/hit_settings.dart';
import '../services/supabase_arena_service.dart';
import '../theme/app_theme.dart';
import '../theme/aurora_background.dart';
import '../theme/glass_card.dart';
import '../widgets/hit_widgets.dart';
import 'qr_scan_screen.dart';
import 'settings_screen.dart';

class ArenaScreen extends StatefulWidget {
  const ArenaScreen({
    super.key,
    this.workoutsStream,
    this.arenaService,
  });

  final Stream<List<WorkoutSessionWithSets>>? workoutsStream;
  final LocalArenaService? arenaService;

  @override
  State<ArenaScreen> createState() => _ArenaScreenState();
}

class _ArenaScreenState extends State<ArenaScreen> {
  late final LocalArenaService _arena;
  StreamSubscription<List<WorkoutSessionWithSets>>? _workoutSub;
  List<WorkoutSessionWithSets> _workouts = [];

  int _tab = 0; // 0: Ranks, 1: Duels, 2: Feed, 3: Squad
  int _rankMetric = 0; // 0: Volume, 1: Streak, 2: XP, 3: Sessions

  final NumberFormat _fmtInt = NumberFormat('#,##0');

  @override
  void initState() {
    super.initState();
    _arena = widget.arenaService ?? LocalArenaService.instance;
    _arena.addListener(_onArenaChanged);
    _arena.init();

    final stream =
        widget.workoutsStream ?? DatabaseProvider.instance.watchAllWorkouts();
    _workoutSub = stream.listen((rows) {
      if (mounted) {
        setState(() => _workouts = rows);
        if (SupabaseArenaSync.instance.isEnabled) {
          SupabaseArenaSync.instance.syncAll(me: _me, workouts: rows);
        }
      }
    });
  }

  @override
  void dispose() {
    _arena.removeListener(_onArenaChanged);
    _workoutSub?.cancel();
    super.dispose();
  }

  void _onArenaChanged() {
    if (mounted) setState(() {});
  }

  ArenaAthlete get _me {
    final base = ArenaStatsCalculator.computeMe(
      name: _arena.myName,
      handle: _arena.myHandle,
      workouts: _workouts,
    );
    final wins = _arena.countWonDuels(base);
    if (wins == 0) return base;
    return ArenaStatsCalculator.computeMe(
      name: _arena.myName,
      handle: _arena.myHandle,
      workouts: _workouts,
      wonDuels: wins,
    );
  }

  List<ArenaAthlete> get _allAthletes => [_me, ..._arena.friends];

  Color _tierColor(HitPalette pal, ArenaTier tier) {
    return switch (tier) {
      ArenaTier.bronze => const Color(0xFFCD7F32),
      ArenaTier.silver => const Color(0xFFA8B3C2),
      ArenaTier.gold => pal.sun,
      ArenaTier.platinum => pal.mint,
      ArenaTier.diamond => pal.sky,
      ArenaTier.apex => pal.accent,
    };
  }

  String _fmtTonnes(double kg) {
    if (kg >= 1000) return '${(kg / 1000).toStringAsFixed(1)}t';
    return '${kg.toStringAsFixed(0)}kg';
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${math.max(1, diff.inMinutes)}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('d MMM').format(dt);
  }

  void _openSettings() {
    HitHaptics.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final me = _me;

    return Scaffold(
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.spaceLG,
              0,
              AppTheme.spaceLG,
              112,
            ),
            children: [
              ScreenTitle(
                'Arena',
                subtitle: 'SQUAD & DUELS',
                trailing: IconButton(
                  onPressed: _openSettings,
                  icon: Icon(Icons.settings_outlined, color: pal.textMuted),
                  tooltip: 'Settings',
                ),
              ),
              const SizedBox(height: AppTheme.spaceXS),
              _buildHeroRankCard(pal, me),
              const SizedBox(height: AppTheme.spaceMD),
              _buildBadgeStrip(pal, me),
              const SizedBox(height: AppTheme.spaceMD),
              SegmentSwitch(
                options: const ['Ranks', 'Duels', 'Feed', 'Squad'],
                index: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
              const SizedBox(height: AppTheme.spaceMD),
              switch (_tab) {
                0 => _buildRanksTab(pal, me),
                1 => _buildDuelsTab(pal, me),
                2 => _buildFeedTab(pal, me),
                _ => _buildSquadTab(pal, me),
              },
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroRankCard(HitPalette pal, ArenaAthlete me) {
    final tier = me.tier;
    final tierColor = _tierColor(pal, tier);
    final nextLabel = tier == ArenaTier.apex
        ? 'MAX TIER'
        : '${_fmtInt.format(tier.nextXp - me.xp)} XP TO ${ArenaTier.values[tier.index + 1].label.toUpperCase()}';

    return GlassCard(
      accentBarColor: pal.accent,
      glow: me.dayStreak >= 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      me.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: pal.text,
                      ),
                    ),
                    Text(
                      me.handle,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: pal.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: tierColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                  border: Border.all(
                    color: tierColor.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  tier.label.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: tierColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceMD),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                _fmtInt.format(me.xp),
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.0,
                  color: pal.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'XP',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: pal.accentText,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  nextLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: pal.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceXS),
          GradientBar(
            progress: me.tierProgress,
            height: 6,
            colors: [pal.accent, tierColor],
          ),
          const SizedBox(height: AppTheme.spaceMD),
          Row(
            children: [
              Expanded(
                child: _miniMetric(
                  pal,
                  label: 'STREAK',
                  value: '${me.dayStreak}d',
                  color: me.dayStreak > 0 ? pal.coral : pal.textMuted,
                ),
              ),
              Container(width: 1, height: 28, color: pal.hairline),
              Expanded(
                child: _miniMetric(
                  pal,
                  label: 'MULTIPLIER',
                  value: '${me.streakMultiplier}x',
                  color: pal.mint,
                ),
              ),
              Container(width: 1, height: 28, color: pal.hairline),
              Expanded(
                child: _miniMetric(
                  pal,
                  label: '7D VOL',
                  value: _fmtTonnes(me.weeklyVolumeKg),
                  color: pal.sky,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniMetric(
    HitPalette pal, {
    required String label,
    required String value,
    required Color color,
  }) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
            color: pal.textMuted,
          ),
        ),
      ],
    );
  }

  Widget _buildBadgeStrip(HitPalette pal, ArenaAthlete me) {
    final badges = ArenaStatsCalculator.badgesFor(me, _arena.duels.length);
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: badges.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppTheme.spaceXS),
        itemBuilder: (context, i) {
          final b = badges[i];
          return GestureDetector(
            onTap: () {
              HitHaptics.selectionClick();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    b.unlocked
                        ? '${b.title} unlocked — ${b.description}'
                        : '${b.title} (Locked) — ${b.description}',
                  ),
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: b.unlocked
                    ? pal.accent.withValues(alpha: 0.14)
                    : pal.surface,
                borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                border: Border.all(
                  color: b.unlocked
                      ? pal.accent.withValues(alpha: 0.5)
                      : pal.hairline,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    b.unlocked
                        ? Icons.verified_rounded
                        : Icons.lock_outline_rounded,
                    size: 14,
                    color: b.unlocked ? pal.accentText : pal.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    b.title,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: b.unlocked ? pal.text : pal.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Ranks Tab ─────────────────────────────────

  double _metricValue(ArenaAthlete a) => switch (_rankMetric) {
        0 => a.weeklyVolumeKg,
        1 => a.dayStreak.toDouble(),
        2 => a.xp.toDouble(),
        _ => a.weeklySessions.toDouble(),
      };

  String _metricFormatted(ArenaAthlete a) => switch (_rankMetric) {
        0 => _fmtTonnes(a.weeklyVolumeKg),
        1 => '${a.dayStreak}d',
        2 => '${_fmtInt.format(a.xp)} XP',
        _ => '${a.weeklySessions}',
      };

  Widget _buildRanksTab(HitPalette pal, ArenaAthlete me) {
    final sorted = [..._allAthletes]
      ..sort((a, b) => _metricValue(b).compareTo(_metricValue(a)));
    final leaderVal = sorted.isEmpty ? 0.0 : _metricValue(sorted.first);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentSwitch(
          options: const ['Volume', 'Streak', 'XP', 'Sessions'],
          index: _rankMetric,
          onChanged: (i) => setState(() => _rankMetric = i),
        ),
        const SizedBox(height: AppTheme.spaceMD),
        if (sorted.length >= 3) ...[
          _buildPodium(pal, sorted.take(3).toList()),
          const SizedBox(height: AppTheme.spaceMD),
        ],
        for (var i = 0; i < sorted.length; i++) ...[
          if (i > 0) const SizedBox(height: AppTheme.spaceXS),
          _buildRankRow(pal, sorted[i], i + 1, leaderVal),
        ],
      ],
    );
  }

  Widget _buildPodium(HitPalette pal, List<ArenaAthlete> top3) {
    return Row(
      children: [
        for (var i = 0; i < top3.length; i++) ...[
          if (i > 0) const SizedBox(width: AppTheme.spaceXS),
          Expanded(
            child: GlassCard(
              padding: const EdgeInsets.all(AppTheme.spaceMD),
              accentBarColor: i == 0
                  ? pal.sun
                  : (top3[i].isMe ? pal.accent : null),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '#${i + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: i == 0 ? pal.sun : pal.textMuted,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          top3[i].tier.label.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: _tierColor(pal, top3[i].tier),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    top3[i].isMe ? 'You' : top3[i].name.split(' ').first,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: pal.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _metricFormatted(top3[i]),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: top3[i].isMe ? pal.accentText : pal.text,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRankRow(
    HitPalette pal,
    ArenaAthlete athlete,
    int rank,
    double leaderVal,
  ) {
    final val = _metricValue(athlete);
    final ratio = leaderVal > 0 ? (val / leaderVal).clamp(0.0, 1.0) : 0.0;
    final tierColor = _tierColor(pal, athlete.tier);

    return GlassCard(
      onTap: athlete.isMe ? null : () => _showChallengeSheet(preselected: athlete),
      accentBarColor: athlete.isMe ? pal.accent : null,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spaceMD,
        vertical: 12,
      ),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 26,
                child: Text(
                  '$rank',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: rank == 1
                        ? pal.sun
                        : (athlete.isMe ? pal.accentText : pal.textMuted),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            athlete.isMe ? '${athlete.name} (You)' : athlete.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: pal.text,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: tierColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            athlete.tier.label.toUpperCase(),
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: tierColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${athlete.handle} · ${athlete.dayStreak}d streak · ${athlete.lastWorkoutLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: pal.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _metricFormatted(athlete),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: athlete.isMe ? pal.accentText : pal.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          GradientBar(
            progress: ratio,
            height: 4,
            colors: athlete.isMe
                ? [pal.accent, pal.mint]
                : [tierColor.withValues(alpha: 0.85), tierColor.withValues(alpha: 0.35)],
          ),
        ],
      ),
    );
  }

  // ── Duels Tab ─────────────────────────────────

  Widget _buildDuelsTab(HitPalette pal, ArenaAthlete me) {
    final duels = _arena.duels;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${duels.length} ACTIVE ${duels.length == 1 ? 'DUEL' : 'DUELS'}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: pal.textMuted,
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: _arena.friends.isEmpty
                  ? null
                  : () => _showChallengeSheet(),
              icon: const Icon(Icons.flash_on_rounded, size: 17),
              label: const Text('New duel'),
            ),
          ],
        ),
        const SizedBox(height: AppTheme.spaceMD),
        if (duels.isEmpty)
          GlassCard(
            child: Column(
              children: [
                Icon(Icons.sports_mma_outlined, size: 28, color: pal.textMuted),
                const SizedBox(height: 8),
                Text(
                  'No active 1v1 duels yet',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: pal.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Challenge a friend in volume, streak survival, or top set.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: pal.textMuted),
                ),
              ],
            ),
          )
        else
          for (var i = 0; i < duels.length; i++) ...[
            if (i > 0) const SizedBox(height: AppTheme.spaceMD),
            _buildDuelCard(pal, me, duels[i]),
          ],
      ],
    );
  }

  Widget _buildDuelCard(HitPalette pal, ArenaAthlete me, ArenaDuel duel) {
    final friend = _arena.friends
        .where((f) => f.id == duel.friendId)
        .firstOrNull;
    final myVal = _arena.duelValueFor(me, duel.type);
    final friendVal =
        friend == null ? 0.0 : _arena.duelValueFor(friend, duel.type);
    final maxVal = math.max(1.0, math.max(myVal, friendVal));
    final winning = myVal >= friendVal;

    String fmtVal(double v) => switch (duel.type) {
          DuelType.volume => _fmtTonnes(v),
          DuelType.streak => '${v.toStringAsFixed(0)}d',
          DuelType.sessions => v.toStringAsFixed(0),
          DuelType.topSet => '${v.toStringAsFixed(0)} kg',
        };

    return GlassCard(
      accentBarColor: winning ? pal.mint : pal.coral,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (winning ? pal.mint : pal.coral)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  winning ? 'LEADING' : 'TRAILING',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: winning ? pal.mint : pal.coral,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  duel.type.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: pal.text,
                  ),
                ),
              ),
              Text(
                '${duel.daysLeft}d left',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: pal.textMuted,
                ),
              ),
              const SizedBox(width: 4),
              GestureDetector(
                onTap: () {
                  HitHaptics.selectionClick();
                  _arena.deleteDuel(duel.id);
                  if (SupabaseArenaSync.instance.isEnabled) {
                    SupabaseArenaSync.instance.deleteDuel(duel.id);
                  }
                },
                child: Icon(Icons.close_rounded, size: 16, color: pal.textMuted),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceMD),
          _duelBarRow(
            pal,
            label: '${me.name} (You)',
            valueText: fmtVal(myVal),
            progress: myVal / maxVal,
            color: pal.accent,
          ),
          const SizedBox(height: 10),
          _duelBarRow(
            pal,
            label: duel.friendName,
            valueText: fmtVal(friendVal),
            progress: friendVal / maxVal,
            color: pal.sky,
          ),
        ],
      ),
    );
  }

  Widget _duelBarRow(
    HitPalette pal, {
    required String label,
    required String valueText,
    required double progress,
    required Color color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: pal.text,
                ),
              ),
            ),
            Text(
              valueText,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        GradientBar(
          progress: progress.clamp(0.0, 1.0),
          height: 6,
          colors: [color, color.withValues(alpha: 0.45)],
        ),
      ],
    );
  }

  // ── Feed Tab ──────────────────────────────────

  Widget _buildFeedTab(HitPalette pal, ArenaAthlete me) {
    final posts = _arena.buildFeed(_workouts, me);
    if (posts.isEmpty) {
      return GlassCard(
        child: Text(
          'Log a workout or add friends to see live gym activity here.',
          style: TextStyle(fontSize: 13, color: pal.textMuted),
        ),
      );
    }

    return Column(
      children: [
        for (var i = 0; i < posts.length; i++) ...[
          if (i > 0) const SizedBox(height: AppTheme.spaceSM),
          _buildFeedCard(pal, posts[i]),
        ],
      ],
    );
  }

  Widget _buildFeedCard(HitPalette pal, ArenaFeedPost post) {
    return GlassCard(
      accentBarColor: post.isMe ? pal.accent : (post.isPr ? pal.sun : null),
      padding: const EdgeInsets.all(AppTheme.spaceMD),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            post.isMe ? '${post.athleteName} (You)' : post.athleteName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: pal.text,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          post.athleteHandle,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: pal.textMuted,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      _timeAgo(post.timestamp),
                      style: TextStyle(fontSize: 10.5, color: pal.textMuted),
                    ),
                  ],
                ),
              ),
              if (post.isPr)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: pal.sun.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    'PR FLEX',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                      color: pal.sun,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            post.title,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: pal.text,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            post.summary,
            style: TextStyle(fontSize: 12.5, color: pal.textMuted),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _feedPill(pal, '${_fmtTonnes(post.volumeKg)} vol', pal.sky),
              const SizedBox(width: 6),
              _feedPill(pal, '${post.durationMinutes}m', pal.mint),
              const Spacer(),
              GestureDetector(
                onTap: () {
                  HitHaptics.selectionClick();
                  final nextHyped = !post.hypedByMe;
                  _arena.toggleHype(post.id);
                  if (SupabaseArenaSync.instance.isEnabled) {
                    SupabaseArenaSync.instance.toggleHype(post.id, nextHyped);
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: post.hypedByMe
                        ? pal.coral.withValues(alpha: 0.16)
                        : pal.surfaceAlt,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: post.hypedByMe
                          ? pal.coral.withValues(alpha: 0.5)
                          : pal.hairline,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.local_fire_department_rounded,
                        size: 14,
                        color: post.hypedByMe ? pal.coral : pal.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${post.hypeCount}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: post.hypedByMe ? pal.coral : pal.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _feedPill(HitPalette pal, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  // ── Squad Tab ─────────────────────────────────

  Widget _buildSquadTab(HitPalette pal, ArenaAthlete me) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildAthleteStatCard(
          pal,
          me,
          eyebrow: SupabaseArenaSync.instance.isEnabled
              ? 'YOUR ARENA CARD · CLOUD SYNCED'
              : 'YOUR ARENA CARD · LOCAL',
          onEdit: _showEditProfileDialog,
          footer: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _showInviteQrSheet(me),
                      icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                      label: const Text('Invite QR'),
                    ),
                  ),
                  const SizedBox(width: AppTheme.spaceSM),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _openQrScanner,
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                      label: const Text('Scan QR'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTheme.spaceSM),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _showAddFriendDialog,
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                  label: const Text('Add friend'),
                ),
              ),
              if (SupabaseArenaSync.instance.isEnabled) ...[
                const SizedBox(height: AppTheme.spaceXS),
                OutlinedButton.icon(
                  onPressed: () => SupabaseArenaSync.instance
                      .syncAll(me: me, workouts: _workouts),
                  icon: const Icon(Icons.cloud_sync_rounded, size: 17),
                  label: const Text('Sync with Supabase'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppTheme.spaceMD),
        GlassCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spaceMD,
            vertical: 8,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Demo squad rivals',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: pal.text,
                      ),
                    ),
                    Text(
                      'Auto-hides once you add real gym friends',
                      style: TextStyle(fontSize: 11.5, color: pal.textMuted),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: _arena.showDemoRivals,
                onChanged: (v) {
                  HitHaptics.selectionClick();
                  _arena.setShowDemoRivals(v);
                },
              ),
            ],
          ),
        ),
        if (SupabaseArenaSync.instance.isEnabled &&
            (SupabaseArenaSync.instance.incomingRequests.isNotEmpty ||
                SupabaseArenaSync.instance.outgoingRequests.isNotEmpty)) ...[
          const SectionHeader('FRIEND REQUESTS'),
          for (final req in SupabaseArenaSync.instance.incomingRequests) ...[
            GlassCard(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceMD,
                vertical: AppTheme.spaceSM,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          req.name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: pal.text,
                          ),
                        ),
                        Text(
                          '${req.handle} wants to join your squad',
                          style: TextStyle(fontSize: 11.5, color: pal.textMuted),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      HitHaptics.selectionClick();
                      SupabaseArenaSync.instance.declineOrRemoveFriend(req.id);
                    },
                    child: const Text('Decline'),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    onPressed: () {
                      HitHaptics.selectionClick();
                      SupabaseArenaSync.instance.acceptFriendRequest(req.id);
                    },
                    child: const Text('Accept'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppTheme.spaceSM),
          ],
          for (final req in SupabaseArenaSync.instance.outgoingRequests) ...[
            GlassCard(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceMD,
                vertical: AppTheme.spaceSM,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          req.name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: pal.text,
                          ),
                        ),
                        Text(
                          '${req.handle} · Pending acceptance',
                          style: TextStyle(fontSize: 11.5, color: pal.textMuted),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      HitHaptics.selectionClick();
                      SupabaseArenaSync.instance.declineOrRemoveFriend(req.id);
                    },
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppTheme.spaceSM),
          ],
        ],
        const SectionHeader('SQUAD ROSTER'),
        if (_arena.friends.isEmpty)
          GlassCard(
            child: Text(
              'No friends in your squad yet. Tap Add friend above to start competing.',
              style: TextStyle(fontSize: 13, color: pal.textMuted),
            ),
          )
        else
          for (var i = 0; i < _arena.friends.length; i++) ...[
            if (i > 0) const SizedBox(height: AppTheme.spaceSM),
            _buildFriendCard(pal, _arena.friends[i]),
          ],
      ],
    );
  }

  Widget _buildAthleteStatCard(
    HitPalette pal,
    ArenaAthlete athlete, {
    required String eyebrow,
    VoidCallback? onEdit,
    Widget? footer,
  }) {
    final tierColor = _tierColor(pal, athlete.tier);

    return GlassCard(
      accentBarColor: athlete.isMe ? pal.accent : tierColor,
      padding: const EdgeInsets.all(AppTheme.spaceLG),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      eyebrow,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.3,
                        color: pal.textMuted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${athlete.name} · ${athlete.handle}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: pal.text,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: tierColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                  border: Border.all(color: tierColor.withValues(alpha: 0.45)),
                ),
                child: Text(
                  athlete.tier.label.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: tierColor,
                  ),
                ),
              ),
              if (onEdit != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  onPressed: onEdit,
                  icon: Icon(Icons.edit_outlined, size: 17, color: pal.textMuted),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Edit profile',
                ),
              ],
            ],
          ),
          const SizedBox(height: AppTheme.spaceMD),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                _fmtInt.format(athlete.xp),
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                  color: pal.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 5),
              Text(
                'XP',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: pal.accentText,
                ),
              ),
              const Spacer(),
              Text(
                'LAST: ${athlete.lastWorkoutLabel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: pal.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          GradientBar(
            progress: athlete.tierProgress,
            height: 5,
            colors: [tierColor, pal.accent],
          ),
          const SizedBox(height: AppTheme.spaceMD),
          Row(
            children: [
              Expanded(
                child: _miniMetric(
                  pal,
                  label: 'STREAK',
                  value: '${athlete.dayStreak}d',
                  color: athlete.dayStreak > 0 ? pal.coral : pal.textMuted,
                ),
              ),
              Container(width: 1, height: 26, color: pal.hairline),
              Expanded(
                child: _miniMetric(
                  pal,
                  label: '7D VOL',
                  value: _fmtTonnes(athlete.weeklyVolumeKg),
                  color: pal.sky,
                ),
              ),
              Container(width: 1, height: 26, color: pal.hairline),
              Expanded(
                child: _miniMetric(
                  pal,
                  label: 'SESSIONS',
                  value: '${athlete.weeklySessions}/wk',
                  color: pal.mint,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceSM),
          Divider(height: 1, color: pal.hairline),
          const SizedBox(height: AppTheme.spaceSM),
          Row(
            children: [
              Expanded(
                child: _miniMetric(
                  pal,
                  label: 'TOP SET',
                  value: '${athlete.bestSetKg.toStringAsFixed(0)} kg',
                  color: pal.text,
                ),
              ),
              Container(width: 1, height: 26, color: pal.hairline),
              Expanded(
                child: _miniMetric(
                  pal,
                  label: 'PRs',
                  value: '${athlete.prCount}',
                  color: pal.sun,
                ),
              ),
              Container(width: 1, height: 26, color: pal.hairline),
              Expanded(
                child: _miniMetric(
                  pal,
                  label: 'MULTIPLIER',
                  value: '${athlete.streakMultiplier}x',
                  color: pal.accentText,
                ),
              ),
            ],
          ),
          if (footer != null) ...[
            const SizedBox(height: AppTheme.spaceMD),
            footer,
          ],
        ],
      ),
    );
  }

  Widget _buildFriendCard(HitPalette pal, ArenaAthlete friend) {
    final tierColor = _tierColor(pal, friend.tier);
    return GlassCard(
      onTap: () => _showFriendCardSheet(friend),
      accentBarColor: tierColor,
      padding: const EdgeInsets.all(AppTheme.spaceMD),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            friend.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: pal.text,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: tierColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            friend.tier.label.toUpperCase(),
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: tierColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${friend.handle} · ${friend.lastWorkoutLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: pal.textMuted),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => _showChallengeSheet(preselected: friend),
                child: const Text('Duel'),
              ),
              IconButton(
                onPressed: () {
                  HitHaptics.selectionClick();
                  _arena.removeFriend(friend.id);
                  if (SupabaseArenaSync.instance.isEnabled) {
                    SupabaseArenaSync.instance.declineOrRemoveFriend(friend.id);
                  }
                },
                icon: Icon(Icons.close_rounded, size: 17, color: pal.textMuted),
                visualDensity: VisualDensity.compact,
                tooltip: 'Remove friend',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _feedPill(pal, '${_fmtInt.format(friend.xp)} XP', tierColor),
              const SizedBox(width: 6),
              _feedPill(pal, '${friend.dayStreak}d streak', pal.coral),
              const SizedBox(width: 6),
              _feedPill(pal, _fmtTonnes(friend.weeklyVolumeKg), pal.sky),
              const SizedBox(width: 6),
              _feedPill(pal, '${friend.bestSetKg.toStringAsFixed(0)}kg max', pal.mint),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showFriendCardSheet(ArenaAthlete friend) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final pal = AppTheme.paletteOf(ctx);
        return Padding(
          padding: const EdgeInsets.all(AppTheme.spaceLG),
          child: SafeArea(
            top: false,
            child: _buildAthleteStatCard(
              pal,
              friend,
              eyebrow: 'FRIEND ARENA CARD',
              footer: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showChallengeSheet(preselected: friend);
                      },
                      icon: const Icon(Icons.flash_on_rounded, size: 17),
                      label: const Text('Challenge to 1v1'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ── Dialogs & Sheets ──────────────────────────

  Future<void> _openQrScanner() async {
    final addedHandle = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const QrScanScreen(),
      ),
    );
    if (!mounted || addedHandle == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added $addedHandle to your squad')),
    );
  }

  Future<void> _showInviteQrSheet(ArenaAthlete me) async {
    HitHaptics.selectionClick();
    final url = _arena.inviteUrlFor(me);
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final pal = AppTheme.paletteOf(ctx);
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spaceLG,
            vertical: AppTheme.spaceLG,
          ),
          child: SingleChildScrollView(
            child: GlassCard(
              accentBarColor: pal.accent,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 32),
                      Expanded(
                        child: Text(
                          'SQUAD INVITE',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.4,
                            color: pal.textMuted,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: pal.textMuted,
                        ),
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${me.name} · ${me.handle}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: pal.text,
                    ),
                  ),
                  const SizedBox(height: AppTheme.spaceMD),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppTheme.radiusLG),
                    ),
                    child: QrImageView(
                      data: url,
                      version: QrVersions.auto,
                      size: 180,
                      backgroundColor: Colors.white,
                    ),
                  ),
                  const SizedBox(height: AppTheme.spaceMD),
                  SelectableText(
                    url,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, color: pal.textMuted),
                  ),
                  const SizedBox(height: AppTheme.spaceMD),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: url));
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text('Invite link copied!'),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.copy_rounded, size: 17),
                          label: const Text('Copy link'),
                        ),
                      ),
                      const SizedBox(width: AppTheme.spaceSM),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            SharePlus.instance.share(
                              ShareParams(
                                text:
                                    'Join my Hitfinity Arena squad (${me.handle}): $url',
                              ),
                            );
                          },
                          icon: const Icon(Icons.ios_share_rounded, size: 17),
                          label: const Text('Share'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showEditProfileDialog() async {
    final nameCtrl = TextEditingController(text: _arena.myName);
    final handleCtrl = TextEditingController(text: _arena.myHandle);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Arena Profile'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Display name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: handleCtrl,
              decoration: const InputDecoration(labelText: 'Gym handle'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              await _arena.updateProfile(
                name: nameCtrl.text,
                handle: handleCtrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddFriendDialog() async {
    final nameCtrl = TextEditingController();
    final handleCtrl = TextEditingController();
    String? errorText;
    var submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Friend to Squad'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: handleCtrl,
                decoration: const InputDecoration(labelText: '@handle'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: SupabaseArenaSync.instance.isEnabled
                      ? 'Friend name (optional)'
                      : 'Friend name',
                ),
              ),
              if (errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  errorText!,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Theme.of(ctx).colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      var handle = handleCtrl.text.trim();
                      if (handle.isEmpty && name.isEmpty) {
                        setDialogState(
                          () => errorText = 'Enter a @handle to add a friend.',
                        );
                        return;
                      }
                      if (handle.isEmpty) {
                        handle = '@${name.toLowerCase().replaceAll(' ', '_')}';
                      } else if (!handle.startsWith('@')) {
                        handle = '@$handle';
                      }

                      if (SupabaseArenaSync.instance.isEnabled) {
                        final messenger = ScaffoldMessenger.of(context);
                        setDialogState(() {
                          submitting = true;
                          errorText = null;
                        });
                        final linked = await SupabaseArenaSync.instance
                            .addFriendByHandle(handle);
                        if (!ctx.mounted) return;
                        if (linked) {
                          Navigator.pop(ctx);
                          messenger.showSnackBar(
                            SnackBar(content: Text('Added $handle to your squad')),
                          );
                        } else {
                          setDialogState(() {
                            submitting = false;
                            errorText = 'Handle $handle does not exist.';
                          });
                        }
                        return;
                      }

                      await _arena.addFriend(
                        ArenaAthlete(
                          id: 'friend_${DateTime.now().millisecondsSinceEpoch}',
                          name: name.isEmpty
                              ? handle.replaceFirst('@', '')
                              : name,
                          handle: handle,
                          xp: 500,
                          dayStreak: 1,
                          weeklyVolumeKg: 2500,
                          weeklySessions: 1,
                          totalSessions: 1,
                          bestSetKg: 60,
                          prCount: 0,
                          lastWorkoutLabel: 'Joined squad',
                          lastActiveAt: DateTime.now(),
                        ),
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
              child: submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showChallengeSheet({ArenaAthlete? preselected}) async {
    if (_arena.friends.isEmpty) return;
    ArenaAthlete selectedFriend = preselected ?? _arena.friends.first;
    DuelType selectedType = DuelType.volume;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final pal = AppTheme.paletteOf(ctx);
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: const EdgeInsets.all(AppTheme.spaceLG),
              child: GlassCard(
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'START 1v1 DUEL',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                          color: pal.textMuted,
                        ),
                      ),
                      const SizedBox(height: AppTheme.spaceSM),
                      DropdownButtonFormField<ArenaAthlete>(
                        initialValue: selectedFriend,
                        items: [
                          for (final f in _arena.friends)
                            DropdownMenuItem(
                              value: f,
                              child: Text('${f.name} (${f.handle})'),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setSheetState(() => selectedFriend = v);
                          }
                        },
                        decoration: const InputDecoration(labelText: 'Opponent'),
                      ),
                      const SizedBox(height: AppTheme.spaceMD),
                      for (final t in DuelType.values)
                        GestureDetector(
                          onTap: () => setSheetState(() => selectedType = t),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: selectedType == t
                                  ? pal.accent.withValues(alpha: 0.12)
                                  : pal.surfaceAlt,
                              borderRadius:
                                  BorderRadius.circular(AppTheme.radiusMD),
                              border: Border.all(
                                color: selectedType == t
                                    ? pal.accent.withValues(alpha: 0.55)
                                    : pal.hairline,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  selectedType == t
                                      ? Icons.radio_button_checked_rounded
                                      : Icons.radio_button_off_rounded,
                                  size: 18,
                                  color: selectedType == t
                                      ? pal.accentText
                                      : pal.textMuted,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t.title,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: pal.text,
                                        ),
                                      ),
                                      Text(
                                        t.subtitle,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: pal.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: AppTheme.spaceMD),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () async {
                            await _arena.createDuel(selectedFriend, selectedType);
                            if (SupabaseArenaSync.instance.isEnabled &&
                                _arena.duels.isNotEmpty) {
                              await SupabaseArenaSync.instance
                                  .pushDuel(_arena.duels.first);
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) setState(() => _tab = 1);
                          },
                          child: const Text('Launch 7-day duel'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

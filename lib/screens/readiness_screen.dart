import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';

import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../data/exercise_catalog.dart';
import '../theme/app_theme.dart';
import '../theme/glass_card.dart';
import '../widgets/hit_widgets.dart';
import '../services/hit_settings.dart';
import 'settings_screen.dart';

/// Recovery dashboard — the fitness-fatigue "form" score plus a
/// per-muscle freshness map. Everything is pure arithmetic on
/// workouts that already sit in the database; nothing is guessed,
/// nothing leaves the device.
///
/// The shell no longer gives this screen its own navbar tab: it is
/// embedded inside the Train screen ([embedded] mode) so the navbar
/// keeps its original five slots. Standalone mode (the default)
/// keeps the full page with its own greeting header for pushes from
/// deep links or future entry points.
class ReadinessScreen extends StatefulWidget {
  const ReadinessScreen({
    super.key,
    this.embedded = false,
    this.workoutsStream,
    this.weightsStream,
  });

  /// Renders just the dashboard sections — no Scaffold, no
  /// GreetingHeader — so it can be dropped into another screen's
  /// scroll view (the Train tab).
  final bool embedded;

  /// Optional stream overrides for widget tests.
  final Stream<List<WorkoutSessionWithSets>>? workoutsStream;
  final Stream<List<BodyWeightRow>>? weightsStream;

  @override
  State<ReadinessScreen> createState() => _ReadinessScreenState();
}

class _ReadinessScreenState extends State<ReadinessScreen> {
  List<WorkoutSessionWithSets> _workouts = [];
  List<BodyWeightRow> _weights = [];
  final _subs = <StreamSubscription<dynamic>>[];

  bool _sideFront = true;
  final Set<String> _focus = {};

  List<double> _cachedFitness30 = const [];
  List<double> _cachedFatigue30 = const [];
  double _cachedLoad7d = 0;
  double _cachedLoad28d = 0;
  int _cachedSessions7d = 0;
  Map<String, _MuscleStat> _cachedMuscleStats = const {};

  static const int _windowDays = 42;
  static const int _chartDays = 30;
  static const double _tauFitness = 21;
  static const double _tauFatigue = 7;

  final NumberFormat _fmtInt = NumberFormat('#,##0');
  final DateFormat _fmtDate = DateFormat('d MMM');

  @override
  void initState() {
    super.initState();
    _recomputeMetrics();

    _listen(
        widget.workoutsStream ?? DatabaseProvider.instance.watchAllWorkouts(),
        (List<WorkoutSessionWithSets> d) => _workouts = d);
    _listen(
        widget.weightsStream ?? DatabaseProvider.instance.watchBodyWeights(),
        (List<BodyWeightRow> d) => _weights = d);
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  void _listen<T>(Stream<T> stream, void Function(T) fn) {
    _subs.add(stream.listen((d) {
      if (!mounted) return;
      setState(() {
        fn(d);
        _recomputeMetrics();
      });
    }));
  }

  void _recomputeMetrics() {
    final byDay = _dailyLoad();
    final today = _todayStart;
    final series = <double>[];
    for (var i = 0; i < _windowDays; i++) {
      final d = today.subtract(Duration(days: _windowDays - 1 - i));
      series.add(byDay[d.year * 10000 + d.month * 100 + d.day] ?? 0);
    }
    _cachedFitness30 =
        _emaSeries(series, _tauFitness).skip(_windowDays - _chartDays).toList();
    _cachedFatigue30 =
        _emaSeries(series, _tauFatigue).skip(_windowDays - _chartDays).toList();

    double sumDays(int days) {
      var t = 0.0;
      for (var i = 0; i < days; i++) {
        final d = today.subtract(Duration(days: days - 1 - i));
        t += byDay[d.year * 10000 + d.month * 100 + d.day] ?? 0;
      }
      return t;
    }

    _cachedLoad7d = sumDays(7);
    _cachedLoad28d = sumDays(28);
    final weekAgo = today.subtract(const Duration(days: 7));
    _cachedSessions7d =
        _workouts.where((w) => !w.startTime.isBefore(weekAgo)).length;
    _cachedMuscleStats = _computeMuscleStats();
  }

  static DateTime get _todayStart {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  DateTime get _chartStart => _todayStart
      .subtract(const Duration(days: _chartDays - 1));

  double get _bodyweight =>
      _weights.isNotEmpty ? _weights.first.weightKg : 60;

  // ──────────────────────────────────────────────
  // Fitness-fatigue model
  // ──────────────────────────────────────────────

  /// kg-tonnage per calendar day. Bodyweight moves (no weight
  /// logged) are credited at ~45% of body weight per rep so
  /// calisthenics still produces load.
  Map<int, double> _dailyLoad() {
    final byDay = <int, double>{};
    for (final w in _workouts) {
      final t = w.startTime;
      final key = t.year * 10000 + t.month * 100 + t.day;
      var dayLoad = byDay[key] ?? 0;
      for (final s in w.sets) {
        final wt = s.setLog.weightKg;
        final reps = s.setLog.reps;
        dayLoad +=
            ((wt != null && wt > 0) ? wt : _bodyweight * 0.45) * reps;
      }
      byDay[key] = dayLoad;
    }
    return byDay;
  }

  List<double> _emaSeries(List<double> x, double tau) {
    final a = 1 - math.exp(-1 / tau);
    var e = 0.0;
    var started = false;
    final out = <double>[];
    for (final v in x) {
      if (!started) {
        if (v > 0) {
          e = v;
          started = true;
        }
      } else {
        e += a * (v - e);
      }
      out.add(e);
    }
    return out;
  }

  List<double> _fitnessTail(int n) =>
      _cachedFitness30.skip(_cachedFitness30.length - n).toList();
  List<double> _fatigueTail(int n) =>
      _cachedFatigue30.skip(_cachedFatigue30.length - n).toList();

  double get _fitness => _cachedFitness30.isEmpty ? 0 : _cachedFitness30.last;
  double get _fatigue => _cachedFatigue30.isEmpty ? 0 : _cachedFatigue30.last;
  double get _form => _fitness - _fatigue;

  double get _load7d => _cachedLoad7d;
  double get _load28d => _cachedLoad28d;

  int get _sessions7d => _cachedSessions7d;

  bool get _hasData => _workouts.isNotEmpty;

  /// 0–100 readiness, as of this morning. 50 is neutral; ~75+
  /// means super-compensated (peaking); below ~25 means fatigue
  /// is clearly winning.
  double? get _readiness {
    if (!_hasData || _fitness <= 1) return null;
    final ratio = _form / _fitness;
    return (50 + 110 * ratio).clamp(0.0, 100.0);
  }

  ({String word, Color color, String blurb, String sub}) get _verdict {
    final s = _readiness;
    if (s == null) {
      return (
        word: 'CALIBRATING',
        color: AppTheme.textMuted,
        blurb: 'Log a workout to unlock your form score.',
        sub: 'FORM —',
      );
    }
    if (s >= 75) {
      return (
        word: 'PRIME',
        color: AppTheme.mint,
        blurb: 'Form is peaking — today belongs to top sets and PR attempts.',
        sub: 'FORM ${_form < 0 ? '' : '+'}${_t(_form)}',
      );
    }
    if (s >= 55) {
      return (
        word: 'READY',
        color: AppTheme.lime,
        blurb: 'Green light — train as planned and push the last set.',
        sub: 'FORM ${_form < 0 ? '' : '+'}${_t(_form)}',
      );
    }
    if (s >= 40) {
      return (
        word: 'STEADY',
        color: AppTheme.sun,
        blurb: 'Loaded but able — keep volume, autoregulate the final sets.',
        sub: 'FORM ${_form < 0 ? '' : '+'}${_t(_form)}',
      );
    }
    if (s >= 25) {
      return (
        word: 'BACK OFF',
        color: AppTheme.coral,
        blurb: 'Fatigue is winning — cut volume 30–40%, keep intensity.',
        sub: 'FORM ${_t(_form)}',
      );
    }
    return (
      word: 'RECOVER',
      color: AppTheme.coral,
      blurb: 'Take the rest — a long walk still counts as active recovery.',
      sub: 'FORM ${_t(_form)}',
    );
  }

  String _t(double kg) =>
      '${kg < 0 ? '-' : ''}${(kg / 1000).abs().toStringAsFixed(1)}t';

  String get _headerLine {
    final v = _verdict;
    return '${v.word} — ${v.blurb}';
  }

  // ──────────────────────────────────────────────
  // Per-muscle stats
  // ──────────────────────────────────────────────

  Map<String, _MuscleStat> get _muscleStats => _cachedMuscleStats;

  Map<String, _MuscleStat> _computeMuscleStats() {
    final now = _todayStart;
    final weekAgo = now.subtract(const Duration(days: 7));
    final stats = {
      for (final g in ExerciseCatalog.muscleGroups) g: _MuscleStat(g),
    };

    for (final w in _workouts) {
      final day = DateTime(w.startTime.year, w.startTime.month,
          w.startTime.day);
      for (final s in w.sets) {
        final g = s.exercise.muscleGroup;
        final st = stats.putIfAbsent(g, () => _MuscleStat(g));
        if (st.lastTrained == null || day.isAfter(st.lastTrained!)) {
          st.lastTrained = day;
        }
        if (!day.isBefore(weekAgo)) {
          final wt = s.setLog.weightKg;
          final reps = s.setLog.reps;
          st.weekVol +=
              ((wt != null && wt > 0) ? wt : _bodyweight * 0.45) * reps;
          st.sets7d++;
        }
      }
    }

    for (final st in stats.values) {
      st.daysSince = st.lastTrained == null
          ? _MuscleStat.never
          : now.difference(st.lastTrained!).inDays;
    }
    return stats;
  }

  double _maxWeekVol(Map<String, _MuscleStat> stats) {
    var m = 0.0;
    for (final st in stats.values) {
      if (st.weekVol > m) m = st.weekVol;
    }
    return m;
  }

  /// hot: hammered within 48h at high weekly share.
  /// ripe: rested enough to hit again (3–6d).
  /// stale: 7+ days untouched.
  String _stateOf(_MuscleStat st, double maxVol) {
    if (st.daysSince == _MuscleStat.never) return 'untrained';
    final share = maxVol > 0 ? st.weekVol / maxVol : 0.0;
    if (st.daysSince <= 2 && share > 0.45) return 'hot';
    if (st.daysSince <= 6) return 'ripe';
    return 'stale';
  }

  Color _muscleColor(HitPalette pal, _MuscleStat st, double maxVol) {
    final state = _stateOf(st, maxVol);
    switch (state) {
      case 'hot':
        return pal.coral;
      case 'ripe':
        final share = maxVol > 0 ? st.weekVol / maxVol : 0.0;
        return Color.lerp(pal.accent, pal.mint, share)!;
      case 'stale':
        return Color.lerp(pal.sky, pal.surfaceAlt, 0.45)!;
      default:
        return pal.track;
    }
  }

  // ──────────────────────────────────────────────
  // Build
  // ──────────────────────────────────────────────

  void _openSettings() {
    HitHaptics.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _dashboardSections(theme),
      );
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            GreetingHeader(
              subtitle: _headerLine,
              onSettingsTap: _openSettings,
            ),
            const SizedBox(height: AppTheme.spaceMD),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                    AppTheme.spaceLG, 0, AppTheme.spaceLG, 96),
                children: _dashboardSections(theme),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The dashboard pieces, shared by the standalone page and the
  /// embedded Train-tab layout. Ordering mirrors the original
  /// recovery page: dial, load tiles, fatigue curve, muscle map,
  /// coaching call, model math.
  List<Widget> _dashboardSections(ThemeData theme) {
    final pal = AppTheme.paletteOf(context);
    return [
      _buildDialCard(theme),
      const SizedBox(height: AppTheme.spaceMD),
      _buildLoadTiles(theme),
      const SectionHeader('FITNESS VS FATIGUE'),
      _buildTrendCard(theme),
      const SectionHeader('TARGET MUSCLE'),
      _buildTargetMuscleCard(theme, pal),
      const SectionHeader("TODAY'S CALL"),
      _buildCoachCard(theme),
      const SizedBox(height: AppTheme.spaceMD),
      _buildMathCard(theme),
    ];
  }

  // ── Hero dial ─────────────────────────────────

  Widget _buildDialCard(ThemeData theme) {
    final v = _verdict;
    final score = _readiness;
    final shown = score ?? 0.0;

    return GlassCard(
      glow: score != null && score >= 55,
      padding: const EdgeInsets.fromLTRB(AppTheme.spaceLG,
          AppTheme.spaceLG, AppTheme.spaceLG, AppTheme.spaceLG),
      child: Column(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: shown),
            duration: const Duration(milliseconds: 1100),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) {
              return SizedBox(
                height: 196,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      child: CustomPaint(painter: _DialPainter(value, v.color)),
                    ),
                    Positioned.fill(
                      child: Align(
                        alignment: const Alignment(0, 0.52),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              score == null ? '—' : '${value.round()}',
                              style: theme.textTheme.displaySmall
                                  ?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -2,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                                color: v.color,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'READINESS',
                              style:
                                  theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9,
                                letterSpacing: 3,
                                fontWeight: FontWeight.w700,
                                color: theme
                                    .colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: AppTheme.spaceSM),
          Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: v.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                      color: v.color.withValues(alpha: 0.5), width: 1),
                ),
                child: Text(
                  v.word,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                    color: v.color,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                v.sub,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceMD),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _dialFact(theme, 'FITNESS 21D', _t(_fitness)),
              _dialFact(theme, 'FATIGUE 7D', _t(_fatigue)),
              _dialFact(theme, 'LOAD 7D', _t(_load7d)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dialFact(ThemeData theme, String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 8.5,
              letterSpacing: 1.4,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadTiles(ThemeData theme) {
    return Row(
      children: [
        Expanded(
          child: StatTile(
            icon: Icons.bolt_rounded,
            value: _t(_load7d),
            label: '7D LOAD',
            color: AppTheme.lime,
          ),
        ),
        const SizedBox(width: AppTheme.spaceSM),
        Expanded(
          child: StatTile(
            icon: Icons.trending_up_rounded,
            value: _t(_load28d),
            label: '28D LOAD',
            color: AppTheme.sky,
          ),
        ),
        const SizedBox(width: AppTheme.spaceSM),
        Expanded(
          child: StatTile(
            icon: Icons.event_available_rounded,
            value: _fmtInt.format(_sessions7d),
            label: 'SESSIONS',
            color: AppTheme.mint,
          ),
        ),
      ],
    );
  }

  // ── Fitness vs fatigue trend ─────────────────

  Widget _buildTrendCard(ThemeData theme) {
    if (!_hasData) {
      return GlassCard(
        child: _emptyRow(
          theme,
          icon: Icons.show_chart_rounded,
          text:
              'The fitness and fatigue curves appear after your first workout.',
        ),
      );
    }

    final fit = _fitnessTail(_chartDays);
    final fat = _fatigueTail(_chartDays);
    final peak = [
      for (final v in fit) v,
      for (final v in fat) v,
    ].reduce((a, b) => a > b ? a : b);
    final maxY = math.max(peak * 1.2, 1000.0);

    final fitSpots = [
      for (var i = 0; i < _chartDays; i++)
        FlSpot(i.toDouble(), fit[i] / 1000),
    ];
    final fatSpots = [
      for (var i = 0; i < _chartDays; i++)
        FlSpot(i.toDouble(), fat[i] / 1000),
    ];

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _legendDot(theme, AppTheme.mint, 'FITNESS'),
              const SizedBox(width: AppTheme.spaceLG),
              _legendDot(theme, AppTheme.coral, 'FATIGUE'),
              const Spacer(),
              Text(
                'LAST 30D',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 9,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceMD),
          SizedBox(
            height: 168,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: maxY / 1000,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: (maxY / 1000) / 4,
                  getDrawingHorizontalLine: (v) => FlLine(
                    color: theme.colorScheme.outlineVariant
                        .withValues(alpha: 0.5),
                    strokeWidth: 1,
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  leftTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24,
                      interval: 7,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 0 || i >= _chartDays) {
                          return const SizedBox();
                        }
                        if (i % 7 != 0 && i != _chartDays - 1) {
                          return const SizedBox();
                        }
                        final d = _chartStart
                            .add(Duration(days: i));
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _fmtDate.format(d).toUpperCase(),
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 8.5,
                              color:
                                  theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: fitSpots,
                    isCurved: true,
                    preventCurveOverShooting: true,
                    gradient: LinearGradient(colors: [
                      AppTheme.mint,
                      AppTheme.mint,
                    ]),
                    barWidth: 2.5,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppTheme.mint.withValues(alpha: 0.18),
                          AppTheme.mint.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                  LineChartBarData(
                    spots: fatSpots,
                    isCurved: true,
                    preventCurveOverShooting: true,
                    gradient: LinearGradient(colors: [
                      AppTheme.coral,
                      AppTheme.coral,
                    ]),
                    barWidth: 2.5,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppTheme.coral.withValues(alpha: 0.16),
                          AppTheme.coral.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ],
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (spots) => spots
                        .map((s) => LineTooltipItem(
                              '${s.y.toStringAsFixed(1)}t',
                              const TextStyle(
                                  fontWeight: FontWeight.w700),
                            ))
                        .toList(),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppTheme.spaceSM),
          Text(
            'The gap between the curves is form — mint above coral means you are fresh.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendDot(ThemeData theme, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 9,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  // ── Target muscle picker ─────────────────────

  static const double _figureAspect = 0.40;

  Widget _buildTargetMuscleCard(ThemeData theme, HitPalette pal) {
    final stats = _muscleStats;
    final maxVol = _maxWeekVol(stats);
    final rows = [
      for (final g in ExerciseCatalog.muscleGroups)
        if (g != 'All' && stats.containsKey(g)) stats[g]!,
    ];

    final regionColors = <String, Color>{};
    final hotRegions = <String>{};
    final selectedRegions = <String>{};
    for (final g in stats.keys) {
      final ids = _regionIdsFor(g);
      if (ids.isEmpty) continue;
      final color = _muscleColor(pal, stats[g]!, maxVol);
      for (final id in ids) {
        regionColors.putIfAbsent(id, () => color);
      }
      if (_stateOf(stats[g]!, maxVol) == 'hot') {
        hotRegions.addAll(ids);
      }
      if (_focus.contains(g)) selectedRegions.addAll(ids);
    }

    return GlassCard(
      glow: _focus.isNotEmpty,
      accentBarColor: _focus.isNotEmpty ? pal.accent : null,
      padding: const EdgeInsets.all(AppTheme.spaceLG),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Target muscle',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            "Select today's targets — colours show live freshness.",
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppTheme.spaceMD),
          SegmentSwitch(
            options: const ['FRONT SIDE', 'BACK SIDE'],
            index: _sideFront ? 0 : 1,
            onChanged: (i) => setState(() => _sideFront = i == 0),
          ),
          const SizedBox(height: AppTheme.spaceMD),
          LayoutBuilder(builder: (context, cons) {
            const gap = 12.0;
            final avail = cons.maxWidth - gap;
            var figW = avail * 0.44;
            var figH = figW / _figureAspect;
            if (figH > 440) {
              figH = 440;
              figW = figH * _figureAspect;
            }
            return SizedBox(
              height: figH,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: avail - figW,
                    child: _focusList(theme, pal, rows, maxVol),
                  ),
                  const SizedBox(width: gap),
                  SizedBox(
                    width: figW,
                    child: _figure(
                      front: _sideFront,
                      regionColors: regionColors,
                      hotRegions: hotRegions,
                      selectedRegions: selectedRegions,
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: AppTheme.spaceMD),
          _mapLegend(theme, pal),
          const SizedBox(height: AppTheme.spaceMD),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => _showFocusSheet(pal, stats, maxVol),
              icon: const Icon(Icons.lock_rounded, size: 18),
              label: Text(
                _focus.isEmpty
                    ? 'LOCK IN FOCUS'
                    : "LOCK IN ${_focus.length} TARGET"
                        "${_focus.length == 1 ? '' : 'S'}",
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _focusList(
      ThemeData theme, HitPalette pal, List<_MuscleStat> rows, double maxVol) {
    return ListView(
      padding: EdgeInsets.zero,
      physics: const ClampingScrollPhysics(),
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: AppTheme.spaceXS),
          _muscleButton(theme, pal, rows[i], maxVol),
        ],
      ],
    );
  }

  Widget _muscleButton(
      ThemeData theme, HitPalette pal, _MuscleStat st, double maxVol) {
    final state = _stateOf(st, maxVol);
    final color = _muscleColor(pal, st, maxVol);
    final share = maxVol > 0 ? st.weekVol / maxVol : 0.0;
    final picked = _focus.contains(st.group);

    final status = st.daysSince == _MuscleStat.never
        ? 'NO HISTORY YET'
        : st.daysSince == 0
            ? 'TODAY · ${_t(st.weekVol)} · ${st.sets7d} SETS'
            : '${st.daysSince}D AGO · ${_t(st.weekVol)} · ${st.sets7d} SETS';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HitHaptics.selectionClick();
        setState(() {
          if (!_focus.remove(st.group)) _focus.add(st.group);
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: picked
              ? pal.accent.withValues(alpha: 0.10)
              : pal.surfaceAlt,
          borderRadius: BorderRadius.circular(AppTheme.radiusMD),
          border: Border.all(
            color: picked
                ? pal.accent.withValues(alpha: 0.55)
                : pal.hairline,
            width: 1,
          ),
        ),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: picked ? pal.accent : pal.track,
                borderRadius: BorderRadius.circular(7),
                border: picked
                    ? null
                    : Border.all(color: pal.hairline),
              ),
              child: picked
                  ? Icon(Icons.check_rounded, size: 15, color: pal.onAccent)
                  : null,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _titleCase(st.group),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                      Text(
                        state.toUpperCase(),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 7.5,
                          letterSpacing: 1,
                          fontWeight: FontWeight.w800,
                          color: state == 'untrained'
                              ? pal.textMuted
                              : color,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    status,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 8.5,
                      letterSpacing: 0.4,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 5),
                  GradientBar(
                    progress: share,
                    height: 3,
                    colors: [color, color.withValues(alpha: 0.45)],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _titleCase(String s) => s.isEmpty
      ? s
      : s[0].toUpperCase() + s.substring(1).toLowerCase();

  Widget _figure({
    required bool front,
    required Map<String, Color> regionColors,
    required Set<String> hotRegions,
    required Set<String> selectedRegions,
  }) {
    return LayoutBuilder(
      builder: (context, cons) {
        final w = cons.maxWidth;
        final h = cons.maxHeight;

        String? hitGroup(Offset p) {
          for (final r in _regions) {
            if (r.front != front) continue;
            final rect = Rect.fromLTWH(
              r.r.left * w,
              r.r.top * h,
              r.r.width * w,
              r.r.height * h,
            );
            if (rect.contains(p)) return r.id;
          }
          return null;
        }

        final groupById = _regionOwner();

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final id = hitGroup(d.localPosition);
            final g = id == null ? null : groupById[id];
            if (g == null) return;
            HitHaptics.selectionClick();
            setState(() {
              if (!_focus.remove(g)) _focus.add(g);
            });
          },
          child: RepaintBoundary(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.radiusLG),
              child: CustomPaint(
                size: Size(w, h),
                isComplex: true,
                painter: _BodyMapPainter(
                  front: front,
                  colors: regionColors,
                  hot: hotRegions,
                  selected: selectedRegions,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// region id → the muscle group that owns it (first match wins).
  Map<String, String> _regionOwner() {
    final owner = <String, String>{};
    for (final g in ExerciseCatalog.muscleGroups) {
      for (final id in _regionIdsFor(g)) {
        owner.putIfAbsent(id, () => g);
      }
    }
    return owner;
  }

  Widget _mapLegend(ThemeData theme, HitPalette pal) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _legendDot(theme, pal.coral, 'HOT'),
        _legendDot(theme, pal.accent, 'RIPE'),
        _legendDot(
            theme,
            Color.lerp(pal.sky, pal.surfaceAlt, 0.45)!,
            'STALE'),
        _legendDot(theme, pal.track, 'UNTRAINED'),
      ],
    );
  }

  Widget _stateChip(ThemeData theme, String label, Color color, int n) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        '$n $label',
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 9.5,
          letterSpacing: 1,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  void _showFocusSheet(
      HitPalette pal, Map<String, _MuscleStat> stats, double maxVol) {
    HitHaptics.selectionClick();
    if (_focus.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Pick at least one muscle first — tap the list or the figure.'),
        ),
      );
      return;
    }

    final rows = [
      for (final g in ExerciseCatalog.muscleGroups)
        if (_focus.contains(g) && stats.containsKey(g)) stats[g]!,
    ];
    if (rows.isEmpty) return;

    var ripe = 0, hot = 0, stale = 0, fresh = 0;
    for (final r in rows) {
      switch (_stateOf(r, maxVol)) {
        case 'hot':
          hot++;
          break;
        case 'ripe':
          ripe++;
          break;
        case 'stale':
          stale++;
          break;
        default:
          fresh++;
      }
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final t2 = Theme.of(ctx);
        final v = _verdict;
        return Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTheme.spaceLG, 0, AppTheme.spaceLG, AppTheme.spaceLG),
          child: GlassCard(
            padding: const EdgeInsets.fromLTRB(AppTheme.spaceLG,
                AppTheme.spaceMD, AppTheme.spaceLG, AppTheme.spaceLG),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      margin:
                          const EdgeInsets.only(bottom: AppTheme.spaceMD),
                      decoration: BoxDecoration(
                        color: pal.track,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  Text(
                    "TODAY'S FOCUS",
                    style: t2.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      letterSpacing: 2,
                      fontWeight: FontWeight.w800,
                      color: pal.textMuted,
                    ),
                  ),
                  const SizedBox(height: AppTheme.spaceSM),
                  Row(
                    children: [
                      _stateChip(t2, 'RIPE', pal.mint, ripe),
                      const SizedBox(width: 6),
                      _stateChip(t2, 'HOT', pal.coral, hot),
                      const SizedBox(width: 6),
                      _stateChip(t2, 'STALE', pal.sky, stale),
                      if (fresh > 0) ...[
                        const SizedBox(width: 6),
                        _stateChip(t2, 'NEW', pal.textMuted, fresh),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppTheme.spaceMD),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < rows.length; i++) ...[
                            if (i > 0)
                              const SizedBox(height: AppTheme.spaceMD),
                            _sheetRow(t2, pal, rows[i], maxVol),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppTheme.spaceMD),
                  Container(
                    padding: const EdgeInsets.all(AppTheme.spaceMD),
                    decoration: BoxDecoration(
                      color: v.color.withValues(alpha: 0.10),
                      borderRadius:
                          BorderRadius.circular(AppTheme.radiusMD),
                      border: Border.all(
                        color: v.color.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.bolt_rounded, size: 18, color: v.color),
                        const SizedBox(width: AppTheme.spaceSM),
                        Expanded(
                          child: Text(
                            v.blurb,
                            style: t2.textTheme.bodySmall?.copyWith(
                              height: 1.45,
                              color: t2.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppTheme.spaceMD),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('GOT IT'),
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

  Widget _sheetRow(
      ThemeData theme, HitPalette pal, _MuscleStat st, double maxVol) {
    final state = _stateOf(st, maxVol);
    final color = _muscleColor(pal, st, maxVol);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 9,
              height: 9,
              decoration:
                  BoxDecoration(shape: BoxShape.circle, color: color),
            ),
            const SizedBox(width: 8),
            Text(
              _titleCase(st.group).toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10,
                letterSpacing: 1,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            Text(
              state.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 8.5,
                letterSpacing: 1,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          _stateAdvice(state, st),
          style: theme.textTheme.bodySmall?.copyWith(
            height: 1.45,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  String _stateAdvice(String state, _MuscleStat st) {
    switch (state) {
      case 'hot':
        return 'Trained within 48h at high share — keep 2–3 reps in reserve on top sets and shave one set off.';
      case 'ripe':
        return 'Recovered window — a good day to push a top set or chase a small PR.';
      case 'stale':
        return '${st.daysSince} days untouched — restart around 70% and rebuild the groove before maxing.';
      default:
        return 'No history yet — pick a load you can own for 10 clean reps and log every set.';
    }
  }

  // ── Coach + math ──────────────────────────────

  String get _coachLine {
    final stats = _muscleStats;
    final trained = stats.values
        .where((s) => s.lastTrained != null)
        .toList();
    if (trained.isEmpty) {
      return 'Log any workout — the map, the curves and the score wake up on day one.';
    }

    _MuscleStat stalest = trained.first;
    for (final s in trained) {
      if (s.daysSince > stalest.daysSince) stalest = s;
    }
    final recent = trained.where((s) => s.daysSince <= 1).toList();
    _MuscleStat? hottest;
    if (recent.isNotEmpty) {
      var h = recent.first;
      for (final s in recent) {
        if (s.weekVol > h.weekVol) h = s;
      }
      hottest = h;
    }

    final v = _verdict.word;
    final buf = StringBuffer();
    if (v == 'PRIME') {
      buf.write(
          'Form is peaking. Feed ${stalest.group.toLowerCase()} a top set');
    } else if (v == 'READY') {
      buf.write(
          'Green light. Plan the session around ${stalest.group.toLowerCase()}');
    } else if (v == 'STEADY') {
      buf.write(
          'Volume is fine — skip PRs, bank clean reps on ${stalest.group.toLowerCase()}');
    } else if (v == 'BACK OFF') {
      buf.write(
          'Trim volume 30–40% today; technique work on ${stalest.group.toLowerCase()} travels well');
    } else if (v == 'RECOVER') {
      buf.write('Rest day. A long walk keeps the streak alive');
    } else {
      buf.write('Log a session to calibrate your form score');
    }

    if (stalest.daysSince >= 5 && stalest.daysSince != _MuscleStat.never) {
      buf.write(' — it is ${stalest.daysSince} days stale.');
    } else {
      buf.write('.');
    }

    if (hottest != null &&
        hottest.group != stalest.group &&
        hottest.weekVol > 0) {
      buf.write(
          ' ${hottest.group} is still hot from yesterday — go light if you touch it.');
    }
    return buf.toString();
  }

  Widget _buildCoachCard(ThemeData theme) {
    final score = _readiness;
    final color = _verdict.color;

    return GlassCard(
      glow: score != null && score >= 55,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.bolt_rounded,
              size: 19,
              color: color,
            ),
          ),
          const SizedBox(width: AppTheme.spaceMD),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _verdict.word,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _coachLine,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.5,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMathCard(ThemeData theme) {
    final rows = [
      ('LOAD', 'weight × reps per day (bodyweight moves ≈ 45% BW)'),
      ('FITNESS', '21-day average of daily load — your base'),
      ('FATIGUE', '7-day average — the temporary cost'),
      ('FORM', 'fitness − fatigue · score = 50 + 110 × form ÷ fitness'),
    ];
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'THE MATH — NO AI, NO GUESSWORK',
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 9,
              letterSpacing: 2,
              fontWeight: FontWeight.w800,
              color: AppTheme.textMuted,
            ),
          ),
          const SizedBox(height: AppTheme.spaceSM),
          for (final (label, text) in rows) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 64,
                  child: Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9.5,
                      letterSpacing: 1,
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    text,
                    style: theme.textTheme.bodySmall?.copyWith(
                      height: 1.4,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }

  Widget _emptyRow(ThemeData theme,
      {required IconData icon, required String text}) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.lime, size: 28),
        const SizedBox(width: AppTheme.spaceMD),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }
}

// ──────────────────────────────────────────────
// Dial painter
// ──────────────────────────────────────────────

class _DialPainter extends CustomPainter {
  _DialPainter(this.score, this.color);

  final double score;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h * 0.92);
    final r = math.min(w * 0.42, h * 0.84);
    final rect = Rect.fromCircle(center: center, radius: r);
    final sweep = math.pi * (score.clamp(0.0, 100.0) / 100);

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round
      ..color = AppTheme.track;
    canvas.drawArc(rect, math.pi, math.pi, false, track);

    if (sweep > 0.01) {
      final glow = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.30)
        ..maskFilter =
            const MaskFilter.blur(BlurStyle.normal, 9);
      canvas.drawArc(rect, math.pi, sweep, false, glow);

      final gradient = SweepGradient(
        startAngle: math.pi,
        endAngle: 2 * math.pi,
        colors: [
          AppTheme.coral,
          AppTheme.sun,
          AppTheme.lime,
          AppTheme.mint,
        ],
      );
      final value = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..strokeCap = StrokeCap.round
        ..shader = gradient.createShader(rect);
      canvas.drawArc(rect, math.pi, sweep, false, value);
    }

    // band ticks — 30 / 45 / 60 / 80
    final tick = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white.withValues(alpha: 0.28);
    for (final t in [30, 45, 60, 80]) {
      final a = math.pi + math.pi * t / 100;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        center + dir * (r - 8),
        center + dir * (r + 8),
        tick,
      );
    }

    // position bead
    final a = math.pi + sweep;
    final bead = center +
        Offset(math.cos(a), math.sin(a)) * r;
    canvas.drawCircle(bead, 6.5, Paint()..color = color);
    canvas.drawCircle(
        bead,
        2.5,
        Paint()..color = Colors.white.withValues(alpha: 0.9));
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.score != score || old.color != color;
}

// ──────────────────────────────────────────────
// Muscle map painter
// ──────────────────────────────────────────────

class _MuscleStat {
  _MuscleStat(this.group);

  static const int never = 999;

  final String group;
  DateTime? lastTrained;
  double weekVol = 0;
  int sets7d = 0;
  int daysSince = never;
}

class _Region {
  const _Region(this.id, this.front, this.r);

  final String id;
  final bool front;
  final Rect r;
}

const _regions = <_Region>[
  // front — limbs and delts first, torso last (hit priority).
  // Rects follow the redrawn écorché plate bounds with a small tap
  // margin so each muscle is still an easy touch target at phone size.
  _Region('shoulderL', true, Rect.fromLTWH(0.130, 0.222, 0.260, 0.135)),
  _Region('shoulderR', true, Rect.fromLTWH(0.610, 0.222, 0.260, 0.135)),
  _Region('bicepL', true, Rect.fromLTWH(0.152, 0.288, 0.130, 0.112)),
  _Region('bicepR', true, Rect.fromLTWH(0.718, 0.288, 0.130, 0.112)),
  _Region('forearmL', true, Rect.fromLTWH(0.150, 0.388, 0.130, 0.072)),
  _Region('forearmR', true, Rect.fromLTWH(0.720, 0.388, 0.130, 0.072)),
  _Region('calfL', true, Rect.fromLTWH(0.374, 0.748, 0.100, 0.160)),
  _Region('calfR', true, Rect.fromLTWH(0.526, 0.748, 0.100, 0.160)),
  _Region('quadL', true, Rect.fromLTWH(0.330, 0.488, 0.168, 0.224)),
  _Region('quadR', true, Rect.fromLTWH(0.502, 0.488, 0.168, 0.224)),
  _Region('chest', true, Rect.fromLTWH(0.304, 0.224, 0.392, 0.126)),
  _Region('abs', true, Rect.fromLTWH(0.352, 0.342, 0.296, 0.136)),
  // back — limbs and delts first, torso last
  _Region('shoulderBL', false, Rect.fromLTWH(0.148, 0.238, 0.204, 0.124)),
  _Region('shoulderBR', false, Rect.fromLTWH(0.648, 0.238, 0.204, 0.124)),
  _Region('tricepL', false, Rect.fromLTWH(0.152, 0.296, 0.142, 0.100)),
  _Region('tricepR', false, Rect.fromLTWH(0.706, 0.296, 0.142, 0.100)),
  _Region('forearmL', false, Rect.fromLTWH(0.148, 0.388, 0.100, 0.070)),
  _Region('forearmR', false, Rect.fromLTWH(0.752, 0.388, 0.100, 0.070)),
  _Region('calfL', false, Rect.fromLTWH(0.370, 0.742, 0.104, 0.158)),
  _Region('calfR', false, Rect.fromLTWH(0.526, 0.742, 0.104, 0.158)),
  _Region('hamL', false, Rect.fromLTWH(0.352, 0.590, 0.148, 0.130)),
  _Region('hamR', false, Rect.fromLTWH(0.500, 0.590, 0.148, 0.130)),
  _Region('glutes', false, Rect.fromLTWH(0.344, 0.452, 0.312, 0.142)),
  _Region('lats', false, Rect.fromLTWH(0.331, 0.293, 0.338, 0.173)),
  _Region('backUpper', false, Rect.fromLTWH(0.258, 0.160, 0.484, 0.314)),
];

/// Which silhouette regions a muscle-group name owns. Groups whose
/// names match nothing anatomical return an empty list and simply
/// live in the target-muscle button list beside the figure.
List<String> _regionIdsFor(String group) {
  final g = group.toLowerCase();
  final ids = <String>{};

  if (g.contains('chest')) ids.addAll(['chest']);
  if (g.contains('shoulder') || g.contains('delt')) {
    ids.addAll(['shoulderL', 'shoulderR', 'shoulderBL', 'shoulderBR']);
  }
  if (g.contains('bicep')) ids.addAll(['bicepL', 'bicepR']);
  if (g.contains('tricep')) ids.addAll(['tricepL', 'tricepR']);
  if (g.contains('forearm')) ids.addAll(['forearmL', 'forearmR']);
  if (g.contains('arm') &&
      !g.contains('bicep') &&
      !g.contains('tricep') &&
      !g.contains('forearm')) {
    ids.addAll([
      'bicepL', 'bicepR', 'tricepL', 'tricepR',
      'forearmL', 'forearmR',
    ]);
  }
  if (g.contains('trap')) ids.add('backUpper');
  if (g.contains('back')) {
    ids.addAll(['backUpper', 'lats']);
  } else if (g.contains('lat')) {
    ids.add('lats');
  }
  if (g.contains('core') || g.contains('abs') ||
      g.contains('oblique')) {
    ids.add('abs');
  }
  if (g.contains('glute')) ids.add('glutes');
  if (g.contains('quad')) ids.addAll(['quadL', 'quadR']);
  if (g.contains('hamstring') || g.contains('ham')) {
    ids.addAll(['hamL', 'hamR']);
  }
  if (g.contains('calf') || g.contains('calve')) {
    ids.addAll(['calfL', 'calfR']);
  }
  if (g.contains('leg')) {
    ids.addAll([
      'quadL', 'quadR', 'hamL', 'hamR', 'calfL', 'calfR',
    ]);
  }
  return ids.toList();
}

class _BodyMapPainter extends CustomPainter {
  _BodyMapPainter({
    required this.front,
    required this.colors,
    required this.hot,
    required this.selected,
  });

  final bool front;
  final Map<String, Color> colors;
  final Set<String> hot;
  final Set<String> selected;

  // Écorché palette — warm terracotta "clay" skin so the neon heat
  // colours stay legible while every plate still reads as sculpted
  // muscle, not a flat sticker.
  static const _skinLit = Color(0xFFEBD0A6);
  static const _skinMid = Color(0xFFCBA173);
  static const _skinDeep = Color(0xFF92663C);
  static const _boneLit = Color(0xFFDCC9A8);
  static const _hairTop = Color(0xFF51402F);
  static const _hairDeep = Color(0xFF33261D);

  // Belly highlight anchors: (plate base id, cx, cy, rx, ry, alpha).
  // One soft specular dab per muscle belly — what makes each slab
  // read as rounded flesh instead of a flat polygon.
  static const _hlFront = <(String, double, double, double, double, double)>[
    ('chest', 0.596, 0.272, 0.058, 0.030, 0.30),
    ('shoulder', 0.790, 0.272, 0.050, 0.030, 0.30),
    ('bicep', 0.800, 0.342, 0.040, 0.026, 0.32),
    ('forearm', 0.812, 0.420, 0.040, 0.022, 0.22),
    ('abs', 0.534, 0.364, 0.032, 0.018, 0.26),
    ('abs', 0.536, 0.402, 0.034, 0.018, 0.26),
    ('abs', 0.534, 0.436, 0.032, 0.018, 0.24),
    ('abs', 0.524, 0.466, 0.028, 0.018, 0.22),
    ('quad', 0.570, 0.556, 0.044, 0.060, 0.26),
    ('quad', 0.634, 0.596, 0.036, 0.060, 0.22),
    ('quad', 0.544, 0.660, 0.030, 0.034, 0.30),
    ('calf', 0.566, 0.796, 0.026, 0.048, 0.20),
  ];

  static const _hlBack = <(String, double, double, double, double, double)>[
    ('backUpper', 0.560, 0.232, 0.052, 0.026, 0.22),
    ('backUpper', 0.520, 0.416, 0.020, 0.044, 0.18),
    ('shoulder', 0.792, 0.280, 0.046, 0.030, 0.28),
    ('tricep', 0.800, 0.336, 0.042, 0.028, 0.26),
    ('forearm', 0.812, 0.418, 0.040, 0.024, 0.20),
    ('lats', 0.616, 0.404, 0.056, 0.046, 0.22),
    ('glutes', 0.588, 0.522, 0.062, 0.052, 0.26),
    ('ham', 0.628, 0.652, 0.034, 0.048, 0.24),
    ('ham', 0.540, 0.646, 0.030, 0.046, 0.22),
    ('calf', 0.552, 0.800, 0.036, 0.052, 0.26),
    ('calf', 0.598, 0.806, 0.030, 0.044, 0.22),
  ];

  // Muscle-fiber striations: (plate base id, x0, y0, cx, cy, x1, y1).
  // Low-alpha quadratic curves clipped inside each plate so the fiber
  // direction of every belly is visible — the single biggest "real
  // anatomy chart" cue. Directions follow the actual fiber sweep of
  // each muscle, not the polygon edges.
  static const _fiberFront = <(String, double, double, double, double, double, double)>[
    ('chest', 0.512, 0.268, 0.560, 0.266, 0.690, 0.284),
    ('chest', 0.510, 0.300, 0.560, 0.296, 0.682, 0.300),
    ('chest', 0.510, 0.330, 0.560, 0.324, 0.650, 0.322),
    ('shoulder', 0.762, 0.234, 0.766, 0.280, 0.786, 0.348),
    ('shoulder', 0.812, 0.242, 0.812, 0.282, 0.790, 0.352),
    ('bicep', 0.782, 0.306, 0.784, 0.348, 0.776, 0.392),
    ('bicep', 0.748, 0.316, 0.752, 0.352, 0.764, 0.394),
    ('tricep', 0.840, 0.318, 0.842, 0.344, 0.834, 0.372),
    ('forearm', 0.822, 0.398, 0.830, 0.424, 0.820, 0.452),
    ('forearm', 0.758, 0.398, 0.760, 0.424, 0.756, 0.452),
    ('abs', 0.534, 0.352, 0.534, 0.416, 0.532, 0.478),
    ('abs', 0.548, 0.352, 0.548, 0.416, 0.546, 0.478),
    ('abs', 0.582, 0.376, 0.610, 0.416, 0.616, 0.456),
    ('quad', 0.560, 0.510, 0.566, 0.590, 0.562, 0.692),
    ('quad', 0.640, 0.540, 0.636, 0.610, 0.614, 0.692),
    ('quad', 0.544, 0.620, 0.542, 0.660, 0.552, 0.700),
    ('calf', 0.574, 0.762, 0.566, 0.830, 0.552, 0.910),
  ];

  static const _fiberBack = <(String, double, double, double, double, double, double)>[
    ('backUpper', 0.560, 0.174, 0.640, 0.196, 0.720, 0.234),
    ('backUpper', 0.650, 0.254, 0.590, 0.300, 0.518, 0.392),
    ('backUpper', 0.518, 0.360, 0.524, 0.420, 0.514, 0.466),
    ('shoulder', 0.800, 0.248, 0.806, 0.288, 0.790, 0.352),
    ('tricep', 0.782, 0.306, 0.788, 0.344, 0.776, 0.386),
    ('tricep', 0.828, 0.312, 0.830, 0.352, 0.812, 0.388),
    ('forearm', 0.824, 0.398, 0.832, 0.424, 0.822, 0.452),
    ('forearm', 0.762, 0.400, 0.762, 0.426, 0.754, 0.452),
    ('lats', 0.570, 0.452, 0.630, 0.400, 0.664, 0.312),
    ('lats', 0.560, 0.428, 0.612, 0.378, 0.648, 0.320),
    ('glutes', 0.606, 0.486, 0.580, 0.532, 0.530, 0.576),
    ('glutes', 0.638, 0.512, 0.608, 0.552, 0.556, 0.584),
    ('ham', 0.634, 0.616, 0.636, 0.664, 0.614, 0.706),
    ('ham', 0.552, 0.612, 0.552, 0.660, 0.536, 0.704),
    ('calf', 0.552, 0.752, 0.556, 0.810, 0.560, 0.872),
    ('calf', 0.600, 0.762, 0.604, 0.810, 0.580, 0.868),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    Offset pt(bool m, double nx, double ny) =>
        Offset((m ? 1 - nx : nx) * w, ny * h);

    void mv(Path p, bool m, double nx, double ny) {
      final o = pt(m, nx, ny);
      p.moveTo(o.dx, o.dy);
    }

    void qd(Path p, bool m, double cx, double cy, double nx, double ny) {
      final c = pt(m, cx, cy);
      final e = pt(m, nx, ny);
      p.quadraticBezierTo(c.dx, c.dy, e.dx, e.dy);
    }

    void ln(Path p, bool m, double nx, double ny) {
      final o = pt(m, nx, ny);
      p.lineTo(o.dx, o.dy);
    }

    Path etchLine(bool m, double x1, double y1, double cx, double cy,
        double x2, double y2) {
      final p = Path();
      mv(p, m, x1, y1);
      qd(p, m, cx, cy, x2, y2);
      return p;
    }

    String baseIdOf(String id) {
      var b = id;
      for (final suf in ['BL', 'BR', 'L', 'R']) {
        if (b.endsWith(suf)) {
          b = b.substring(0, b.length - suf.length);
          break;
        }
      }
      return b;
    }

    // ── Silhouette ───────────────────────────────
    // One half, crown → foot, closed up the centre axis; mirrored and
    // unioned into the full figure. Landmarks follow real anatomy:
    // 7.5-head height, trap slope, V-taper to the waist, calf bulge
    // pushing the outline, knee / calf / ankle steps, arms tapering
    // from delt cap → elbow → forearm belly → wrist, feet with toes.
    Path bodyHalf(bool m) {
      final p = Path();
      mv(p, m, 0.500, 0.012); // crown
      qd(p, m, 0.575, 0.014, 0.612, 0.058); // skull dome
      qd(p, m, 0.616, 0.094, 0.570, 0.120); // temple → jaw angle
      qd(p, m, 0.542, 0.140, 0.562, 0.168); // jaw → neck side
      qd(p, m, 0.584, 0.188, 0.626, 0.198); // neck → trap flare
      qd(p, m, 0.662, 0.202, 0.742, 0.228); // trap slope → acromion
      qd(p, m, 0.828, 0.232, 0.858, 0.272); // deltoid cap
      qd(p, m, 0.862, 0.310, 0.844, 0.352); // upper arm tapers → elbow
      qd(p, m, 0.852, 0.388, 0.852, 0.424); // forearm belly bulge
      qd(p, m, 0.848, 0.442, 0.838, 0.452); // taper → wrist
      qd(p, m, 0.866, 0.468, 0.864, 0.510); // hand outer → knuckles
      // finger scallops — four digits each with a rounded tip and a
      // valley between them, like the toes but shallower.
      qd(p, m, 0.870, 0.526, 0.852, 0.538); // pinky outer tip
      qd(p, m, 0.846, 0.530, 0.836, 0.540); // pinky tip
      qd(p, m, 0.830, 0.528, 0.820, 0.538); // valley → ring tip
      qd(p, m, 0.814, 0.530, 0.804, 0.542); // valley → middle tip
      qd(p, m, 0.798, 0.532, 0.788, 0.542); // valley → index tip
      qd(p, m, 0.782, 0.534, 0.758, 0.534); // index inner → palm sweep
      // inner fingers up to the pinky-side palm, then the thumb —
      // a real digit with its own tip — breaking out toward the
      // torso on the radial side of the hand.
      qd(p, m, 0.736, 0.528, 0.734, 0.512); // inner fingers → palm
      qd(p, m, 0.742, 0.500, 0.742, 0.490); // palm edge → thumb web
      qd(p, m, 0.728, 0.486, 0.714, 0.478); // thumb protrudes — tip
      qd(p, m, 0.708, 0.466, 0.722, 0.460); // thumb tip → upper edge
      qd(p, m, 0.732, 0.456, 0.734, 0.452); // back to the inner wrist
      qd(p, m, 0.726, 0.452, 0.722, 0.410); // inner forearm
      qd(p, m, 0.714, 0.366, 0.708, 0.302); // inner upper arm
      qd(p, m, 0.710, 0.286, 0.714, 0.270); // armpit
      qd(p, m, 0.740, 0.302, 0.716, 0.338); // lat side → ribs
      qd(p, m, 0.664, 0.382, 0.640, 0.408); // ribs → waist
      qd(p, m, 0.640, 0.428, 0.672, 0.448); // waist → hip flare
      qd(p, m, 0.678, 0.482, 0.666, 0.545); // outer thigh
      qd(p, m, 0.660, 0.625, 0.632, 0.682); // thigh → knee
      qd(p, m, 0.624, 0.702, 0.620, 0.736); // knee round
      qd(p, m, 0.646, 0.780, 0.648, 0.812); // calf bulge (gastroc mass)
      qd(p, m, 0.634, 0.852, 0.600, 0.890); // calf taper
      qd(p, m, 0.594, 0.916, 0.588, 0.930); // ankle
      qd(p, m, 0.610, 0.946, 0.626, 0.972); // foot outer → little toe
      qd(p, m, 0.630, 0.982, 0.622, 0.990); // little-toe tip
      // Toe scallops — five separate toes with deep notches: each
      // tip sits lower than the valley behind it, the big toe broad
      // and clearly the tallest on the inner side.
      qd(p, m, 0.616, 0.970, 0.608, 0.988); // 5th → 4th valley
      qd(p, m, 0.602, 0.970, 0.596, 0.986); // 4th → 3rd valley
      qd(p, m, 0.590, 0.970, 0.584, 0.984); // 3rd → 2nd valley
      qd(p, m, 0.576, 0.972, 0.560, 0.986); // 2nd → big toe
      qd(p, m, 0.548, 1.000, 0.516, 0.990); // big toe pad → inner ball
      qd(p, m, 0.506, 0.980, 0.514, 0.930); // inner ankle
      qd(p, m, 0.518, 0.900, 0.526, 0.806); // inner calf
      qd(p, m, 0.530, 0.762, 0.522, 0.712); // inner knee
      qd(p, m, 0.516, 0.650, 0.514, 0.562); // inner thigh
      qd(p, m, 0.510, 0.520, 0.500, 0.478); // → crotch
      p.close();
      return p;
    }

    // ── Muscle bellies — one path per anatomical head ──────
    // Coordinates are for the m=false (screen-right) half; every
    // builder is also called with m=true for the mirrored half.

    // Sternocleidomastoid — the cord from the sternum-clavicle pit
    // running diagonally up to the mastoid process behind the ear.
    Path neckStrap(bool m) {
      final p = Path();
      mv(p, m, 0.515, 0.212);
      qd(p, m, 0.534, 0.178, 0.556, 0.148);
      qd(p, m, 0.574, 0.130, 0.588, 0.116);
      ln(p, m, 0.596, 0.130);
      qd(p, m, 0.578, 0.146, 0.554, 0.172);
      qd(p, m, 0.534, 0.194, 0.515, 0.212);
      p.close();
      return p;
    }

    // Pectoralis major, sternal head — the big fan: origin down the
    // sternum and costal arch, inferior border sweeping up to the
    // axilla, then a twisting tendon that inserts on the humerus.
    Path pecStern(bool m) {
      final p = Path();
      mv(p, m, 0.503, 0.258);
      qd(p, m, 0.503, 0.300, 0.503, 0.345);
      qd(p, m, 0.556, 0.354, 0.610, 0.344);
      qd(p, m, 0.648, 0.334, 0.666, 0.316);
      qd(p, m, 0.688, 0.300, 0.696, 0.288);
      qd(p, m, 0.660, 0.272, 0.600, 0.262);
      qd(p, m, 0.548, 0.256, 0.503, 0.258);
      p.close();
      return p;
    }

    // Pectoralis major, clavicular head — the strip along the
    // collarbone whose fibers also converge into the same tendon.
    Path pecClav(bool m) {
      final p = Path();
      mv(p, m, 0.502, 0.226);
      qd(p, m, 0.560, 0.222, 0.645, 0.240);
      qd(p, m, 0.678, 0.250, 0.694, 0.280);
      qd(p, m, 0.686, 0.296, 0.660, 0.296);
      qd(p, m, 0.620, 0.292, 0.560, 0.272);
      qd(p, m, 0.522, 0.262, 0.504, 0.258);
      qd(p, m, 0.500, 0.246, 0.502, 0.226);
      p.close();
      return p;
    }

    // Serratus anterior — finger slips interdigitating with the
    // oblique origin along the ribs, lateral to the pec border.
    Path serrFinger1(bool m) {
      final p = Path();
      mv(p, m, 0.558, 0.344);
      qd(p, m, 0.598, 0.348, 0.630, 0.360);
      ln(p, m, 0.596, 0.378);
      qd(p, m, 0.572, 0.378, 0.556, 0.360);
      p.close();
      return p;
    }

    Path serrFinger2(bool m) {
      final p = Path();
      mv(p, m, 0.560, 0.376);
      qd(p, m, 0.600, 0.382, 0.626, 0.392);
      ln(p, m, 0.594, 0.406);
      qd(p, m, 0.572, 0.402, 0.558, 0.390);
      p.close();
      return p;
    }

    Path serrFinger3(bool m) {
      final p = Path();
      mv(p, m, 0.562, 0.404);
      qd(p, m, 0.596, 0.410, 0.620, 0.418);
      ln(p, m, 0.590, 0.430);
      qd(p, m, 0.572, 0.430, 0.560, 0.418);
      p.close();
      return p;
    }

    // External oblique — a flattened diagonal sheet running from the
    // ribs down onto the iliac crest, its lower fibers sweeping into
    // the inguinal groove.
    Path obliqueSlab(bool m) {
      final p = Path();
      mv(p, m, 0.566, 0.368);
      qd(p, m, 0.626, 0.378, 0.648, 0.414);
      qd(p, m, 0.644, 0.444, 0.606, 0.462);
      qd(p, m, 0.566, 0.470, 0.548, 0.452);
      qd(p, m, 0.552, 0.412, 0.566, 0.368);
      p.close();
      return p;
    }

    // Rectus abdominis — four segments per side, wide and flat,
    // separated by the tendinous inscriptions, the lowest pair
    // tapering into the pubic crest.
    Path absSeg1(bool m) {
      final p = Path();
      mv(p, m, 0.504, 0.350);
      qd(p, m, 0.540, 0.346, 0.554, 0.358);
      qd(p, m, 0.556, 0.368, 0.550, 0.378);
      qd(p, m, 0.540, 0.384, 0.504, 0.382);
      ln(p, m, 0.504, 0.350);
      p.close();
      return p;
    }

    Path absSeg2(bool m) {
      final p = Path();
      mv(p, m, 0.504, 0.388);
      qd(p, m, 0.546, 0.386, 0.560, 0.398);
      qd(p, m, 0.562, 0.408, 0.550, 0.416);
      qd(p, m, 0.540, 0.420, 0.504, 0.418);
      ln(p, m, 0.504, 0.388);
      p.close();
      return p;
    }

    Path absSeg3(bool m) {
      final p = Path();
      mv(p, m, 0.504, 0.424);
      qd(p, m, 0.544, 0.422, 0.554, 0.432);
      qd(p, m, 0.552, 0.442, 0.540, 0.448);
      qd(p, m, 0.530, 0.452, 0.504, 0.450);
      ln(p, m, 0.504, 0.424);
      p.close();
      return p;
    }

    Path absSegLow(bool m) {
      final p = Path();
      mv(p, m, 0.504, 0.454);
      qd(p, m, 0.542, 0.452, 0.546, 0.462);
      qd(p, m, 0.538, 0.472, 0.522, 0.478);
      qd(p, m, 0.508, 0.472, 0.504, 0.462);
      ln(p, m, 0.504, 0.454);
      p.close();
      return p;
    }

    // Adductor group — the medial thigh wedge filling from the pubic
    // ramus down toward the inner knee.
    Path adductor(bool m) {
      final p = Path();
      mv(p, m, 0.502, 0.488);
      qd(p, m, 0.522, 0.506, 0.530, 0.548);
      qd(p, m, 0.528, 0.596, 0.516, 0.636);
      qd(p, m, 0.508, 0.610, 0.502, 0.566);
      qd(p, m, 0.500, 0.516, 0.502, 0.488);
      p.close();
      return p;
    }

    // Quadriceps base sheet — the thigh fill under the three visible
    // heads so no empty skin gap reads between them.
    Path quadBase(bool m) {
      final p = Path();
      mv(p, m, 0.514, 0.492);
      qd(p, m, 0.610, 0.488, 0.656, 0.530);
      qd(p, m, 0.662, 0.580, 0.648, 0.660);
      qd(p, m, 0.634, 0.700, 0.612, 0.708);
      qd(p, m, 0.570, 0.712, 0.540, 0.706);
      qd(p, m, 0.514, 0.668, 0.512, 0.596);
      qd(p, m, 0.512, 0.540, 0.514, 0.492);
      p.close();
      return p;
    }

    // Rectus femoris — the central spindle from the AIIS straight
    // down into the quadriceps tendon.
    Path rectusFem(bool m) {
      final p = Path();
      mv(p, m, 0.556, 0.502);
      qd(p, m, 0.582, 0.540, 0.584, 0.600);
      qd(p, m, 0.582, 0.650, 0.570, 0.698);
      qd(p, m, 0.556, 0.660, 0.548, 0.600);
      qd(p, m, 0.546, 0.560, 0.556, 0.502);
      p.close();
      return p;
    }

    // Vastus lateralis — the outer sweep wrapping from the greater
    // trochanter to the lateral patella retinaculum.
    Path vastusLat(bool m) {
      final p = Path();
      mv(p, m, 0.610, 0.512);
      qd(p, m, 0.658, 0.540, 0.658, 0.600);
      qd(p, m, 0.648, 0.660, 0.616, 0.698);
      qd(p, m, 0.606, 0.640, 0.612, 0.580);
      qd(p, m, 0.610, 0.544, 0.610, 0.512);
      p.close();
      return p;
    }

    // Vastus medialis — the plump teardrop bulging over the medial
    // knee and crossing slightly inside the patella.
    Path vastusMed(bool m) {
      final p = Path();
      mv(p, m, 0.556, 0.594);
      qd(p, m, 0.550, 0.632, 0.530, 0.668);
      qd(p, m, 0.526, 0.694, 0.546, 0.714);
      qd(p, m, 0.568, 0.676, 0.572, 0.636);
      qd(p, m, 0.572, 0.604, 0.556, 0.594);
      p.close();
      return p;
    }

    // Sartorius — the thin ribbon bowing from the ASIS to the
    // medial side of the knee.
    Path sartorius(bool m) {
      final p = Path();
      mv(p, m, 0.598, 0.496);
      qd(p, m, 0.578, 0.540, 0.558, 0.580);
      qd(p, m, 0.538, 0.640, 0.524, 0.690);
      ln(p, m, 0.534, 0.694);
      qd(p, m, 0.550, 0.636, 0.568, 0.584);
      qd(p, m, 0.586, 0.548, 0.604, 0.502);
      p.close();
      return p;
    }

    // Quadriceps tendon — the pale convergence above the patella.
    Path quadTendon(bool m) {
      final p = Path();
      mv(p, m, 0.548, 0.694);
      qd(p, m, 0.566, 0.690, 0.582, 0.698);
      qd(p, m, 0.580, 0.712, 0.552, 0.716);
      qd(p, m, 0.540, 0.708, 0.548, 0.694);
      p.close();
      return p;
    }

    // Patella — the kneecap bone.
    Path patella(bool m) {
      final p = Path();
      mv(p, m, 0.548, 0.722);
      qd(p, m, 0.564, 0.714, 0.580, 0.722);
      qd(p, m, 0.582, 0.732, 0.566, 0.738);
      qd(p, m, 0.548, 0.736, 0.548, 0.722);
      p.close();
      return p;
    }

    // Patellar tendon — from the kneecap down to the tibial
    // tuberosity.
    Path patTendon(bool m) {
      final p = Path();
      mv(p, m, 0.554, 0.740);
      qd(p, m, 0.566, 0.748, 0.572, 0.756);
      qd(p, m, 0.566, 0.762, 0.552, 0.754);
      qd(p, m, 0.548, 0.748, 0.554, 0.740);
      p.close();
      return p;
    }

    // Tibialis anterior — the strap from the lateral tibial condyle
    // running down beside the shin crest to the medial ankle.
    Path tibialis(bool m) {
      final p = Path();
      mv(p, m, 0.582, 0.752);
      qd(p, m, 0.578, 0.790, 0.568, 0.840);
      qd(p, m, 0.560, 0.880, 0.546, 0.916);
      qd(p, m, 0.552, 0.880, 0.558, 0.836);
      qd(p, m, 0.566, 0.796, 0.570, 0.756);
      p.close();
      return p;
    }

    // Peroneus — the slim column on the lateral shin.
    Path peroneus(bool m) {
      final p = Path();
      mv(p, m, 0.598, 0.758);
      qd(p, m, 0.612, 0.792, 0.608, 0.840);
      qd(p, m, 0.600, 0.868, 0.590, 0.878);
      qd(p, m, 0.598, 0.832, 0.594, 0.792);
      p.close();
      return p;
    }

    // Deltoid, lateral head — the triangular cap wrapping the
    // humeral head, converging onto the V-tendon of the lateral
    // humerus.
    Path deltLat(bool m) {
      final p = Path();
      mv(p, m, 0.640, 0.228);
      qd(p, m, 0.740, 0.224, 0.806, 0.248);
      qd(p, m, 0.852, 0.268, 0.852, 0.300);
      qd(p, m, 0.826, 0.336, 0.786, 0.356);
      qd(p, m, 0.764, 0.348, 0.744, 0.316);
      qd(p, m, 0.706, 0.286, 0.640, 0.228);
      p.close();
      return p;
    }

    // Deltoid, anterior head — the slip below the collarbone
    // sweeping over the top of the biceps into the same tendon.
    Path deltAnt(bool m) {
      final p = Path();
      mv(p, m, 0.612, 0.234);
      qd(p, m, 0.668, 0.244, 0.706, 0.266);
      qd(p, m, 0.744, 0.296, 0.736, 0.324);
      qd(p, m, 0.700, 0.330, 0.672, 0.312);
      qd(p, m, 0.640, 0.286, 0.612, 0.256);
      p.close();
      return p;
    }

    // Biceps, short head — the medial slab from the coracoid under
    // the pec tendon into the distal tendon at the cubital fossa.
    Path bicepShort(bool m) {
      final p = Path();
      mv(p, m, 0.722, 0.292);
      qd(p, m, 0.716, 0.336, 0.724, 0.372);
      qd(p, m, 0.736, 0.390, 0.752, 0.398);
      qd(p, m, 0.762, 0.364, 0.756, 0.322);
      qd(p, m, 0.744, 0.296, 0.722, 0.292);
      p.close();
      return p;
    }

    // Biceps, long head — the lateral belly bulging under the delt
    // cap, tapering into the same tendon.
    Path bicepLong(bool m) {
      final p = Path();
      mv(p, m, 0.752, 0.296);
      qd(p, m, 0.802, 0.300, 0.828, 0.330);
      qd(p, m, 0.834, 0.366, 0.806, 0.394);
      qd(p, m, 0.782, 0.398, 0.768, 0.386);
      qd(p, m, 0.762, 0.352, 0.760, 0.322);
      p.close();
      return p;
    }

    // Triceps lateral head — the ridge peeking past the biceps on
    // the outer arm, front view.
    Path tricepSliver(bool m) {
      final p = Path();
      mv(p, m, 0.832, 0.312);
      qd(p, m, 0.850, 0.322, 0.846, 0.356);
      qd(p, m, 0.838, 0.380, 0.830, 0.376);
      qd(p, m, 0.826, 0.344, 0.832, 0.312);
      p.close();
      return p;
    }

    // Brachioradialis — the elongated ridge from the lateral
    // supracondylar ridge of the humerus down toward the wrist.
    Path brachioRad(bool m) {
      final p = Path();
      mv(p, m, 0.800, 0.390);
      qd(p, m, 0.834, 0.404, 0.844, 0.420);
      qd(p, m, 0.840, 0.442, 0.830, 0.452);
      qd(p, m, 0.818, 0.440, 0.806, 0.412);
      qd(p, m, 0.802, 0.398, 0.800, 0.390);
      p.close();
      return p;
    }

    // Flexor mass — the medial forearm column from the medial
    // epicondyle tapering to the wrist.
    Path flexorMass(bool m) {
      final p = Path();
      mv(p, m, 0.742, 0.392);
      qd(p, m, 0.724, 0.408, 0.726, 0.434);
      qd(p, m, 0.740, 0.456, 0.758, 0.458);
      qd(p, m, 0.776, 0.444, 0.776, 0.416);
      qd(p, m, 0.772, 0.398, 0.742, 0.392);
      p.close();
      return p;
    }

    // ── Hand ────────────────────────────────────
    // Thenar eminence — the thumb's fleshy pad on the radial palm,
    // wrapping from the wrist crease around the thumb base.
    Path thenarPad(bool m) {
      final p = Path();
      mv(p, m, 0.738, 0.462);
      qd(p, m, 0.766, 0.466, 0.778, 0.482);
      qd(p, m, 0.778, 0.498, 0.762, 0.506);
      qd(p, m, 0.744, 0.504, 0.736, 0.492);
      qd(p, m, 0.732, 0.474, 0.738, 0.462);
      p.close();
      return p;
    }

    // Hypothenar eminence — the ulnar pad giving the pinky side of
    // the palm its soft swell beside the knuckle ridge.
    Path hypothenarPad(bool m) {
      final p = Path();
      mv(p, m, 0.792, 0.472);
      qd(p, m, 0.822, 0.474, 0.846, 0.488);
      qd(p, m, 0.848, 0.502, 0.828, 0.510);
      qd(p, m, 0.804, 0.508, 0.792, 0.496);
      qd(p, m, 0.786, 0.480, 0.792, 0.472);
      p.close();
      return p;
    }

    // ── Hip / medial thigh ──────────────────────
    // Tensor fasciae latae — the small quadrilateral muscle hooked
    // over the iliac crest between the oblique and the vastus
    // lateralis, the spot where the IT band begins.
    Path tflBelly(bool m) {
      final p = Path();
      mv(p, m, 0.592, 0.470);
      qd(p, m, 0.630, 0.474, 0.646, 0.492);
      qd(p, m, 0.644, 0.508, 0.622, 0.514);
      qd(p, m, 0.598, 0.506, 0.588, 0.490);
      qd(p, m, 0.586, 0.478, 0.592, 0.470);
      p.close();
      return p;
    }

    // Gracilis — the fine strap inside the adductor mass running
    // from the pubic ramus down the medial thigh toward the knee.
    Path gracilisStrap(bool m) {
      final p = Path();
      mv(p, m, 0.516, 0.492);
      qd(p, m, 0.527, 0.540, 0.529, 0.590);
      qd(p, m, 0.528, 0.628, 0.520, 0.656);
      qd(p, m, 0.515, 0.612, 0.513, 0.560);
      qd(p, m, 0.512, 0.522, 0.516, 0.492);
      p.close();
      return p;
    }

    // ── Back side bellies ─────────────────────────

    // Trapezius, upper — the thin band from the occiput along the
    // neck out to the acromion.
    Path trapNeck(bool m) {
      final p = Path();
      mv(p, m, 0.502, 0.160);
      qd(p, m, 0.640, 0.184, 0.742, 0.236);
      qd(p, m, 0.724, 0.256, 0.686, 0.268);
      qd(p, m, 0.600, 0.244, 0.504, 0.196);
      qd(p, m, 0.500, 0.178, 0.502, 0.160);
      p.close();
      return p;
    }

    // Trapezius, mid/lower — the kite from C7 out to the acromion
    // and back to its apex on the mid-spine, leaving the scapular
    // region lateral to the free border uncovered.
    Path trapMid(bool m) {
      final p = Path();
      mv(p, m, 0.504, 0.196);
      qd(p, m, 0.620, 0.240, 0.686, 0.268);
      qd(p, m, 0.648, 0.318, 0.596, 0.360);
      qd(p, m, 0.552, 0.386, 0.508, 0.402);
      qd(p, m, 0.506, 0.330, 0.504, 0.196);
      p.close();
      return p;
    }

    // Infraspinatus / rhomboid sheet — the scapular mass filling the
    // region under the trapezius free border, above the lat wing.
    Path infraspin(bool m) {
      final p = Path();
      mv(p, m, 0.610, 0.262);
      qd(p, m, 0.636, 0.300, 0.628, 0.340);
      qd(p, m, 0.610, 0.372, 0.572, 0.390);
      qd(p, m, 0.552, 0.356, 0.556, 0.300);
      qd(p, m, 0.572, 0.272, 0.610, 0.262);
      p.close();
      return p;
    }

    // Teres major — the wedge between the infraspinatus and the lat
    // wing, sweeping into the armpit.
    Path teresWedge(bool m) {
      final p = Path();
      mv(p, m, 0.640, 0.332);
      qd(p, m, 0.652, 0.352, 0.638, 0.372);
      qd(p, m, 0.616, 0.368, 0.604, 0.348);
      qd(p, m, 0.620, 0.336, 0.640, 0.332);
      p.close();
      return p;
    }

    // Deltoid, posterior head — the rear cap wrapping the humeral
    // head and converging onto the same V-tendon as the front.
    Path deltBack(bool m) {
      final p = Path();
      mv(p, m, 0.648, 0.240);
      qd(p, m, 0.730, 0.234, 0.800, 0.252);
      qd(p, m, 0.852, 0.274, 0.852, 0.312);
      qd(p, m, 0.822, 0.348, 0.782, 0.362);
      qd(p, m, 0.752, 0.330, 0.730, 0.300);
      qd(p, m, 0.690, 0.266, 0.648, 0.240);
      p.close();
      return p;
    }

    // Triceps, long head — the medial slab from the infraglenoid
    // tubercle down to the common tendon.
    Path tricepLong(bool m) {
      final p = Path();
      mv(p, m, 0.706, 0.296);
      qd(p, m, 0.714, 0.340, 0.728, 0.372);
      qd(p, m, 0.748, 0.388, 0.766, 0.396);
      qd(p, m, 0.772, 0.356, 0.766, 0.320);
      qd(p, m, 0.748, 0.298, 0.706, 0.296);
      p.close();
      return p;
    }

    // Triceps, lateral head — the outer slab along the humerus.
    Path tricepLat(bool m) {
      final p = Path();
      mv(p, m, 0.770, 0.302);
      qd(p, m, 0.824, 0.306, 0.848, 0.330);
      qd(p, m, 0.846, 0.362, 0.812, 0.388);
      qd(p, m, 0.788, 0.396, 0.772, 0.390);
      qd(p, m, 0.770, 0.352, 0.770, 0.302);
      p.close();
      return p;
    }

    // Triceps common tendon — the pale sheet the two heads converge
    // onto above the olecranon.
    Path tricepTendon(bool m) {
      final p = Path();
      mv(p, m, 0.766, 0.382);
      qd(p, m, 0.782, 0.398, 0.796, 0.396);
      qd(p, m, 0.790, 0.378, 0.778, 0.372);
      qd(p, m, 0.770, 0.374, 0.766, 0.382);
      p.close();
      return p;
    }

    // Extensor mass — the outer forearm bundle, back view.
    Path extensorMass(bool m) {
      final p = Path();
      mv(p, m, 0.788, 0.388);
      qd(p, m, 0.836, 0.390, 0.852, 0.412);
      qd(p, m, 0.848, 0.442, 0.820, 0.452);
      qd(p, m, 0.786, 0.456, 0.780, 0.428);
      qd(p, m, 0.778, 0.402, 0.788, 0.388);
      p.close();
      return p;
    }

    Path flexorBack(bool m) {
      final p = Path();
      mv(p, m, 0.778, 0.390);
      qd(p, m, 0.760, 0.416, 0.752, 0.438);
      qd(p, m, 0.756, 0.458, 0.778, 0.458);
      qd(p, m, 0.782, 0.430, 0.778, 0.390);
      p.close();
      return p;
    }

    // Latissimus dorsi — the wing: origin strip along the
    // thoracolumbar fascia and iliac crest, sweeping up to the
    // twisting insertion on the humerus in the armpit.
    Path latWing(bool m) {
      final p = Path();
      mv(p, m, 0.548, 0.408);
      qd(p, m, 0.560, 0.440, 0.602, 0.466);
      qd(p, m, 0.636, 0.466, 0.648, 0.440);
      qd(p, m, 0.650, 0.396, 0.648, 0.356);
      qd(p, m, 0.648, 0.322, 0.668, 0.300);
      qd(p, m, 0.672, 0.286, 0.664, 0.302);
      qd(p, m, 0.640, 0.322, 0.612, 0.352);
      qd(p, m, 0.580, 0.386, 0.548, 0.408);
      p.close();
      return p;
    }

    // Erector spinae — the lumbar column beside the spine, rising
    // from the sacrum through the gap between the lat wings.
    Path erectorCol(bool m) {
      final p = Path();
      mv(p, m, 0.506, 0.356);
      qd(p, m, 0.520, 0.396, 0.528, 0.430);
      qd(p, m, 0.530, 0.462, 0.520, 0.474);
      qd(p, m, 0.508, 0.462, 0.506, 0.414);
      qd(p, m, 0.504, 0.384, 0.506, 0.356);
      p.close();
      return p;
    }

    // Gluteus medius — the shelf on the iliac crest above the cheek.
    Path gluteShelf(bool m) {
      final p = Path();
      mv(p, m, 0.576, 0.452);
      qd(p, m, 0.630, 0.458, 0.652, 0.486);
      qd(p, m, 0.656, 0.508, 0.628, 0.516);
      qd(p, m, 0.596, 0.508, 0.574, 0.494);
      qd(p, m, 0.566, 0.472, 0.576, 0.452);
      p.close();
      return p;
    }

    // Gluteus maximus — each cheek a distinct plump mass on its own
    // hemipelvis, the inferior border angling into the gluteal fold.
    Path gluteCheek(bool m) {
      final p = Path();
      mv(p, m, 0.500, 0.458);
      qd(p, m, 0.566, 0.456, 0.626, 0.478);
      qd(p, m, 0.656, 0.508, 0.648, 0.556);
      qd(p, m, 0.630, 0.588, 0.588, 0.594);
      qd(p, m, 0.544, 0.592, 0.516, 0.570);
      qd(p, m, 0.502, 0.540, 0.500, 0.500);
      qd(p, m, 0.500, 0.478, 0.500, 0.458);
      p.close();
      return p;
    }

    // Hamstrings, biceps femoris — the broad outer strand from the
    // ischial tuberosity to the fibular head behind the knee.
    Path hamBF(bool m) {
      final p = Path();
      mv(p, m, 0.588, 0.598);
      qd(p, m, 0.648, 0.630, 0.648, 0.672);
      qd(p, m, 0.638, 0.700, 0.614, 0.716);
      qd(p, m, 0.596, 0.678, 0.590, 0.640);
      qd(p, m, 0.588, 0.616, 0.588, 0.598);
      p.close();
      return p;
    }

    // Hamstrings, semitendinosus — the broad medial strand to the
    // medial tibial condyle; the strands frame the popliteal fossa.
    Path hamST(bool m) {
      final p = Path();
      mv(p, m, 0.540, 0.596);
      qd(p, m, 0.566, 0.632, 0.576, 0.672);
      qd(p, m, 0.560, 0.702, 0.534, 0.716);
      qd(p, m, 0.522, 0.676, 0.526, 0.640);
      qd(p, m, 0.528, 0.612, 0.540, 0.596);
      p.close();
      return p;
    }

    // Gracilis, back view — the thin ribbon on the medial thigh
    // edge riding beside the semitendinosus down to the knee.
    Path gracilisBack(bool m) {
      final p = Path();
      mv(p, m, 0.522, 0.600);
      qd(p, m, 0.533, 0.630, 0.535, 0.658);
      qd(p, m, 0.533, 0.686, 0.527, 0.704);
      qd(p, m, 0.522, 0.676, 0.520, 0.640);
      qd(p, m, 0.518, 0.614, 0.522, 0.600);
      p.close();
      return p;
    }

    // Soleus — the broad strap flanking the gastrocnemius down to
    // the Achilles, visible on the lateral calf.
    Path soleus(bool m) {
      final p = Path();
      mv(p, m, 0.586, 0.756);
      qd(p, m, 0.620, 0.798, 0.614, 0.850);
      qd(p, m, 0.606, 0.888, 0.586, 0.900);
      qd(p, m, 0.576, 0.852, 0.578, 0.798);
      p.close();
      return p;
    }

    // Gastrocnemius, medial head — the plump inner belly from the
    // medial femoral condyle merging into the Achilles.
    Path gastroMed(bool m) {
      final p = Path();
      mv(p, m, 0.540, 0.742);
      qd(p, m, 0.536, 0.788, 0.550, 0.826);
      qd(p, m, 0.558, 0.856, 0.566, 0.874);
      qd(p, m, 0.576, 0.842, 0.574, 0.796);
      qd(p, m, 0.564, 0.766, 0.540, 0.742);
      p.close();
      return p;
    }

    // Gastrocnemius, lateral head — the plump outer belly merging
    // onto the same tendon.
    Path gastroLat(bool m) {
      final p = Path();
      mv(p, m, 0.588, 0.748);
      qd(p, m, 0.616, 0.778, 0.608, 0.822);
      qd(p, m, 0.598, 0.848, 0.580, 0.870);
      qd(p, m, 0.578, 0.836, 0.582, 0.792);
      qd(p, m, 0.584, 0.766, 0.588, 0.748);
      p.close();
      return p;
    }

    // Achilles tendon — the pale strap from the merged calf heads
    // down to the heel.
    Path achilles(bool m) {
      final p = Path();
      mv(p, m, 0.548, 0.860);
      qd(p, m, 0.570, 0.900, 0.574, 0.930);
      qd(p, m, 0.578, 0.948, 0.564, 0.950);
      qd(p, m, 0.556, 0.922, 0.550, 0.888);
      qd(p, m, 0.544, 0.868, 0.548, 0.860);
      p.close();
      return p;
    }

    final body =
        Path.combine(PathOperation.union, bodyHalf(false), bodyHalf(true));

    // ── Ambience ─────────────────────────────────
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.1),
          radius: 0.85,
          colors: [
            AppTheme.lime.withValues(alpha: 0.10),
            AppTheme.lime.withValues(alpha: 0.0),
          ],
        ).createShader(Offset.zero & size),
    );

    // Drop shadow — grounds the figure.
    canvas.save();
    canvas.translate(0, 0.016 * h);
    canvas.drawPath(
      body,
      Paint()
        ..color = const Color(0x59000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    canvas.restore();

    // Sculpted skin — key light from the top-left.
    canvas.drawPath(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-0.6, -1),
          end: const Alignment(0.7, 1),
          colors: const [_skinLit, _skinMid, _skinDeep],
          stops: const [0.05, 0.45, 1.0],
        ).createShader(Offset.zero & size),
    );

    // Hair cap (fringe line on the front, full back of head behind).
    final hairPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [_hairTop, _hairDeep],
      ).createShader(Offset.zero & size);
    if (front) {
      for (final m in [false, true]) {
        final hp = Path();
        mv(hp, m, 0.500, 0.012);
        qd(hp, m, 0.575, 0.014, 0.612, 0.058);
        qd(hp, m, 0.616, 0.070, 0.592, 0.068); // outer hairline
        qd(hp, m, 0.560, 0.064, 0.535, 0.060); // fringe sweep
        qd(hp, m, 0.512, 0.056, 0.500, 0.060);
        hp.close();
        canvas.drawPath(hp, hairPaint);
        // Ear.
        canvas.drawOval(
          Rect.fromCenter(
            center: pt(m, 0.598, 0.111),
            width: 0.026 * w,
            height: 0.038 * h,
          ),
          Paint()..color = const Color(0x667A5433),
        );
      }
    } else {
      for (final m in [false, true]) {
        final hp = Path();
        mv(hp, m, 0.500, 0.012);
        qd(hp, m, 0.575, 0.014, 0.612, 0.058);
        qd(hp, m, 0.614, 0.102, 0.598, 0.134);
        qd(hp, m, 0.560, 0.148, 0.500, 0.155);
        hp.close();
        canvas.drawPath(hp, hairPaint);
      }
    }

    // ── Muscle plates ───────────────────────────
    // m=false draws the screen-right half, so the label side is
    // inverted versus the mirror flag.
    final plates = <(String?, bool, Path, double)>[
      if (front)
        for (final m in [false, true]) ...[
          ('quad${m ? 'L' : 'R'}', m, quadBase(m), 0.66),
          (null, m, adductor(m), 0.78),
          (null, m, gracilisStrap(m), 0.60),
          (null, m, sartorius(m), 0.78),
          // TFL under the vastus lateralis — its lower fibres vanish
          // into the IT band instead of pasting over the quad.
          (null, m, tflBelly(m), 0.62),
          ('quad${m ? 'L' : 'R'}', m, vastusLat(m), 0.8),
          ('quad${m ? 'L' : 'R'}', m, vastusMed(m), 0.84),
          ('quad${m ? 'L' : 'R'}', m, rectusFem(m), 0.76),
          ('calf${m ? 'L' : 'R'}', m, tibialis(m), 0.78),
          ('calf${m ? 'L' : 'R'}', m, peroneus(m), 0.72),
          (null, m, neckStrap(m), 0.78),
          ('chest', m, pecStern(m), 0.78),
          ('chest', m, pecClav(m), 0.84),
          ('abs', m, obliqueSlab(m), 0.7),
          // serratus after the oblique — the finger tips overlap its
          // upper edge so the two interdigitate like real ribs.
          ('abs', m, serrFinger1(m), 0.66),
          ('abs', m, serrFinger2(m), 0.66),
          ('abs', m, serrFinger3(m), 0.66),
          ('abs', m, absSeg1(m), 0.8),
          ('abs', m, absSeg2(m), 0.76),
          ('abs', m, absSeg3(m), 0.8),
          ('abs', m, absSegLow(m), 0.76),
          ('bicep${m ? 'L' : 'R'}', m, bicepShort(m), 0.8),
          ('bicep${m ? 'L' : 'R'}', m, bicepLong(m), 0.74),
          ('tricep${m ? 'L' : 'R'}', m, tricepSliver(m), 0.72),
          ('forearm${m ? 'L' : 'R'}', m, brachioRad(m), 0.78),
          ('forearm${m ? 'L' : 'R'}', m, flexorMass(m), 0.72),
          (null, m, thenarPad(m), 0.36),
          (null, m, hypothenarPad(m), 0.32),
          // delts draw last — their cap tucks the bicep tops and the
          // pec border so the shoulder flows into the arm.
          ('shoulder${m ? 'L' : 'R'}', m, deltLat(m), 0.8),
          ('shoulder${m ? 'L' : 'R'}', m, deltAnt(m), 0.74),
        ]
      else
        for (final m in [false, true]) ...[
          // erectors deep, lats over them, then the scapular sheet
          // and the trap kite lying on top of everything medially.
          ('backUpper', m, erectorCol(m), 0.72),
          ('lats', m, latWing(m), 0.76),
          (null, m, infraspin(m), 0.78),
          (null, m, teresWedge(m), 0.78),
          ('backUpper', m, trapNeck(m), 0.84),
          ('backUpper', m, trapMid(m), 0.72),
          ('tricep${m ? 'L' : 'R'}', m, tricepLong(m), 0.78),
          ('tricep${m ? 'L' : 'R'}', m, tricepLat(m), 0.72),
          ('forearm${m ? 'L' : 'R'}', m, extensorMass(m), 0.76),
          ('forearm${m ? 'L' : 'R'}', m, flexorBack(m), 0.7),
          ('glutes', m, gluteShelf(m), 0.8),
          ('glutes', m, gluteCheek(m), 0.74),
          ('ham${m ? 'L' : 'R'}', m, hamBF(m), 0.78),
          ('ham${m ? 'L' : 'R'}', m, hamST(m), 0.72),
          (null, m, gracilisBack(m), 0.58),
          ('calf${m ? 'L' : 'R'}', m, soleus(m), 0.66),
          ('calf${m ? 'L' : 'R'}', m, gastroMed(m), 0.82),
          ('calf${m ? 'L' : 'R'}', m, gastroLat(m), 0.76),
          // posterior delt caps the tricep tops last.
          ('shoulderB${m ? 'L' : 'R'}', m, deltBack(m), 0.78),
        ],
    ];

    final highlights = front ? _hlFront : _hlBack;
    final fibers = front ? _fiberFront : _fiberBack;

    for (final (id, mirror, path, shade) in plates) {
      final base = id == null ? null : colors[id];
      final isState = base != null && base != AppTheme.track;
      final fill = isState
          ? Color.lerp(_skinMid, base, shade)!
          : Color.lerp(_skinDeep, _skinMid, 0.30 + shade * 0.25)!;

      // Heat glow for hot regions — breathed on the skin before the
      // plate itself lands.
      if (id != null && hot.contains(id)) {
        canvas.drawPath(
          path,
          Paint()
            ..color = (base ?? AppTheme.coral).withValues(alpha: 0.32)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
        );
      }

      canvas.drawPath(path, Paint()..color = fill);

      // Inner shadow — clip to the belly, stroke its own edge with a
      // blurred dark pen shifted away from the key light. This is the
      // convex-relief trick that turns a flat polygon into a slab.
      canvas.save();
      canvas.clipPath(path);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.009
          ..color = const Color(0x30000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.007),
      );
      canvas.translate(w * 0.008, h * 0.005);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.007
          ..color = const Color(0x3A000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.009),
      );
      canvas.restore();

      // Belly highlight — soft specular dab at the muscle's peak.
      final bId = id == null ? null : baseIdOf(id);
      if (bId != null) {
        for (final (hid, hx, hy, rx, ry, ha) in highlights) {
          if (hid != bId) continue;
          canvas.save();
          canvas.clipPath(path);
          canvas.drawOval(
            Rect.fromCenter(
              center: pt(mirror, hx, hy),
              width: rx * 2 * w,
              height: ry * 2 * h,
            ),
            Paint()
              ..color = Colors.white.withValues(alpha: ha)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.028),
          );
          canvas.restore();
        }

        // Fiber striations — the grain of each belly.
        for (final (fid, x0, y0, cx, cy, x1, y1) in fibers) {
          if (fid != bId) continue;
          canvas.save();
          canvas.clipPath(path);
          final fp = Path();
          mv(fp, mirror, x0, y0);
          qd(fp, mirror, cx, cy, x1, y1);
          canvas.drawPath(
            fp,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = const Color(0x2E000000),
          );
          canvas.restore();
        }
      }

      // Fissure — the separation between neighbouring bellies. Kept
      // visible: at app size (~240px wide figure) this line is what
      // makes adjacent plates read as separate muscles.
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = const Color(0x55000000),
      );

      // Cast shadow — a soft un-clipped blurred edge that bleeds onto
      // the neighbouring plate, so bellies sit ON each other instead of
      // side by side like stickers.
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.010
          ..color = const Color(0x26000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.012),
      );

      if (id != null && selected.contains(id)) {
        canvas.drawPath(
          path,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.22)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.white.withValues(alpha: 0.85),
        );
      }
    }

    // ── Bone & tendon plates ─────────────────────
    final bones = <Path>[
      if (front)
        for (final m in [false, true]) ...[
          quadTendon(m),
          patella(m),
          patTendon(m),
        ]
      else
        for (final m in [false, true]) ...[
          tricepTendon(m),
          achilles(m),
        ],
    ];
    for (final b in bones) {
      canvas.drawPath(
        b,
        Paint()..color = Color.lerp(_boneLit, _skinMid, 0.62)!,
      );
      canvas.drawPath(
        b,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = const Color(0x40000000),
      );
    }

    // ── Anatomical etch lines — what makes it a body ──
    final detail = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x47000000);
    final etch = <Path>[
      for (final m in [false, true]) ...[
        if (front) ...[
          // face: brow, nose shadow, lips hint, chin crease
          etchLine(m, 0.528, 0.070, 0.560, 0.072, 0.590, 0.076),
          etchLine(m, 0.545, 0.086, 0.542, 0.096, 0.540, 0.104),
          etchLine(m, 0.538, 0.122, 0.548, 0.124, 0.558, 0.122),
          etchLine(m, 0.542, 0.140, 0.548, 0.142, 0.553, 0.140),
          // jaw
          etchLine(m, 0.570, 0.118, 0.540, 0.133, 0.506, 0.137),
          // clavicle — S-curve from the pit of the neck
          etchLine(m, 0.515, 0.218, 0.580, 0.210, 0.646, 0.230),
          // front trap slope hint — neck into the shoulder line
          etchLine(m, 0.560, 0.168, 0.626, 0.198, 0.700, 0.224),
          // sternum groove
          etchLine(m, 0.500, 0.226, 0.500, 0.282, 0.500, 0.338),
          // pec inferior border sweep into the axilla
          etchLine(m, 0.510, 0.344, 0.580, 0.336, 0.650, 0.316),
          // nipple
          (Path()..addOval(Rect.fromCenter(
              center: pt(m, 0.578, 0.292),
              width: 0.012 * w,
              height: 0.012 * h))),
          // costal arch under the pec
          etchLine(m, 0.506, 0.352, 0.545, 0.360, 0.575, 0.366),
          // tendinous inscriptions between the ab segments
          etchLine(m, 0.504, 0.384, 0.540, 0.382, 0.562, 0.382),
          etchLine(m, 0.504, 0.420, 0.540, 0.418, 0.560, 0.418),
          etchLine(m, 0.504, 0.452, 0.536, 0.452, 0.554, 0.450),
          // linea alba
          etchLine(m, 0.500, 0.342, 0.500, 0.400, 0.500, 0.478),
          // inguinal lines — the V at the hip
          etchLine(m, 0.503, 0.468, 0.540, 0.486, 0.580, 0.502),
          etchLine(m, 0.610, 0.492, 0.600, 0.496, 0.590, 0.498),
          // the inguinal ligament as a band — a second parallel edge
          etchLine(m, 0.502, 0.474, 0.544, 0.492, 0.586, 0.508),
          // ASIS — the hip point the V runs from
          (Path()..addOval(Rect.fromCenter(
              center: pt(m, 0.608, 0.488),
              width: 0.014 * w,
              height: 0.014 * h))),
          // oblique finger etches on the lateral waist
          etchLine(m, 0.580, 0.416, 0.596, 0.428, 0.606, 0.440),
          etchLine(m, 0.578, 0.438, 0.592, 0.450, 0.602, 0.460),
          // sartorius edge echoing the ribbon
          etchLine(m, 0.604, 0.500, 0.568, 0.580, 0.526, 0.692),
          // quad sweep + IT band
          etchLine(m, 0.648, 0.540, 0.620, 0.600, 0.590, 0.692),
          etchLine(m, 0.652, 0.560, 0.640, 0.620, 0.616, 0.696),
          // patellar tendon flow
          etchLine(m, 0.556, 0.740, 0.562, 0.750, 0.566, 0.758),
          // knee creases
          etchLine(m, 0.545, 0.712, 0.575, 0.716, 0.604, 0.714),
          etchLine(m, 0.545, 0.738, 0.570, 0.742, 0.600, 0.740),
          etchLine(m, 0.540, 0.710, 0.546, 0.724, 0.546, 0.738),
          etchLine(m, 0.582, 0.714, 0.574, 0.728, 0.578, 0.742),
          // tibial crest
          etchLine(m, 0.566, 0.756, 0.560, 0.830, 0.550, 0.900),
          // elbow + wrist creases
          etchLine(m, 0.806, 0.352, 0.824, 0.354, 0.838, 0.352),
          etchLine(m, 0.776, 0.448, 0.800, 0.452, 0.824, 0.452),
          // hand: flexor tendon cords running wrist → knuckles
          etchLine(m, 0.752, 0.458, 0.756, 0.486, 0.760, 0.510),
          etchLine(m, 0.778, 0.458, 0.780, 0.486, 0.784, 0.510),
          etchLine(m, 0.806, 0.458, 0.806, 0.486, 0.808, 0.510),
          etchLine(m, 0.834, 0.458, 0.832, 0.486, 0.830, 0.510),
          // thumb inner border echoing the digit
          etchLine(m, 0.740, 0.464, 0.754, 0.474, 0.770, 0.488),
          // finger splits — from the knuckle row down to the tips
          etchLine(m, 0.770, 0.508, 0.774, 0.522, 0.772, 0.536),
          etchLine(m, 0.798, 0.508, 0.802, 0.524, 0.800, 0.538),
          etchLine(m, 0.824, 0.508, 0.826, 0.522, 0.824, 0.536),
          // knuckle row — the bony ridge above the fingers
          etchLine(m, 0.758, 0.508, 0.788, 0.512, 0.826, 0.508),
          // ankle malleoli bumps
          (Path()..addOval(Rect.fromCenter(
              center: pt(m, 0.598, 0.922),
              width: 0.020 * w,
              height: 0.020 * h))),
          (Path()..addOval(Rect.fromCenter(
              center: pt(m, 0.528, 0.916),
              width: 0.016 * w,
              height: 0.016 * h))),
          // foot: extensor tendon fan — cords from the ankle to each
          // toe base, the signature look of a real dorsum
          etchLine(m, 0.566, 0.936, 0.548, 0.952, 0.542, 0.968),
          etchLine(m, 0.570, 0.938, 0.566, 0.954, 0.566, 0.972),
          etchLine(m, 0.574, 0.938, 0.588, 0.954, 0.592, 0.970),
          etchLine(m, 0.578, 0.938, 0.610, 0.952, 0.614, 0.966),
          // ankle retinacula — the cross straps binding the tendons
          etchLine(m, 0.546, 0.928, 0.560, 0.934, 0.576, 0.930),
          etchLine(m, 0.550, 0.942, 0.564, 0.948, 0.578, 0.944),
          // toe splits — matching the scallop valleys
          etchLine(m, 0.614, 0.972, 0.616, 0.980, 0.618, 0.986),
          etchLine(m, 0.602, 0.972, 0.604, 0.980, 0.606, 0.986),
          etchLine(m, 0.590, 0.972, 0.592, 0.980, 0.594, 0.986),
          etchLine(m, 0.576, 0.974, 0.578, 0.982, 0.580, 0.988),
        ] else ...[
          // spine gutter + vertebra ticks
          etchLine(m, 0.500, 0.160, 0.500, 0.300, 0.500, 0.470),
          (Path()
            ..moveTo(pt(m, 0.500, 0.200).dx, pt(m, 0.500, 0.200).dy)
            ..lineTo(pt(m, 0.510, 0.208).dx, pt(m, 0.510, 0.208).dy)),
          (Path()
            ..moveTo(pt(m, 0.500, 0.240).dx, pt(m, 0.500, 0.240).dy)
            ..lineTo(pt(m, 0.510, 0.248).dx, pt(m, 0.510, 0.248).dy)),
          (Path()
            ..moveTo(pt(m, 0.500, 0.280).dx, pt(m, 0.500, 0.280).dy)
            ..lineTo(pt(m, 0.510, 0.288).dx, pt(m, 0.510, 0.288).dy)),
          (Path()
            ..moveTo(pt(m, 0.500, 0.320).dx, pt(m, 0.500, 0.320).dy)
            ..lineTo(pt(m, 0.510, 0.328).dx, pt(m, 0.510, 0.328).dy)),
          (Path()
            ..moveTo(pt(m, 0.500, 0.360).dx, pt(m, 0.500, 0.360).dy)
            ..lineTo(pt(m, 0.510, 0.368).dx, pt(m, 0.510, 0.368).dy)),
          // sacral triangle + gluteal cleft
          etchLine(m, 0.500, 0.420, 0.500, 0.438, 0.500, 0.470),
          etchLine(m, 0.505, 0.424, 0.522, 0.438, 0.538, 0.456),
          // trap free border — the seam exposing the scapular sheet
          etchLine(m, 0.686, 0.268, 0.648, 0.318, 0.596, 0.360),
          // spine of the scapula + medial border hint
          etchLine(m, 0.610, 0.268, 0.632, 0.302, 0.628, 0.340),
          etchLine(m, 0.576, 0.288, 0.556, 0.330, 0.572, 0.390),
          // teres notch above the lat wing
          etchLine(m, 0.640, 0.336, 0.636, 0.352, 0.622, 0.360),
          // lat insertion sweep under the teres
          etchLine(m, 0.664, 0.302, 0.648, 0.334, 0.620, 0.356),
          // erector crease beside the gutter
          etchLine(m, 0.530, 0.372, 0.532, 0.416, 0.528, 0.460),
          // glute fold + medius separation
          etchLine(m, 0.536, 0.596, 0.586, 0.604, 0.630, 0.588),
          etchLine(m, 0.638, 0.482, 0.606, 0.508, 0.556, 0.528),
          // hamstring split framing the popliteal fossa
          etchLine(m, 0.586, 0.612, 0.578, 0.656, 0.572, 0.700),
          etchLine(m, 0.582, 0.706, 0.560, 0.718, 0.540, 0.712),
          // calf head split converging into the achilles
          etchLine(m, 0.580, 0.776, 0.578, 0.806, 0.576, 0.840),
          // soleus edge
          etchLine(m, 0.612, 0.788, 0.612, 0.840, 0.600, 0.884),
          // achilles edges
          etchLine(m, 0.560, 0.876, 0.560, 0.900, 0.564, 0.922),
          // popliteal crease across the back of the knee
          etchLine(m, 0.538, 0.712, 0.564, 0.718, 0.588, 0.712),
          // Venus dimples flanking the sacral triangle
          (Path()..addOval(Rect.fromCenter(
              center: pt(m, 0.528, 0.444),
              width: 0.016 * w,
              height: 0.016 * h))),
          // elbow + wrist
          etchLine(m, 0.806, 0.362, 0.824, 0.360, 0.842, 0.360),
          etchLine(m, 0.782, 0.448, 0.806, 0.452, 0.830, 0.452),
          // hand: dorsal extensor tendon cords wrist → knuckles
          etchLine(m, 0.754, 0.458, 0.758, 0.486, 0.762, 0.510),
          etchLine(m, 0.782, 0.458, 0.784, 0.486, 0.786, 0.510),
          etchLine(m, 0.810, 0.458, 0.810, 0.486, 0.812, 0.510),
          etchLine(m, 0.838, 0.458, 0.836, 0.486, 0.832, 0.510),
          // knuckle bumps — the bony row on the dorsum
          (Path()..addOval(Rect.fromCenter(
              center: pt(m, 0.762, 0.512),
              width: 0.012 * w,
              height: 0.012 * h))),
          (Path()..addOval(Rect.fromCenter(
              center: pt(m, 0.788, 0.512),
              width: 0.012 * w,
              height: 0.012 * h))),
          (Path()..addOval(Rect.fromCenter(
              center: pt(m, 0.814, 0.512),
              width: 0.012 * w,
              height: 0.012 * h))),
          (Path()..addOval(Rect.fromCenter(
              center: pt(m, 0.836, 0.512),
              width: 0.012 * w,
              height: 0.012 * h))),
          // finger splits
          etchLine(m, 0.770, 0.508, 0.774, 0.522, 0.772, 0.536),
          etchLine(m, 0.798, 0.508, 0.802, 0.524, 0.800, 0.538),
          etchLine(m, 0.824, 0.508, 0.826, 0.522, 0.824, 0.536),
          // thumb inner border
          etchLine(m, 0.742, 0.466, 0.756, 0.476, 0.772, 0.490),
          // ankle malleoli
          (Path()..addOval(Rect.fromCenter(
              center: pt(m, 0.600, 0.922),
              width: 0.020 * w,
              height: 0.020 * h))),
          (Path()..addOval(Rect.fromCenter(
              center: pt(m, 0.530, 0.916),
              width: 0.016 * w,
              height: 0.016 * h))),
          // peroneal tendons curling behind both malleoli
          etchLine(m, 0.598, 0.930, 0.604, 0.944, 0.606, 0.958),
          etchLine(m, 0.542, 0.934, 0.536, 0.948, 0.540, 0.960),
          // heel crease under the achilles insertion
          etchLine(m, 0.556, 0.952, 0.578, 0.958, 0.596, 0.952),
          // toe splits — matching the scallop valleys
          etchLine(m, 0.614, 0.972, 0.616, 0.980, 0.618, 0.986),
          etchLine(m, 0.602, 0.972, 0.604, 0.980, 0.606, 0.986),
          etchLine(m, 0.590, 0.972, 0.592, 0.980, 0.594, 0.986),
          etchLine(m, 0.576, 0.974, 0.578, 0.982, 0.580, 0.988),
        ],
      ],
    ];
    for (final d in etch) {
      canvas.drawPath(d, detail);
    }

    // Eyes, nostrils and brow — the face needs features to read as a
    // head, not an egg.
    if (front) {
      final facePaint = Paint()..color = const Color(0x5C000000);
      final faceLine = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0x50000000);
      for (final m in [false, true]) {
        canvas.drawOval(
          Rect.fromCenter(
            center: pt(m, 0.548, 0.079),
            width: 0.022 * w,
            height: 0.010 * h,
          ),
          facePaint,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: pt(m, 0.511, 0.106),
            width: 0.009 * w,
            height: 0.005 * h,
          ),
          facePaint,
        );
        // brow ridge
        canvas.drawPath(etchLine(m, 0.528, 0.070, 0.558, 0.073, 0.586, 0.076),
            faceLine);
        // jaw shadow
        canvas.drawPath(etchLine(m, 0.566, 0.116, 0.540, 0.132, 0.510, 0.136),
            faceLine);
      }
    }

    // Navel — a small vertical oval with its own soft shadow.
    if (front) {
      canvas.drawOval(
        Rect.fromCenter(
          center: pt(false, 0.500, 0.443),
          width: 0.013 * w,
          height: 0.020 * h,
        ),
        Paint()..color = const Color(0x4A000000),
      );
    }

    // ── Global form shading ──────────────────────
    // One soft key-light bloom on the upper chest and a core-shadow
    // wash on the lower-right mass — unifies the plates into a body.
    canvas.save();
    canvas.clipPath(body);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(0.30 * w, 0.24 * h),
        width: 0.80 * w,
        height: 0.46 * h,
      ),
      Paint()
        ..color = const Color(0x1AFFFFFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 38),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(0.86 * w, 0.86 * h),
        width: 0.80 * w,
        height: 0.60 * h,
      ),
      Paint()
        ..color = const Color(0x14000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 42),
    );
    canvas.restore();

    // Rim light along the lit edge of the silhouette.
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..shader = LinearGradient(
          begin: const Alignment(-1, -1),
          end: const Alignment(1, 1),
          colors: [
            Colors.white.withValues(alpha: 0.60),
            Colors.white.withValues(alpha: 0.10),
            Colors.white.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.5, 0.85],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_BodyMapPainter old) =>
      old.front != front ||
      old.colors != colors ||
      old.hot != hot ||
      old.selected != selected;
}

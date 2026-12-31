import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../services/hit_settings.dart';
import '../services/step_tracker.dart';
import '../theme/app_theme.dart';
import '../theme/aurora_background.dart';
import '../theme/glass_card.dart';
import '../widgets/hit_widgets.dart';
import 'settings_screen.dart';

class SummaryScreen extends StatefulWidget {
  const SummaryScreen({super.key, this.onOpenTab});

  final ValueChanged<int>? onOpenTab;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  int _view = 0;

  final NumberFormat _fmtInt = NumberFormat('#,##0');

  static const _proteinColor = AppTheme.protein;
  static const _carbColor = AppTheme.carbs;
  static const _fatColor = AppTheme.fat;

  List<WorkoutSessionWithSets> _workouts = [];
  List<WalkSessionRow> _walks = [];
  List<BodyWeightRow> _weights = [];
  List<FoodEntryRow> _todayFood = [];
  List<FoodEntryRow> _weekFood = [];
  List<FoodEntryRow> _monthFood = [];
  DietGoals _goals = const DietGoals();
  final _subs = <StreamSubscription<dynamic>>[];
  StreamSubscription<List<FoodEntryRow>>? _monthFoodSub;

  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  static DateTime get _todayStart {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static DateTime get _weekStart =>
      _todayStart.subtract(Duration(days: _todayStart.weekday - 1));

  @override
  void initState() {
    super.initState();

    StepTracker.I.ensureStarted();
    StepTracker.I.addListener(_onTrackerUpdate);

    void listen<T>(Stream<T> s, void Function(T) onUpdate) {
      _subs.add(s.listen((d) {
        if (mounted) setState(() => onUpdate(d));
      }));
    }

    listen(
      DatabaseProvider.instance.watchAllWorkouts(),
      (d) => _workouts = d,
    );
    listen(DatabaseProvider.instance.watchAllWalks(), (d) => _walks = d);
    listen(
      DatabaseProvider.instance.watchBodyWeights(),
      (d) => _weights = d,
    );
    listen(
      DatabaseProvider.instance.watchFoodEntriesForDay(DateTime.now()),
      (d) => _todayFood = d,
    );
    listen(
      DatabaseProvider.instance.watchFoodEntriesBetween(
        _weekStart,
        _todayStart.add(const Duration(days: 1)),
      ),
      (d) => _weekFood = d,
    );
    listen(DatabaseProvider.instance.watchDietGoals(), (d) => _goals = d);

    _resubscribeMonthFood();
  }

  void _onTrackerUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    StepTracker.I.removeListener(_onTrackerUpdate);
    for (final s in _subs) {
      s.cancel();
    }
    _monthFoodSub?.cancel();
    super.dispose();
  }

  void _resubscribeMonthFood() {
    _monthFoodSub?.cancel();
    final end = _isCurrentMonth
        ? _todayStart.add(const Duration(days: 1))
        : _monthEnd;
    _monthFoodSub = DatabaseProvider.instance
        .watchFoodEntriesBetween(_month, end)
        .listen((d) {
      if (mounted) setState(() => _monthFood = d);
    });
  }

  bool get _isCurrentMonth {
    final n = DateTime.now();
    return _month.year == n.year && _month.month == n.month;
  }

  DateTime get _monthEnd => DateTime(_month.year, _month.month + 1);
  int get _daysInMonth => DateTime(_month.year, _month.month + 1, 0).day;
  int get _daysElapsed => _isCurrentMonth ? DateTime.now().day : _daysInMonth;

  void _changeMonth(int delta) {
    final next = DateTime(_month.year, _month.month + delta);
    final now = DateTime.now();
    if (delta > 0 && next.isAfter(DateTime(now.year, now.month))) {
      return;
    }
    if (next == _month) return;
    HitHaptics.selectionClick();
    setState(() => _month = next);
    _resubscribeMonthFood();
  }

  void _goToCurrentMonth() {
    final n = DateTime.now();
    final current = DateTime(n.year, n.month);
    if (current == _month) return;
    HitHaptics.selectionClick();
    setState(() => _month = current);
    _resubscribeMonthFood();
  }

  List<WorkoutSessionWithSets> get _dayWorkouts =>
      _workouts.where((w) => !w.startTime.isBefore(_todayStart)).toList();

  List<WorkoutSessionWithSets> get _weekWorkouts =>
      _workouts.where((w) => !w.startTime.isBefore(_weekStart)).toList();

  List<WorkoutSessionWithSets> get _monthWorkouts => _workouts
      .where(
        (w) => !w.startTime.isBefore(_month) && w.startTime.isBefore(_monthEnd),
      )
      .toList();

  List<WorkoutSessionWithSets> get _scopedWorkouts => switch (_view) {
        0 => _dayWorkouts,
        1 => _weekWorkouts,
        _ => _monthWorkouts,
      };

  List<WalkSessionRow> get _dayWalks =>
      _walks.where((w) => !w.startTime.isBefore(_todayStart)).toList();

  List<WalkSessionRow> get _weekWalks =>
      _walks.where((w) => !w.startTime.isBefore(_weekStart)).toList();

  List<WalkSessionRow> get _monthWalks => _walks
      .where(
        (w) => !w.startTime.isBefore(_month) && w.startTime.isBefore(_monthEnd),
      )
      .toList();

  List<WalkSessionRow> get _scopedWalks => switch (_view) {
        0 => _dayWalks,
        1 => _weekWalks,
        _ => _monthWalks,
      };

  double get _todayKcal => _todayFood.fold(0.0, (a, e) => a + e.calories);
  double get _todayProtein => _todayFood.fold(0.0, (a, e) => a + e.proteinG);
  double get _todayCarbs => _todayFood.fold(0.0, (a, e) => a + e.carbsG);
  double get _todayFat => _todayFood.fold(0.0, (a, e) => a + e.fatG);

  List<double> get _weekKcalPerDay {
    final vals = List<double>.filled(7, 0);
    for (final e in _weekFood) {
      final i = e.date.difference(_weekStart).inDays;
      if (i >= 0 && i < 7) vals[i] += e.calories;
    }
    return vals;
  }

  List<double> get _monthKcalPerDay {
    final vals = List<double>.filled(_daysInMonth, 0);
    for (final e in _monthFood) {
      final i = e.date.day - 1;
      if (i >= 0 && i < vals.length) vals[i] += e.calories;
    }
    return vals;
  }

  int get _daysLogged {
    final days = <int>{};
    for (final e in _weekFood) {
      days.add(e.date.difference(_weekStart).inDays);
    }
    return days.length;
  }

  double get _avgKcal => _daysLogged == 0
      ? 0
      : _weekFood.fold(0.0, (a, e) => a + e.calories) / _daysLogged;

  int get _monthDaysLogged => _monthFood.map((e) => e.date.day).toSet().length;

  double get _monthAvgKcal => _monthDaysLogged == 0
      ? 0
      : _monthFood.fold(0.0, (a, e) => a + e.calories) / _monthDaysLogged;

  Set<int> get _activeWeekDays {
    final days = <int>{};
    void mark(DateTime start) {
      final i = start.difference(_weekStart).inDays;
      if (i >= 0 && i < 7) days.add(i);
    }

    for (final w in _weekWorkouts) {
      mark(w.startTime);
    }
    for (final w in _weekWalks) {
      mark(w.startTime);
    }
    return days;
  }

  Set<int> get _activeMonthDays => {
        for (final w in _monthWorkouts) w.startTime.day,
        for (final w in _monthWalks) w.startTime.day,
      };

  Set<DateTime> _activeDayDates() {
    DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
    return {
      for (final w in _workouts) dayOf(w.startTime),
      for (final w in _walks) dayOf(w.startTime),
    };
  }

  int get _currentStreak {
    final active = _activeDayDates();
    var day = _todayStart;
    if (!active.contains(day)) {
      day = day.subtract(const Duration(days: 1));
    }
    var streak = 0;
    while (active.contains(day)) {
      streak++;
      day = day.subtract(const Duration(days: 1));
    }
    return streak;
  }

  int get _monthWorkoutDays =>
      _monthWorkouts.map((w) => w.startTime.day).toSet().length;

  int get _monthBestStreak {
    final active = _activeMonthDays;
    var best = 0;
    var run = 0;
    for (var d = 1; d <= _daysInMonth; d++) {
      if (active.contains(d)) {
        run++;
        if (run > best) best = run;
      } else {
        run = 0;
      }
    }
    return best;
  }

  int get _scopeSessionTarget => _view == 2 ? 20 : 5;

  List<WorkoutSessionWithSets> get _scopeSessionsForBanner =>
      _view == 2 ? _monthWorkouts : _weekWorkouts;

  String get _scopeLabel => _view == 2 ? 'month' : 'week';

  String get _verdict {
    if (_view == 0) {
      if (_dayWorkouts.isNotEmpty && _todayFood.isNotEmpty) {
        return 'Session and meals logged today';
      }
      if (_dayWorkouts.isNotEmpty) return 'Workout complete today';
      if (_todayFood.isNotEmpty) return 'Nutrition logged today';
      if (_dayWalks.isNotEmpty) return 'Walk logged today';
      return DateFormat('EEEE, MMM d').format(DateTime.now());
    }
    if (_view == 2) {
      final n = _monthWorkouts.length;
      if (n == 0) return 'No sessions logged this month';
      return '$n ${n == 1 ? 'session' : 'sessions'} logged this month';
    }
    final n = _weekWorkouts.length;
    if (n == 0) return 'Fresh week ahead';
    return '$n ${n == 1 ? 'session' : 'sessions'} this week';
  }

  void _openSettings() {
    HitHaptics.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);

    return Scaffold(
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              GreetingHeader(
                subtitle: _verdict,
                onSettingsTap: _openSettings,
              ),
              const SizedBox(height: AppTheme.spaceMD),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceLG),
                child: SegmentSwitch(
                  options: const ['Day', 'Week', 'Month'],
                  index: _view,
                  onChanged: (i) => setState(() => _view = i),
                ),
              ),
              const SizedBox(height: AppTheme.spaceSM),
              Expanded(
                child: ListView(
                  key: ValueKey(_view),
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.spaceLG,
                    AppTheme.spaceSM,
                    AppTheme.spaceLG,
                    112,
                  ),
                  children: [
                    _buildRhythmBanner(),
                    const SizedBox(height: AppTheme.spaceMD),
                    if (_view == 2)
                      _buildMonthCard(theme, pal)
                    else
                      GlassCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.spaceSM,
                          vertical: AppTheme.spaceMD,
                        ),
                        child: WeekStrip(
                          weekStart: _weekStart,
                          markedDays: _activeWeekDays,
                        ),
                      ),
                    const SectionHeader('TRAINING'),
                        _buildTrainingCard(theme, pal),
                        const SectionHeader('MOVEMENT'),
                        _buildMovementCard(theme, pal),
                        const SectionHeader('NUTRITION'),
                        _buildNutritionCard(theme, pal),
                        const SectionHeader('BODY'),
                        _buildBodyCard(theme, pal),
                        if (widget.onOpenTab != null) ...[
                          const SectionHeader('JUMP TO'),
                          _buildQuickActions(theme, pal),
                        ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRhythmBanner() {
    final sessions = _scopeSessionsForBanner.length;
    final target = _scopeSessionTarget;
    final streak = _currentStreak;
    final eyebrow = streak > 0
        ? '$streak-DAY STREAK'
        : (_view == 2 ? 'MONTHLY TARGET' : 'WEEKLY TARGET');

    final title = sessions == 0
        ? 'Start your $_scopeLabel'
        : '$sessions of $target workouts this $_scopeLabel';

    final subtitle = _view == 0 && _dayWorkouts.isNotEmpty
        ? 'Trained today · Keep the momentum going'
        : '${_activeWeekDays.length} active days this week';

    return ChallengeBanner(
      eyebrow: eyebrow,
      title: title,
      subtitle: subtitle,
      cta: 'Train',
      progress: (sessions / target).clamp(0.0, 1.0),
      completedSegments: _view == 2 ? null : sessions.clamp(0, target),
      totalSegments: _view == 2 ? null : target,
      onTap: widget.onOpenTab == null ? null : () => widget.onOpenTab!(0),
    );
  }

  String get _trainingEmptyText => switch (_view) {
        0 => 'No workout logged today. Tap to open Train.',
        2 => 'No workouts logged this month yet.',
        _ => 'No workouts logged this week yet.',
      };

  Widget _buildTrainingCard(ThemeData theme, HitPalette pal) {
    final workouts = _scopedWorkouts;
    final openTrain =
        widget.onOpenTab == null ? null : () => widget.onOpenTab!(0);

    if (workouts.isEmpty) {
      return GlassCard(
        onTap: openTrain,
        accentBarColor: pal.accent,
        child: _emptyRow(
          theme,
          pal,
          icon: Icons.fitness_center_rounded,
          text: _trainingEmptyText,
          hasAction: openTrain != null,
        ),
      );
    }

    int sets = 0, minutes = 0;
    double? heaviest;
    for (final w in workouts) {
      sets += w.sets.length;
      minutes += w.duration.inMinutes;
      for (final s in w.sets) {
        final wt = s.setLog.weightKg;
        if (wt != null && wt > 0 && (heaviest == null || wt > heaviest)) {
          heaviest = wt;
        }
      }
    }

    return GlassCard(
      onTap: openTrain,
      accentBarColor: pal.accent,
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          children: [
            _cell(pal, '${workouts.length}', 'SESSIONS', accent: true),
            _vd(pal),
            _cell(pal, '$sets', 'SETS'),
            _vd(pal),
            _cell(pal, heaviest != null ? _trim(heaviest) : '—', 'TOP KG'),
            _vd(pal),
            _cell(pal, _fmtMins(minutes), 'TIME'),
          ],
        ),
      ),
    );
  }

  String get _movementEmptyText => switch (_view) {
        0 => 'No tracked walks today. Tap to open Steps.',
        2 => 'No tracked walks this month yet.',
        _ => 'No tracked walks this week yet.',
      };

  Widget _buildMovementCard(ThemeData theme, HitPalette pal) {
    final walks = _scopedWalks;
    final openSteps =
        widget.onOpenTab == null ? null : () => widget.onOpenTab!(3);

    final dayTreadmillSteps = _dayWalks
        .where((w) => w.mode == 'treadmill')
        .fold(0, (a, w) => a + w.steps);
    final tracker = StepTracker.I;
    final liveDaySteps = tracker.sensorAvailable
        ? tracker.steps + dayTreadmillSteps
        : _dayWalks.fold(0, (a, w) => a + w.steps);

    if (walks.isEmpty && (_view != 0 || liveDaySteps == 0)) {
      return GlassCard(
        onTap: openSteps,
        accentBarColor: pal.mint,
        child: _emptyRow(
          theme,
          pal,
          icon: Icons.directions_walk_rounded,
          text: _movementEmptyText,
          hasAction: openSteps != null,
        ),
      );
    }

    final walkSteps = walks.fold(0, (a, w) => a + w.steps);
    final steps = _view == 0 ? liveDaySteps : walkSteps;
    final meters = walks.fold(0.0, (a, w) => a + w.distanceMeters);
    final minutes = walks.fold(0, (a, w) => a + (w.durationSeconds ~/ 60));

    return GlassCard(
      onTap: openSteps,
      accentBarColor: pal.mint,
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          children: [
            _cell(pal, _fmtInt.format(steps), 'STEPS', accent: true),
            _vd(pal),
            _cell(pal, '${walks.length}', 'WALKS'),
            _vd(pal),
            _cell(pal, _fmtDistance(meters), 'DIST'),
            _vd(pal),
            _cell(pal, _fmtMins(minutes), 'TIME'),
          ],
        ),
      ),
    );
  }

  Widget _buildNutritionCard(ThemeData theme, HitPalette pal) {
    final openBody =
        widget.onOpenTab == null ? null : () => widget.onOpenTab!(1);

    if (_view == 0) {
      if (_todayFood.isEmpty) {
        return GlassCard(
          onTap: openBody,
          accentBarColor: pal.sky,
          child: _emptyRow(
            theme,
            pal,
            icon: Icons.restaurant_menu_rounded,
            text: 'Nothing logged today. Tap to log food in Body.',
            hasAction: openBody != null,
          ),
        );
      }

      final kcal = _todayKcal;
      final progress = (kcal / _goals.calories).clamp(0.0, 1.0);

      return GlassCard(
        onTap: openBody,
        accentBarColor: pal.sky,
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _fmtInt.format(kcal.round()),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: pal.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '/ ${_fmtInt.format(_goals.calories)} kcal',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: pal.textMuted,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  '${_todayFood.length} ${_todayFood.length == 1 ? 'entry' : 'entries'}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: pal.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.spaceMD),
            GradientBar(progress: progress, height: 7),
            const SizedBox(height: AppTheme.spaceMD),
            _compactMacro(
              theme,
              pal,
              'Protein',
              _todayProtein,
              _goals.protein,
              _proteinColor,
            ),
            const SizedBox(height: 10),
            _compactMacro(
              theme,
              pal,
              'Carbs',
              _todayCarbs,
              _goals.carbs,
              _carbColor,
            ),
            const SizedBox(height: 10),
            _compactMacro(
              theme,
              pal,
              'Fat',
              _todayFat,
              _goals.fat,
              _fatColor,
            ),
          ],
        ),
      );
    }

    if (_view == 2) {
      if (_monthFood.isEmpty) {
        return GlassCard(
          onTap: openBody,
          accentBarColor: pal.sky,
          child: _emptyRow(
            theme,
            pal,
            icon: Icons.restaurant_menu_rounded,
            text: 'No food logged this month yet.',
            hasAction: openBody != null,
          ),
        );
      }

      final kcalPerDay = _monthKcalPerDay;
      final days = _daysInMonth;
      final todayIdx = _isCurrentMonth ? DateTime.now().day - 1 : -1;
      final maxVal = kcalPerDay.reduce((a, b) => a > b ? a : b);
      double maxY =
          (maxVal > _goals.calories ? maxVal : _goals.calories) * 1.15;
      if (maxY <= 0) maxY = 1000;

      return GlassCard(
        onTap: openBody,
        accentBarColor: pal.sky,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _fmtInt.format(_monthAvgKcal.round()),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: pal.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    'avg kcal / day',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: pal.textMuted,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  '$_monthDaysLogged/$_daysElapsed logged',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: pal.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.spaceSM),
            Text(
              'Goal ${_fmtInt.format(_goals.calories)} kcal',
              style: theme.textTheme.labelSmall?.copyWith(
                color: pal.textMuted,
              ),
            ),
            const SizedBox(height: AppTheme.spaceSM),
            SizedBox(
              height: 148,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  maxY: maxY,
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  extraLinesData: ExtraLinesData(
                    horizontalLines: [
                      HorizontalLine(
                        y: _goals.calories.toDouble(),
                        color: pal.textMuted.withValues(alpha: 0.45),
                        strokeWidth: 1,
                        dashArray: const [5, 5],
                      ),
                    ],
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => pal.surfaceAlt,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                          BarTooltipItem(
                        '${rod.toY.round()} kcal',
                        TextStyle(
                          color: pal.text,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 22,
                        interval: 1,
                        getTitlesWidget: (value, meta) {
                          final day = value.toInt() + 1;
                          final show =
                              day == 1 || day % 5 == 0 || day == days;
                          if (!show || day < 1 || day > days) {
                            return const SizedBox();
                          }
                          final isToday = day - 1 == todayIdx;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              '$day',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10,
                                color: isToday ? pal.accentText : pal.textMuted,
                                fontWeight:
                                    isToday ? FontWeight.w800 : FontWeight.w500,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < days; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: kcalPerDay[i],
                            width: 4,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(2),
                            ),
                            color: i == todayIdx ? pal.accent : pal.track,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_weekFood.isEmpty) {
      return GlassCard(
        onTap: openBody,
        accentBarColor: pal.sky,
        child: _emptyRow(
          theme,
          pal,
          icon: Icons.restaurant_menu_rounded,
          text: 'No food logged this week yet.',
          hasAction: openBody != null,
        ),
      );
    }

    final kcalPerDay = _weekKcalPerDay;
    final todayIdx = _todayStart.weekday - 1;
    final maxVal = kcalPerDay.reduce((a, b) => a > b ? a : b);
    double maxY = (maxVal > _goals.calories ? maxVal : _goals.calories) * 1.15;
    if (maxY <= 0) maxY = 1000;

    return GlassCard(
      onTap: openBody,
      accentBarColor: pal.sky,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _fmtInt.format(_avgKcal.round()),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: pal.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  'avg kcal / day',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: pal.textMuted,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '$_daysLogged/7 logged',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: pal.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceSM),
          Text(
            'Goal ${_fmtInt.format(_goals.calories)} kcal',
            style: theme.textTheme.labelSmall?.copyWith(
              color: pal.textMuted,
            ),
          ),
          const SizedBox(height: AppTheme.spaceSM),
          SizedBox(
            height: 148,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: maxY,
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                extraLinesData: ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: _goals.calories.toDouble(),
                      color: pal.textMuted.withValues(alpha: 0.45),
                      strokeWidth: 1,
                      dashArray: const [5, 5],
                    ),
                  ],
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => pal.surfaceAlt,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                        BarTooltipItem(
                      '${rod.toY.round()} kcal',
                      TextStyle(
                        color: pal.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < 7; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: kcalPerDay[i],
                          width: 16,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                          color: i == todayIdx ? pal.accent : pal.track,
                        ),
                      ],
                    ),
                ],
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      getTitlesWidget: (value, meta) {
                        const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
                        final i = value.toInt();
                        if (i < 0 || i > 6) return const SizedBox();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            labels[i],
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              color: i == todayIdx
                                  ? pal.accentText
                                  : pal.textMuted,
                              fontWeight: i == todayIdx
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBodyCard(ThemeData theme, HitPalette pal) {
    final openBody =
        widget.onOpenTab == null ? null : () => widget.onOpenTab!(1);

    if (_weights.isEmpty) {
      return GlassCard(
        onTap: openBody,
        accentBarColor: pal.sun,
        child: _emptyRow(
          theme,
          pal,
          icon: Icons.scale_rounded,
          text: 'No weigh-ins yet. Tap to log body weight.',
          hasAction: openBody != null,
        ),
      );
    }

    if (_view == 0) {
      final latest = _weights.first;
      final prev = _weights.length >= 2 ? _weights[1] : null;
      final delta = prev != null ? latest.weightKg - prev.weightKg : null;
      final isToday = !latest.date.isBefore(_todayStart);

      return GlassCard(
        onTap: openBody,
        accentBarColor: pal.sun,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_trim(latest.weightKg)} kg',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: pal.text,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${isToday ? 'Today' : DateFormat('EEE, MMM d').format(latest.date)}'
                    ' · ${_weights.length} entries',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: pal.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (delta != null) _deltaPill(theme, pal, delta),
          ],
        ),
      );
    }

    final scoped = _view == 2
        ? _weights
            .where((w) => !w.date.isBefore(_month) && w.date.isBefore(_monthEnd))
            .toList()
        : _weights.where((w) => !w.date.isBefore(_weekStart)).toList();

    if (scoped.isEmpty) {
      return GlassCard(
        onTap: openBody,
        accentBarColor: pal.sun,
        child: _emptyRow(
          theme,
          pal,
          icon: Icons.scale_rounded,
          text: 'No weigh-ins this $_scopeLabel yet.',
          hasAction: openBody != null,
        ),
      );
    }

    final latest = scoped.first;
    final earliest = scoped.last;
    final delta =
        scoped.length >= 2 ? latest.weightKg - earliest.weightKg : null;

    return GlassCard(
      onTap: openBody,
      accentBarColor: pal.sun,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_trim(latest.weightKg)} kg',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: pal.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${scoped.length} ${scoped.length == 1 ? 'entry' : 'entries'}'
                  ' · Latest ${DateFormat('MMM d').format(latest.date)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: pal.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (delta != null) _deltaPill(theme, pal, delta),
        ],
      ),
    );
  }

  Widget _buildQuickActions(ThemeData theme, HitPalette pal) {
    return GlassCard(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          children: [
            _actionCell(theme, pal, 'Workout', Icons.fitness_center_rounded, 0),
            _vd(pal),
            _actionCell(theme, pal, 'Walk', Icons.directions_walk_rounded, 4),
            _vd(pal),
            _actionCell(theme, pal, 'Weigh-in', Icons.monitor_weight_rounded, 3),
          ],
        ),
      ),
    );
  }

  Widget _actionCell(
    ThemeData theme,
    HitPalette pal,
    String label,
    IconData icon,
    int tabIndex,
  ) {
    return Expanded(
      child: InkWell(
        onTap: () {
          HitHaptics.selectionClick();
          widget.onOpenTab?.call(tabIndex);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            children: [
              Icon(icon, size: 20, color: pal.accentText),
              const SizedBox(height: 6),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: pal.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMonthCard(ThemeData theme, HitPalette pal) {
    final streak = _currentStreak;
    final best = _monthBestStreak;
    final trained = _monthWorkoutDays;
    final elapsed = _daysElapsed;
    final pct = elapsed == 0 ? 0.0 : (trained / elapsed).clamp(0.0, 1.0);

    return GlassCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.spaceSM,
              AppTheme.space2XS,
              AppTheme.spaceSM,
              0,
            ),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => _changeMonth(-1),
                  icon: const Icon(Icons.chevron_left_rounded, size: 22),
                  color: pal.text,
                  visualDensity: VisualDensity.compact,
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _goToCurrentMonth,
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            DateFormat('MMMM yyyy').format(_month),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: pal.text,
                            ),
                          ),
                          if (!_isCurrentMonth) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.today_outlined,
                              size: 14,
                              color: pal.accentText,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _isCurrentMonth ? null : () => _changeMonth(1),
                  icon: const Icon(Icons.chevron_right_rounded, size: 22),
                  color: pal.text,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.spaceMD,
              AppTheme.space2XS,
              AppTheme.spaceMD,
              AppTheme.spaceLG,
            ),
            child: Column(
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _monthStatCell(
                          theme,
                          pal,
                          icon: Icons.local_fire_department_rounded,
                          iconColor: streak > 0 ? pal.coral : pal.textMuted,
                          value: '$streak',
                          label: 'DAY STREAK',
                          sub: best > 0
                              ? 'Best $best this month'
                              : 'Train today to start',
                        ),
                      ),
                      _vd(pal),
                      Expanded(
                        child: _monthStatCell(
                          theme,
                          pal,
                          icon: Icons.fitness_center_rounded,
                          iconColor:
                              trained > 0 ? pal.accentText : pal.textMuted,
                          value: '$trained',
                          label: 'DAYS TRAINED',
                          sub: 'of $elapsed ${elapsed == 1 ? 'day' : 'days'}',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppTheme.spaceMD),
                Row(
                  children: [
                    Text(
                      'CONSISTENCY',
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 1.1,
                        color: pal.textMuted,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${(pct * 100).round()}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: pal.mint,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                GradientBar(
                  progress: pct,
                  height: 6,
                  colors: [pal.mint.withValues(alpha: 0.65), pal.mint],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _monthStatCell(
    ThemeData theme,
    HitPalette pal, {
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
    required String sub,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: iconColor),
              const SizedBox(width: 6),
              Text(
                value,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                  color: pal.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: pal.textMuted,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              color: pal.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyRow(
    ThemeData theme,
    HitPalette pal, {
    required IconData icon,
    required String text,
    bool hasAction = false,
  }) {
    return Row(
      children: [
        Icon(icon, size: 20, color: pal.textMuted),
        const SizedBox(width: AppTheme.spaceMD),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: pal.textMuted,
              height: 1.4,
            ),
          ),
        ),
        if (hasAction) ...[
          const SizedBox(width: AppTheme.spaceXS),
          Icon(Icons.chevron_right_rounded, size: 18, color: pal.textMuted),
        ],
      ],
    );
  }

  Widget _deltaPill(ThemeData theme, HitPalette pal, double delta) {
    final isUp = delta >= 0;
    final color = isUp ? pal.coral : pal.mint;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isUp ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 3),
          Text(
            '${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(1)} kg',
            style: theme.textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _compactMacro(
    ThemeData theme,
    HitPalette pal,
    String label,
    double value,
    int goal,
    Color color,
  ) {
    final progress = goal > 0 ? (value / goal).clamp(0.0, 1.0) : 0.0;
    return Column(
      children: [
        Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: pal.textMuted,
              ),
            ),
            const Spacer(),
            Text(
              '${_trim(value)} / $goal g',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: pal.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        GradientBar(
          progress: progress,
          height: 5,
          colors: [color.withValues(alpha: 0.65), color],
        ),
      ],
    );
  }

  Widget _vd(HitPalette pal) => Container(
        width: 1,
        margin: const EdgeInsets.symmetric(vertical: 14),
        color: pal.hairline,
      );

  Widget _cell(
    HitPalette pal,
    String value,
    String label, {
    bool accent = false,
  }) {
    final theme = Theme.of(context);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: accent ? pal.accentText : pal.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 9.5,
                letterSpacing: 1.0,
                color: pal.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _trim(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  String _fmtMins(int m) => m >= 60 ? '${m ~/ 60}h ${m % 60}m' : '${m}m';

  String _fmtDistance(double meters) => meters >= 1000
      ? '${(meters / 1000).toStringAsFixed(1)}km'
      : '${meters.round()}m';
}

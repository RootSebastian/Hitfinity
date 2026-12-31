import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/exercise_catalog.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../models/workout_draft.dart';
import '../services/hit_settings.dart';
import '../theme/app_theme.dart';
import '../theme/aurora_background.dart';
import '../theme/glass_card.dart';
import '../widgets/hit_widgets.dart';
import 'active_workout_screen.dart';
import 'plan_screen.dart';
import 'readiness_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onOpenTab});

  final ValueChanged<int>? onOpenTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final Stream<List<WorkoutSessionWithSets>> _workoutsStream =
      DatabaseProvider.instance.watchAllWorkouts();

  late final Stream<List<ScheduledExerciseRow>> _todayPlanStream =
      DatabaseProvider.instance.watchScheduledForDay(DateTime.now().weekday);

  int _tab = 0;
  WorkoutDraft? _draft;
  StreamSubscription<WorkoutDraft?>? _draftSub;
  Timer? _draftTick;

  @override
  void initState() {
    super.initState();
    _draftSub = DatabaseProvider.instance.watchWorkoutDraft().listen((d) {
      if (mounted) {
        setState(() => _draft = d);
        _syncTicker();
      }
    });
  }

  @override
  void dispose() {
    _draftSub?.cancel();
    _draftTick?.cancel();
    super.dispose();
  }

  void _syncTicker() {
    if (_draft != null && _draftTick == null) {
      _draftTick = Timer.periodic(const Duration(seconds: 15), (_) {
        if (mounted) setState(() {});
      });
    } else if (_draft == null && _draftTick != null) {
      _draftTick?.cancel();
      _draftTick = null;
    }
  }

  String _fmtElapsed(Duration d) {
    if (d.inHours > 0) {
      return '${d.inHours}h ${d.inMinutes.remainder(60).toString().padLeft(2, '0')}m';
    }
    return '${d.inMinutes}m';
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);

    return Scaffold(
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              ScreenTitle(
                'Train',
                subtitle: DateFormat('EEEE, MMMM d')
                    .format(DateTime.now())
                    .toUpperCase(),
                trailing: _draft != null
                    ? GestureDetector(
                        onTap: _resumeWorkout,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: pal.accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: pal.accentText,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'LIVE',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  color: pal.accentText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: AppTheme.spaceXS),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceLG),
                child: SegmentSwitch(
                  options: const ['Sessions', 'Plan', 'Readiness'],
                  index: _tab,
                  onChanged: (i) => setState(() => _tab = i),
                ),
              ),
              const SizedBox(height: AppTheme.spaceSM),
              Expanded(
                child: switch (_tab) {
                  0 => _buildSessionsTab(context),
                  1 => _buildPlanTab(context),
                  _ => _buildReadinessTab(context),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlanTab(BuildContext context) {
    return ListView(
      key: const ValueKey('train-plan'),
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceLG,
        AppTheme.spaceSM,
        AppTheme.spaceLG,
        112,
      ),
      children: [
        PlanScreen(
          embedded: true,
          onOpenTab: widget.onOpenTab,
        ),
      ],
    );
  }

  Widget _buildReadinessTab(BuildContext context) {
    return ListView(
      key: const ValueKey('train-readiness'),
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceLG,
        AppTheme.spaceSM,
        AppTheme.spaceLG,
        112,
      ),
      children: const [
        ReadinessScreen(embedded: true),
      ],
    );
  }

  Widget _buildSessionsTab(BuildContext context) {
    final pal = AppTheme.paletteOf(context);

    return StreamBuilder<List<WorkoutSessionWithSets>>(
      key: const ValueKey('train-sessions'),
      stream: _workoutsStream,
      builder: (context, snapshot) {
        final workouts = snapshot.data ?? [];

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.spaceLG,
                AppTheme.spaceSM,
                AppTheme.spaceLG,
                0,
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GlassCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.spaceSM,
                        vertical: AppTheme.spaceMD,
                      ),
                      child: _WeekStrip(workouts: workouts),
                    ),
                    const SizedBox(height: AppTheme.spaceMD),
                    _WeekSummaryBar(workouts: workouts),
                    const SizedBox(height: AppTheme.spaceMD),
                    if (_draft != null)
                      _ResumeCard(
                        draft: _draft!,
                        onResume: _resumeWorkout,
                        onDiscard: _discardWorkout,
                        fmtElapsed: _fmtElapsed,
                      )
                    else
                      _StartButton(onTap: _startNewWorkout),
                    if (_draft == null)
                      StreamBuilder<List<ScheduledExerciseRow>>(
                        stream: _todayPlanStream,
                        builder: (context, planSnap) {
                          final planned = planSnap.data ?? [];
                          if (planned.isEmpty) return const SizedBox.shrink();
                          return Padding(
                            padding:
                                const EdgeInsets.only(top: AppTheme.spaceMD),
                            child: _TodaySplitBanner(
                              items: planned,
                              onStart: _startNewWorkout,
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: AppTheme.spaceMD),
                    _ReadinessLinkCard(
                      hasData: workouts.isNotEmpty,
                      onTap: () {
                        HitHaptics.selectionClick();
                        setState(() => _tab = 2);
                      },
                    ),
                  ],
                ),
              ),
            ),
            if (workouts.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppTheme.spaceLG,
                    AppTheme.spaceXL,
                    AppTheme.spaceLG,
                    112,
                  ),
                  child: _EmptyState(),
                ),
              )
            else ...[
              SliverPadding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceLG),
                sliver: SliverToBoxAdapter(
                  child: SectionHeader(
                    'RECENT SESSIONS',
                    trailing: Text(
                      '${workouts.length}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: pal.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.spaceLG,
                  0,
                  AppTheme.spaceLG,
                  112,
                ),
                sliver: SliverList.builder(
                  itemCount: workouts.length > 15 ? 15 : workouts.length,
                  itemBuilder: (_, i) => _SessionCard(
                    session: workouts[i],
                    onEdit: () => _editWorkout(workouts[i]),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Future<void> _startNewWorkout() async {
    HitHaptics.mediumImpact();
    final result = await Navigator.push<WorkoutResult>(
      context,
      MaterialPageRoute(builder: (_) => const ActiveWorkoutScreen()),
    );
    await _saveResult(result);
  }

  Future<void> _resumeWorkout() async {
    HitHaptics.mediumImpact();
    final result = await Navigator.push<WorkoutResult>(
      context,
      MaterialPageRoute(builder: (_) => const ActiveWorkoutScreen()),
    );
    await _saveResult(result);
  }

  Future<void> _saveResult(WorkoutResult? result) async {
    if (result == null || !mounted) return;
    await DatabaseProvider.instance.insertWorkoutWithSets(
      startTime: result.startTime,
      duration: result.duration,
      sets: result.sets,
    );
    if (mounted) HitHaptics.heavyImpact();
  }

  Future<void> _discardWorkout() async {
    HitHaptics.lightImpact();
    await DatabaseProvider.instance.clearWorkoutDraft();
  }

  Future<void> _editWorkout(WorkoutSessionWithSets session) async {
    HitHaptics.selectionClick();
    final result = await Navigator.push<WorkoutResult>(
      context,
      MaterialPageRoute(
        builder: (_) => ActiveWorkoutScreen(editingSession: session),
      ),
    );
    if (result == null || !mounted) return;
    await DatabaseProvider.instance.updateWorkoutSets(
      sessionId: session.id,
      sets: result.sets,
    );
    if (mounted) HitHaptics.mediumImpact();
  }
}

class _WeekStrip extends StatelessWidget {
  final List<WorkoutSessionWithSets> workouts;
  const _WeekStrip({required this.workouts});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = today.subtract(Duration(days: today.weekday - 1));

    final trainedDays = <int>{};
    for (final w in workouts) {
      final i = w.startTime.difference(weekStart).inDays;
      if (i >= 0 && i < 7) trainedDays.add(i);
    }

    return WeekStrip(
      weekStart: weekStart,
      today: now,
      markedDays: trainedDays,
    );
  }
}

class _WeekSummaryBar extends StatelessWidget {
  final List<WorkoutSessionWithSets> workouts;
  const _WeekSummaryBar({required this.workouts});

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = today.subtract(Duration(days: today.weekday - 1));

    final week =
        workouts.where((w) => !w.startTime.isBefore(weekStart)).toList();

    int sets = 0;
    double? heaviest;
    for (final w in week) {
      sets += w.sets.length;
      for (final s in w.sets) {
        final wt = s.setLog.weightKg;
        if (wt != null && wt > 0 && (heaviest == null || wt > heaviest)) {
          heaviest = wt;
        }
      }
    }

    final topKg = heaviest != null
        ? (heaviest == heaviest.roundToDouble()
            ? '${heaviest.round()} kg'
            : '${heaviest.toStringAsFixed(1)} kg')
        : '—';

    return GlassCard(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          children: [
            _cell(pal, '${week.length}', 'SESSIONS', accent: true),
            _divider(pal),
            _cell(pal, '$sets', 'SETS'),
            _divider(pal),
            _cell(pal, topKg, 'TOP LIFT'),
          ],
        ),
      ),
    );
  }

  Widget _divider(HitPalette pal) => Container(
        width: 1,
        margin: const EdgeInsets.symmetric(vertical: 12),
        color: pal.hairline,
      );

  Widget _cell(HitPalette pal, String val, String label, {bool accent = false}) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Column(
          children: [
            Text(
              val,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: accent ? pal.accentText : pal.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
                color: pal.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TodaySplitBanner extends StatelessWidget {
  const _TodaySplitBanner({required this.items, required this.onStart});

  final List<ScheduledExerciseRow> items;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final names = items.map((e) => e.exerciseName).take(3).join(' · ');
    final extra = items.length > 3 ? ' +${items.length - 3}' : '';

    return GlassCard(
      onTap: onStart,
      accentBarColor: pal.mint,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spaceMD,
        vertical: 13,
      ),
      child: Row(
        children: [
          Icon(Icons.event_note_rounded, size: 18, color: pal.mint),
          const SizedBox(width: AppTheme.spaceSM),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "TODAY'S SPLIT · ${items.length} EXERCISES",
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: pal.mint,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$names$extra',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: pal.text,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 18, color: pal.textMuted),
        ],
      ),
    );
  }
}

class _ReadinessLinkCard extends StatelessWidget {
  const _ReadinessLinkCard({required this.hasData, required this.onTap});

  final bool hasData;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spaceMD,
        vertical: 13,
      ),
      child: Row(
        children: [
          Icon(Icons.monitor_heart_outlined, size: 19, color: pal.accentText),
          const SizedBox(width: AppTheme.spaceSM),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Readiness & muscle freshness',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: pal.text,
                  ),
                ),
                Text(
                  hasData
                      ? 'View form curve, fatigue load & target muscle map'
                      : 'Unlocks automatically after your first session',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: pal.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 18, color: pal.textMuted),
        ],
      ),
    );
  }
}

class _ResumeCard extends StatelessWidget {
  final WorkoutDraft draft;
  final VoidCallback onResume;
  final VoidCallback onDiscard;
  final String Function(Duration) fmtElapsed;

  const _ResumeCard({
    required this.draft,
    required this.onResume,
    required this.onDiscard,
    required this.fmtElapsed,
  });

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final elapsed = DateTime.now().difference(draft.startTime);

    return GlassCard(
      glow: true,
      onTap: onResume,
      accentBarColor: pal.accent,
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceMD,
        14,
        AppTheme.spaceXS,
        14,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SESSION IN PROGRESS',
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w800,
                    color: pal.accentText,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      fmtElapsed(elapsed),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        color: pal.text,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${draft.sets.length} sets · tap to resume',
                      style: TextStyle(
                        fontSize: 12,
                        color: pal.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.close_rounded, size: 18, color: pal.textMuted),
            onPressed: onDiscard,
            tooltip: 'Discard session',
          ),
        ],
      ),
    );
  }
}

class _StartButton extends StatelessWidget {
  final VoidCallback onTap;
  const _StartButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return Material(
      color: pal.accent,
      borderRadius: BorderRadius.circular(AppTheme.radiusLG),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLG),
            child: Row(
              children: [
                Icon(Icons.play_arrow_rounded, color: pal.onAccent, size: 22),
                const SizedBox(width: AppTheme.spaceXS),
                Text(
                  'Start Workout',
                  style: TextStyle(
                    color: pal.onAccent,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    letterSpacing: 0.2,
                  ),
                ),
                const Spacer(),
                Icon(Icons.arrow_forward_rounded, color: pal.onAccent, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return GlassCard(
      child: Row(
        children: [
          Icon(Icons.fitness_center_rounded, size: 22, color: pal.textMuted),
          const SizedBox(width: AppTheme.spaceMD),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No workouts logged yet',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: pal.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Tap Start Workout above to log your first session.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: pal.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  final WorkoutSessionWithSets session;
  final VoidCallback onEdit;
  const _SessionCard({required this.session, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final weightsByEx = <String, List<double>>{};
    final dotsByEx = <String, Color>{};
    final order = <String>[];
    for (final s in session.sets) {
      final n = s.exercise.name;
      if (!order.contains(n)) {
        order.add(n);
        dotsByEx[n] = ExerciseCatalog.colorFor(s.exercise.muscleGroup);
      }
      final w = s.setLog.weightKg;
      if (w != null && w > 0) {
        weightsByEx.putIfAbsent(n, () => []).add(w);
      }
    }

    var reps = 0;
    for (final s in session.sets) {
      reps += s.setLog.reps;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.spaceSM),
      child: Dismissible(
        key: ValueKey('workout-${session.id}'),
        direction: DismissDirection.endToStart,
        onDismissed: (_) {
          HitHaptics.mediumImpact();
          DatabaseProvider.instance.deleteWorkout(session.id);
        },
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 24),
          decoration: BoxDecoration(
            color: pal.coral,
            borderRadius: BorderRadius.circular(AppTheme.radiusXL),
          ),
          child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
        ),
        child: GlassCard(
          onTap: onEdit,
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.spaceMD,
                  14,
                  AppTheme.spaceMD,
                  12,
                ),
                child: Row(
                  children: [
                    Text(
                      DateFormat('EEE, MMM d').format(session.startTime),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: pal.text,
                      ),
                    ),
                    const SizedBox(width: AppTheme.spaceXS),
                    Text(
                      '· ${DateFormat('HH:mm').format(session.startTime)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: pal.textMuted,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: pal.surfaceAlt,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: pal.hairline),
                      ),
                      child: Text(
                        '${session.duration.inMinutes}m',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: pal.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: AppTheme.spaceXS),
                    Icon(
                      Icons.edit_outlined,
                      size: 15,
                      color: pal.textMuted,
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: pal.hairline),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.spaceMD,
                  vertical: 12,
                ),
                child: Column(
                  children: [
                    for (final name in order.take(3))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: dotsByEx[name],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: pal.textMuted,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _w(weightsByEx[name]),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: pal.text,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (order.length > 3)
                      Padding(
                        padding: const EdgeInsets.only(left: 15),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '+${order.length - 3} more',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: pal.textMuted,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Divider(height: 1, color: pal.hairline),
              IntrinsicHeight(
                child: Row(
                  children: [
                    _mini(pal, '${order.length}', 'EXERCISES'),
                    _vd(pal),
                    _mini(pal, '${session.sets.length}', 'SETS'),
                    _vd(pal),
                    _mini(pal, '$reps', 'REPS'),
                    _vd(pal),
                    _mini(pal, '${session.duration.inMinutes}m', 'TIME'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _w(List<double>? ws) => (ws == null || ws.isEmpty)
      ? 'bodyweight'
      : '${ws.map(_f).join(' · ')} kg';

  String _f(double w) =>
      w == w.roundToDouble() ? w.round().toString() : w.toStringAsFixed(1);

  Widget _vd(HitPalette pal) => Container(
        width: 1,
        margin: const EdgeInsets.symmetric(vertical: 8),
        color: pal.hairline,
      );

  Widget _mini(HitPalette pal, String v, String l) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Column(
          children: [
            Text(
              v,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: pal.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              l,
              style: TextStyle(
                fontSize: 8.5,
                letterSpacing: 1.0,
                color: pal.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

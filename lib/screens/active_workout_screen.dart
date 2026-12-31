import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../data/exercise_catalog.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../models/models.dart';
import '../models/workout_draft.dart';
import '../services/hit_settings.dart';
import '../theme/app_theme.dart';
import '../theme/glass_card.dart';
import '../widgets/exercise_demo_sheet.dart';
import '../widgets/exercise_library.dart';
import '../widgets/hit_widgets.dart';

class ActiveWorkoutScreen extends StatefulWidget {
  final WorkoutSessionWithSets? editingSession;

  const ActiveWorkoutScreen({super.key, this.editingSession});

  @override
  State<ActiveWorkoutScreen> createState() => _ActiveWorkoutScreenState();
}

class _ActiveWorkoutScreenState extends State<ActiveWorkoutScreen> {
  bool get _isEditing => widget.editingSession != null;

  late DateTime _startTime;

  final List<SetLog> _sets = [];
  final Set<String> _expandedExercises = {};
  Timer? _timer;
  final ValueNotifier<Duration> _elapsedNotifier = ValueNotifier(Duration.zero);
  Duration get _elapsed => _elapsedNotifier.value;
  DateTime? _lastSetAt;

  List<ScheduledExerciseRow> _todayPlan = [];
  StreamSubscription<List<ScheduledExerciseRow>>? _planSub;

  @override
  void initState() {
    super.initState();

    if (_isEditing) {
      final s = widget.editingSession!;
      _startTime = s.startTime;
      _elapsedNotifier.value = s.duration;
      for (final item in s.sets) {
        _sets.add(SetLog(
          exercise: ExerciseCatalog.exerciseByName(item.exercise.name),
          setNumber: item.setLog.setNumber,
          reps: item.setLog.reps,
          weightKg: item.setLog.weightKg,
        ));
      }
      if (_sets.isNotEmpty) {
        _expandedExercises.add(_sets.first.exercise.name);
      }
    } else {
      _startTime = DateTime.now();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          _elapsedNotifier.value = DateTime.now().difference(_startTime);
        }
      });

      _planSub = DatabaseProvider.instance
          .watchScheduledForDay(DateTime.now().weekday)
          .listen((rows) {
        if (mounted) setState(() => _todayPlan = rows);
      });

      _loadDraft();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _elapsedNotifier.dispose();
    _planSub?.cancel();
    super.dispose();
  }

  Future<void> _loadDraft() async {
    final draft = await DatabaseProvider.instance.getWorkoutDraft();
    if (!mounted || draft == null || draft.sets.isEmpty) return;
    _elapsedNotifier.value = DateTime.now().difference(draft.startTime);
    setState(() {
      _startTime = draft.startTime;
      _sets
        ..clear()
        ..addAll(draft.sets.map((d) => SetLog(
              exercise: ExerciseCatalog.exerciseByName(d.exerciseName),
              setNumber: d.setNumber,
              reps: d.reps,
              weightKg: d.weightKg,
            )));
    });
  }

  Future<void> _persistDraft() async {
    if (_isEditing) return;
    final db = DatabaseProvider.instance;
    if (_sets.isEmpty) {
      await db.clearWorkoutDraft();
      return;
    }
    await db.saveWorkoutDraft(WorkoutDraft(
      startTime: _startTime,
      sets: _sets
          .map((s) => DraftSet(
                exerciseName: s.exercise.name,
                setNumber: s.setNumber,
                reps: s.reps,
                weightKg: s.weightKg,
              ))
          .toList(),
    ));
  }

  String _fmtClock(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inHours > 0) {
      final h = d.inHours.toString().padLeft(2, '0');
      return '$h:$m:$s';
    }
    return '$m:$s';
  }

  String get _formattedElapsed => _fmtClock(_elapsed);

  double? get _maxWeight {
    double? max;
    for (final s in _sets) {
      final w = s.weightKg;
      if (w != null && w > 0 && (max == null || w > max)) {
        max = w;
      }
    }
    return max;
  }

  Map<String, int> get _doneCounts {
    final counts = <String, int>{};
    for (final s in _sets) {
      counts[s.exercise.name] = (counts[s.exercise.name] ?? 0) + 1;
    }
    return counts;
  }

  Map<String, List<SetLog>> get _setsByExercise {
    final map = <String, List<SetLog>>{};
    for (final s in _sets) {
      map.putIfAbsent(s.exercise.name, () => []).add(s);
    }
    return map;
  }

  int get _planRemaining {
    var n = 0;
    for (final p in _todayPlan) {
      if ((_doneCounts[p.exerciseName] ?? 0) == 0) {
        n++;
      }
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildHeader(pal),
            _buildSessionHud(pal),
            Expanded(
              child: ListView(
                padding: EdgeInsets.only(
                  bottom: AppTheme.spaceXL + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  if (!_isEditing && _todayPlan.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.spaceMD,
                      ),
                      child: SectionHeader(
                        "TODAY'S SPLIT",
                        trailing: Text(
                          _planRemaining > 0
                              ? '$_planRemaining left'
                              : 'All done',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: _planRemaining == 0
                                ? pal.mint
                                : pal.textMuted,
                          ),
                        ),
                      ),
                    ),
                    _buildPlanChips(pal),
                  ],
                  if (_sets.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.spaceMD,
                      ),
                      child: SectionHeader(
                        _isEditing ? 'SESSION EXERCISES' : 'LOGGED EXERCISES',
                        trailing: Text(
                          '${_setsByExercise.length} done',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: pal.textMuted,
                          ),
                        ),
                      ),
                    ),
                    ..._buildTodayCards(pal),
                  ] else
                    _buildFirstSetHint(pal),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.spaceMD,
                    ),
                    child: SectionHeader(
                      'EXERCISE LIBRARY',
                      trailing: Text(
                        'Tap to log',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: pal.textMuted,
                        ),
                      ),
                    ),
                  ),
                  ExerciseLibrary(
                    doneCounts: _doneCounts,
                    onSelect: (ex) => _showLogSetSheet(ex),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(HitPalette pal) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceMD,
        AppTheme.spaceSM,
        AppTheme.spaceMD,
        0,
      ),
      child: Row(
        children: [
          if (_isEditing) ...[
            Material(
              color: pal.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                side: BorderSide(color: pal.hairline),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.of(context).maybePop(),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(
                    Icons.arrow_back_rounded,
                    size: 19,
                    color: pal.text,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppTheme.spaceSM),
          ] else ...[
            Material(
              color: pal.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                side: BorderSide(color: pal.hairline),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _confirmDiscard,
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(
                    Icons.close_rounded,
                    size: 19,
                    color: pal.textMuted,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppTheme.spaceSM),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isEditing ? 'Edit Session' : 'Active Workout',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: pal.text,
                  ),
                ),
                Text(
                  _isEditing
                      ? DateFormat('EEE, MMM d · HH:mm').format(_startTime)
                      : 'Draft saves automatically',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: pal.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppTheme.spaceSM),
          FilledButton(
            onPressed: _sets.isEmpty ? null : _confirmFinish,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 18),
            ),
            child: Text(
              _isEditing ? 'Save' : 'Finish',
              style: const TextStyle(fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionHud(HitPalette pal) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceMD,
        AppTheme.spaceMD,
        AppTheme.spaceMD,
        0,
      ),
      child: GlassCard(
        glow: !_isEditing,
        accentBarColor: _isEditing ? null : pal.accent,
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.spaceMD,
                16,
                AppTheme.spaceMD,
                14,
              ),
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isEditing ? 'DURATION' : 'ELAPSED',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                          color: pal.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      ValueListenableBuilder<Duration>(
                        valueListenable: _elapsedNotifier,
                        builder: (_, elapsed, _) => Text(
                          _fmtClock(elapsed),
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1,
                            color: pal.text,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  if (_lastSetAt != null && !_isEditing)
                    GestureDetector(
                      onTap: () {
                        HitHaptics.selectionClick();
                        setState(() => _lastSetAt = null);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: pal.surfaceAlt,
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusMD),
                          border: Border.all(color: pal.hairline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'REST',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                                color: pal.mint,
                              ),
                            ),
                            ValueListenableBuilder<Duration>(
                              valueListenable: _elapsedNotifier,
                              builder: (_, _, _) => Text(
                                _fmtClock(DateTime.now().difference(_lastSetAt!)),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: pal.text,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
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
                  _hudStat(pal, '${_sets.length}', 'SETS', accent: true),
                  _hudDivider(pal),
                  _hudStat(pal, '${_setsByExercise.length}', 'EXERCISES'),
                  _hudDivider(pal),
                  _hudStat(
                    pal,
                    '${_sets.fold(0, (a, b) => a + b.reps)}',
                    'REPS',
                  ),
                  _hudDivider(pal),
                  _hudStat(
                    pal,
                    _maxWeight != null ? '${_fmtWeight(_maxWeight!)} kg' : '—',
                    'TOP',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hudDivider(HitPalette pal) => Container(
        width: 1,
        margin: const EdgeInsets.symmetric(vertical: 8),
        color: pal.hairline,
      );

  Widget _hudStat(
    HitPalette pal,
    String value,
    String label, {
    bool accent = false,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: accent ? pal.accentText : pal.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 8.5,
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

  Widget _buildPlanChips(HitPalette pal) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMD),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final item in _todayPlan) _planChip(pal, item),
        ],
      ),
    );
  }

  Widget _planChip(HitPalette pal, ScheduledExerciseRow item) {
    final exercise = ExerciseCatalog.exerciseByName(item.exerciseName);
    final done = _doneCounts[exercise.name] ?? 0;
    final color = ExerciseCatalog.colorFor(exercise.muscleGroup);
    final isDone = done > 0;

    return InkWell(
      borderRadius: BorderRadius.circular(AppTheme.radiusMD),
      onTap: () {
        HitHaptics.lightImpact();
        _showLogSetSheet(exercise);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isDone ? pal.accent.withValues(alpha: 0.14) : pal.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusMD),
          border: Border.all(
            color: isDone
                ? pal.accentText.withValues(alpha: 0.5)
                : pal.hairline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              exercise.icon,
              size: 15,
              color: isDone ? pal.accentText : color,
            ),
            const SizedBox(width: 7),
            Text(
              exercise.name,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: isDone ? pal.accentText : pal.text,
              ),
            ),
            if (isDone) ...[
              const SizedBox(width: 6),
              Icon(Icons.check_rounded, size: 13, color: pal.accentText),
              const SizedBox(width: 2),
              Text(
                '$done',
                style: TextStyle(
                  fontSize: 11,
                  color: pal.accentText,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFirstSetHint(HitPalette pal) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceMD,
        AppTheme.spaceMD,
        AppTheme.spaceMD,
        0,
      ),
      child: GlassCard(
        child: Row(
          children: [
            Icon(Icons.touch_app_rounded, color: pal.accentText, size: 22),
            const SizedBox(width: AppTheme.spaceMD),
            Expanded(
              child: Text(
                _isEditing
                    ? 'All sets removed. Pick an exercise below to rebuild.'
                    : 'Tap a scheduled exercise above or pick one from the library below to log your first set.',
                style: TextStyle(
                  fontSize: 13,
                  color: pal.textMuted,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildTodayCards(HitPalette pal) {
    final byExercise = _setsByExercise;

    final order = <String>[];
    for (final s in _sets) {
      if (!order.contains(s.exercise.name)) {
        order.add(s.exercise.name);
      }
    }

    return order.map((name) {
      final sets = byExercise[name]!;
      final exercise = sets.first.exercise;
      final color = ExerciseCatalog.colorFor(exercise.muscleGroup);
      final isExpanded = _expandedExercises.contains(name);

      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceMD,
          vertical: 4,
        ),
        child: GlassCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(AppTheme.radiusXL),
                onTap: () => setState(() {
                  isExpanded
                      ? _expandedExercises.remove(name)
                      : _expandedExercises.add(name);
                }),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.spaceMD,
                    12,
                    AppTheme.spaceXS,
                    12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusSM),
                        ),
                        child: Icon(exercise.icon, color: color, size: 19),
                      ),
                      const SizedBox(width: AppTheme.spaceSM),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              exercise.name,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: pal.text,
                              ),
                            ),
                            Text(
                              _exerciseWeightsLabel(sets),
                              style: TextStyle(
                                fontSize: 12,
                                color: pal.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.play_circle_outline_rounded,
                          color: pal.textMuted,
                        ),
                        onPressed: () =>
                            showExerciseDemoSheet(context, exercise),
                        tooltip: 'Watch demo',
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.add_circle_outline_rounded,
                          color: pal.accentText,
                        ),
                        onPressed: () => _showLogSetSheet(exercise),
                        tooltip: 'Add set',
                      ),
                      Icon(
                        isExpanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: pal.textMuted,
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
              ),
              if (isExpanded)
                ...sets.map((set) {
                  final globalIndex = _sets.indexOf(set);
                  return Container(
                    margin: const EdgeInsets.only(
                      left: AppTheme.spaceMD,
                      right: AppTheme.spaceMD,
                      bottom: 5,
                    ),
                    decoration: BoxDecoration(
                      color: pal.surfaceAlt,
                      borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                      onTap: () => _showLogSetSheet(
                        set.exercise,
                        editingSet: set,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.spaceSM,
                          vertical: 2,
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 28,
                              child: Text(
                                '${set.setNumber}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: color,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                set.weightKg != null && set.weightKg! > 0
                                    ? '${set.reps} reps × ${_fmtWeight(set.weightKg!)} kg'
                                    : '${set.reps} reps',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: pal.text,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: pal.textMuted,
                              ),
                              onPressed: () => _removeSet(globalIndex),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              if (isExpanded) const SizedBox(height: AppTheme.spaceXS),
            ],
          ),
        ),
      );
    }).toList();
  }

  String _exerciseWeightsLabel(List<SetLog> sets) {
    final weights = sets
        .map((s) => s.weightKg)
        .whereType<double>()
        .where((w) => w > 0)
        .toList();
    final prefix = '${sets.length} ${sets.length == 1 ? 'set' : 'sets'} · ';
    if (weights.isEmpty) return '${prefix}bodyweight';
    return '$prefix${weights.map(_fmtWeight).join(', ')} kg';
  }

  String _fmtWeight(double w) =>
      w == w.roundToDouble() ? w.round().toString() : w.toStringAsFixed(1);

  void _removeSet(int index) {
    setState(() => _sets.removeAt(index));
    _renumberSets();
    _persistDraft();
  }

  void _renumberSets() {
    final counters = <String, int>{};
    final updated = <SetLog>[];
    for (final set in _sets) {
      counters[set.exercise.name] = (counters[set.exercise.name] ?? 0) + 1;
      updated.add(SetLog(
        exercise: set.exercise,
        setNumber: counters[set.exercise.name]!,
        reps: set.reps,
        weightKg: set.weightKg,
      ));
    }
    _sets
      ..clear()
      ..addAll(updated);
  }

  Future<void> _showLogSetSheet(
    Exercise exercise, {
    SetLog? editingSet,
  }) async {
    final repsCtrl = TextEditingController();
    final weightCtrl = TextEditingController();

    if (editingSet != null) {
      repsCtrl.text = editingSet.reps.toString();
      if (editingSet.weightKg != null) {
        weightCtrl.text = _fmtWeight(editingSet.weightKg!);
      }
    } else {
      final lastSets =
          _sets.where((s) => s.exercise.name == exercise.name).toList();
      if (lastSets.isNotEmpty) {
        repsCtrl.text = lastSets.last.reps.toString();
        if (lastSets.last.weightKg != null) {
          weightCtrl.text = _fmtWeight(lastSets.last.weightKg!);
        }
      } else {
        repsCtrl.text = '10';
      }
    }

    final setLog = await showModalBottomSheet<SetLog>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final pal = AppTheme.paletteOf(sheetContext);
        final color = ExerciseCatalog.colorFor(exercise.muscleGroup);
        final nextNum = editingSet != null
            ? editingSet.setNumber
            : _sets.where((s) => s.exercise.name == exercise.name).length + 1;

        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            void bumpReps(int delta) {
              final cur = int.tryParse(repsCtrl.text) ?? 0;
              final next = (cur + delta).clamp(1, 999);
              repsCtrl.text = '$next';
              HitHaptics.selectionClick();
              setSheetState(() {});
            }

            void bumpWeight(double delta) {
              final cur = double.tryParse(weightCtrl.text) ?? 0;
              final next = (cur + delta).clamp(0.0, 999.0);
              weightCtrl.text = _fmtWeight(next);
              HitHaptics.selectionClick();
              setSheetState(() {});
            }

            return Container(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
              ),
              decoration: BoxDecoration(
                color: pal.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppTheme.radius2XL),
                ),
                border: Border(top: BorderSide(color: pal.hairline)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.spaceLG,
                    AppTheme.spaceSM,
                    AppTheme.spaceLG,
                    AppTheme.spaceLG,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(
                            bottom: AppTheme.spaceMD,
                          ),
                          decoration: BoxDecoration(
                            color: pal.track,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.14),
                              borderRadius:
                                  BorderRadius.circular(AppTheme.radiusSM),
                            ),
                            child: Icon(exercise.icon, color: color, size: 20),
                          ),
                          const SizedBox(width: AppTheme.spaceSM),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  exercise.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: pal.text,
                                  ),
                                ),
                                Text(
                                  'Set $nextNum · ${exercise.type.label}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: pal.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.close_rounded, color: pal.textMuted),
                            onPressed: () => Navigator.pop(sheetContext),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppTheme.spaceLG),
                      Row(
                        children: [
                          _stepBtn(
                            pal,
                            Icons.remove_rounded,
                            () => bumpReps(-1),
                          ),
                          const SizedBox(width: AppTheme.spaceXS),
                          Expanded(
                            child: TextField(
                              controller: repsCtrl,
                              textAlign: TextAlign.center,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: pal.text,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Reps',
                              ),
                            ),
                          ),
                          const SizedBox(width: AppTheme.spaceXS),
                          _stepBtn(
                            pal,
                            Icons.add_rounded,
                            () => bumpReps(1),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppTheme.spaceXS),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        alignment: WrapAlignment.center,
                        children: [
                          for (final preset in [5, 8, 10, 12, 15])
                            HitChip(
                              label: '$preset',
                              selected: repsCtrl.text == '$preset',
                              onTap: () {
                                repsCtrl.text = '$preset';
                                setSheetState(() {});
                              },
                            ),
                        ],
                      ),
                      if (exercise.allowsWeightEntry) ...[
                        const SizedBox(height: AppTheme.spaceMD),
                        Row(
                          children: [
                            _stepBtn(
                              pal,
                              Icons.remove_rounded,
                              () => bumpWeight(-2.5),
                            ),
                            const SizedBox(width: AppTheme.spaceXS),
                            Expanded(
                              child: TextField(
                                controller: weightCtrl,
                                textAlign: TextAlign.center,
                                autofocus: editingSet == null &&
                                    weightCtrl.text.isEmpty,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'^\d*\.?\d*'),
                                  ),
                                ],
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: pal.text,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                                decoration: InputDecoration(
                                  labelText: exercise.weightLabel,
                                  hintText: '0',
                                ),
                              ),
                            ),
                            const SizedBox(width: AppTheme.spaceXS),
                            _stepBtn(
                              pal,
                              Icons.add_rounded,
                              () => bumpWeight(2.5),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: AppTheme.spaceLG),
                      FilledButton(
                        onPressed: () {
                          final reps = int.tryParse(repsCtrl.text);
                          final weight = double.tryParse(weightCtrl.text);

                          if (reps == null || reps <= 0) {
                            ScaffoldMessenger.of(sheetContext).showSnackBar(
                              const SnackBar(
                                content: Text('Enter valid reps'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                            return;
                          }

                          Navigator.pop(
                            sheetContext,
                            SetLog(
                              exercise: exercise,
                              setNumber: nextNum,
                              reps: reps,
                              weightKg: exercise.allowsWeightEntry
                                  ? (weight ?? 0)
                                  : null,
                            ),
                          );
                        },
                        child: Text(
                          editingSet != null ? 'Update Set' : 'Log Set',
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

    if (setLog != null && mounted) {
      HitHaptics.mediumImpact();
      setState(() {
        if (editingSet != null) {
          final idx = _sets.indexOf(editingSet);
          if (idx >= 0) _sets[idx] = setLog;
        } else {
          _sets.add(setLog);
          _expandedExercises.add(exercise.name);
          _lastSetAt = DateTime.now();
        }
      });
      _persistDraft();
    }
    repsCtrl.dispose();
    weightCtrl.dispose();
  }

  Widget _stepBtn(HitPalette pal, IconData icon, VoidCallback onTap) {
    return Material(
      color: pal.surfaceAlt,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusMD),
        side: BorderSide(color: pal.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 52,
          child: Icon(icon, size: 20, color: pal.text),
        ),
      ),
    );
  }

  void _confirmDiscard() {
    final pal = AppTheme.paletteOf(context);
    HitHaptics.mediumImpact();
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard session?'),
        content: Text(
          _sets.isEmpty
              ? 'Exit the workout screen? Nothing was logged.'
              : 'This session and its ${_sets.length} sets will be deleted.\nThe timer stops.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Keep going'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: pal.coral,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(dialogContext);
              await DatabaseProvider.instance.clearWorkoutDraft();
              if (mounted) Navigator.pop(context);
            },
            child: const Text('Discard'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmFinish() async {
    final setCount = _sets.length;
    final exerciseCount = _setsByExercise.length;
    final totalReps = _sets.fold(0, (a, b) => a + b.reps);
    final heaviestText = _maxWeight != null
        ? ' · heaviest ${_fmtWeight(_maxWeight!)} kg'
        : '';

    final db = DatabaseProvider.instance;
    final newSets = <NewSetLog>[];
    for (final set in _sets) {
      final exerciseId = await db.exerciseIdByName(set.exercise.name);
      newSets.add(NewSetLog(
        exerciseId: exerciseId,
        setNumber: set.setNumber,
        reps: set.reps,
        weightKg: set.weightKg,
      ));
    }

    if (!mounted) return;

    HitHaptics.mediumImpact();

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_isEditing ? 'Save changes?' : 'Finish workout?'),
        content: Text(
          '$setCount sets · $exerciseCount exercises\n'
          '$totalReps reps$heaviestText\n'
          '${_isEditing ? 'Original duration kept: $_formattedElapsed' : 'Duration: $_formattedElapsed'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(_isEditing ? 'Keep editing' : 'Keep logging'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(dialogContext);

              if (!_isEditing) {
                await DatabaseProvider.instance.clearWorkoutDraft();
              }

              if (mounted) {
                Navigator.pop(
                  context,
                  WorkoutResult(
                    startTime: _startTime,
                    duration: _elapsed,
                    sets: newSets,
                    sessionId: widget.editingSession?.id,
                  ),
                );
              }
            },
            child: Text(_isEditing ? 'Save changes' : 'Save & finish'),
          ),
        ],
      ),
    );
  }
}

class WorkoutResult {
  final DateTime startTime;
  final Duration duration;
  final List<NewSetLog> sets;
  final int? sessionId;

  WorkoutResult({
    required this.startTime,
    required this.duration,
    required this.sets,
    this.sessionId,
  });
}

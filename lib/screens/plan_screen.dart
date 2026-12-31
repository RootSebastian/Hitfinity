import 'dart:async';

import 'package:flutter/material.dart';

import '../data/exercise_catalog.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../models/models.dart';
import '../services/hit_settings.dart';
import '../theme/app_theme.dart';
import '../theme/aurora_background.dart';
import '../theme/glass_card.dart';
import '../widgets/exercise_demo_sheet.dart';
import '../widgets/exercise_library.dart';
import '../widgets/hit_widgets.dart';
import 'marathon_screen.dart';

class PlanScreen extends StatefulWidget {
  const PlanScreen({
    super.key,
    this.onOpenTab,
    this.embedded = false,
  });

  /// Lets the race card hop over to the Steps tab, where the
  /// marathon cockpit lives.
  final ValueChanged<int>? onOpenTab;
  final bool embedded;

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  static const _dayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  late int _selectedDay;
  List<ScheduledExerciseRow> _all = [];
  StreamSubscription<List<ScheduledExerciseRow>>? _sub;

  @override
  void initState() {
    super.initState();
    _selectedDay = DateTime.now().weekday;
    _sub = DatabaseProvider.instance.watchAllScheduled().listen((rows) {
      if (mounted) setState(() => _all = rows);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  List<ScheduledExerciseRow> get _items =>
      _all.where((e) => e.dayOfWeek == _selectedDay).toList();

  Set<int> get _plannedDays => {for (final r in _all) r.dayOfWeek};

  void _selectDay(int day) {
    HitHaptics.selectionClick();
    setState(() => _selectedDay = day);
  }

  Future<void> _showExercisePicker() async {
    HitHaptics.mediumImpact();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final pal = AppTheme.paletteOf(sheetContext);

        return Container(
          height: MediaQuery.of(sheetContext).size.height * 0.85,
          decoration: BoxDecoration(
            color: pal.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppTheme.radius2XL),
            ),
            border: Border(top: BorderSide(color: pal.hairline)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: pal.track,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.spaceLG,
                  AppTheme.spaceMD,
                  AppTheme.spaceSM,
                  AppTheme.spaceSM,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _dayNames[_selectedDay - 1],
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              color: pal.text,
                            ),
                          ),
                          Text(
                            'Tap to add or remove from split',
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
              ),
              Expanded(
                child: StreamBuilder<List<ScheduledExerciseRow>>(
                  stream: DatabaseProvider.instance
                      .watchScheduledForDay(_selectedDay),
                  initialData: _items,
                  builder: (context, snap) {
                    final rows = snap.data ?? _items;
                    final counts = {
                      for (final i in rows) i.exerciseName: 1,
                    };
                    return ListView(
                      padding: const EdgeInsets.only(bottom: AppTheme.spaceLG),
                      children: [
                        ExerciseLibrary(
                          doneCounts: counts,
                          onSelect: (exercise) async {
                            HitHaptics.lightImpact();
                            if (counts.containsKey(exercise.name)) {
                              await DatabaseProvider.instance
                                  .deleteScheduledByName(
                                _selectedDay,
                                exercise.name,
                              );
                            } else {
                              await DatabaseProvider.instance
                                  .insertScheduledExercise(
                                dayOfWeek: _selectedDay,
                                exerciseName: exercise.name,
                              );
                            }
                          },
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final today = DateTime.now().weekday;
    final plannedDays = _plannedDays;
    final items = _items;

    final content = <Widget>[
      if (!widget.embedded) ...[
        const ScreenTitle('Plan', subtitle: 'WEEKLY SPLIT'),
        const SizedBox(height: AppTheme.spaceXS),
      ],
      GlassCard(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceSM,
          vertical: AppTheme.spaceMD,
        ),
        child: Row(
          children: [
            for (var d = 1; d <= 7; d++)
              Expanded(
                child: _dayButton(
                  pal: pal,
                  day: d,
                  isToday: d == today,
                  isSelected: d == _selectedDay,
                  hasPlan: plannedDays.contains(d),
                ),
              ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(
          top: AppTheme.spaceLG,
          bottom: AppTheme.spaceMD,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _dayNames[_selectedDay - 1],
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: pal.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    items.isEmpty
                        ? (_selectedDay == today
                            ? 'Nothing scheduled for today'
                            : 'Rest day')
                        : '${items.length} ${items.length == 1 ? 'exercise' : 'exercises'} scheduled',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: pal.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed: _showExercisePicker,
              icon: Icon(
                items.isEmpty ? Icons.add_rounded : Icons.edit_rounded,
                size: 17,
              ),
              label: Text(items.isEmpty ? 'Add' : 'Edit'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
            ),
          ],
        ),
      ),
      ..._buildPlanList(pal, items),
      const SizedBox(height: AppTheme.spaceMD),
      _buildRaceCard(pal),
    ];

    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: content,
      );
    }

    return Scaffold(
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.spaceLG,
              0,
              AppTheme.spaceLG,
              AppTheme.space2XL,
            ),
            children: content,
          ),
        ),
      ),
    );
  }

  Widget _dayButton({
    required HitPalette pal,
    required int day,
    required bool isToday,
    required bool isSelected,
    required bool hasPlan,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _selectDay(day),
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.radiusMD),
              color: isSelected ? pal.accent : pal.surfaceAlt,
              border: Border.all(
                color: isSelected
                    ? Colors.transparent
                    : (isToday
                        ? pal.accentText.withValues(alpha: 0.5)
                        : pal.hairline),
              ),
            ),
            child: Center(
              child: Text(
                _dayLetters[day - 1],
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: isSelected
                      ? pal.onAccent
                      : (isToday ? pal.accentText : pal.text),
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: hasPlan ? pal.accentText : Colors.transparent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRaceCard(HitPalette pal) {
    return AnimatedBuilder(
      animation: HitSettings.I.listenable,
      builder: (context, _) {
        final s = HitSettings.I;
        final name = s.raceName.value.trim();
        final date = s.raceDate.value;
        final km = s.raceDistanceKm.value;
        final hasRace = name.isNotEmpty && date != null;

        final daysLeft = date == null
            ? null
            : DateTime(date.year, date.month, date.day)
                .difference(DateTime.now())
                .inDays;

        final phase = !hasRace || daysLeft == null || daysLeft < 0
            ? null
            : daysLeft > 42
                ? 'BASE'
                : daysLeft > 21
                    ? 'PEAK'
                    : daysLeft > 7
                        ? 'TAPER'
                        : 'RACE WEEK';

        final subtitle = !hasRace
            ? 'Set date, distance & target finish'
            : daysLeft == null || daysLeft < 0
                ? 'Set the next race'
                : '${phase!} · $daysLeft days · '
                    '${km.toStringAsFixed(1)} km'
                    '${s.raceTargetSeconds.value > 0 ? ' · goal on' : ''}';

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader('RACE CALENDAR'),
            GlassCard(
              onTap: () => showRaceSetupSheet(context),
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceMD,
                vertical: AppTheme.spaceMD,
              ),
              glow: hasRace,
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: hasRace
                          ? pal.accent.withValues(alpha: 0.16)
                          : pal.surfaceAlt,
                      borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                    ),
                    child: Icon(
                      Icons.flag_rounded,
                      size: 19,
                      color: hasRace ? pal.accentText : pal.textMuted,
                    ),
                  ),
                  const SizedBox(width: AppTheme.spaceMD),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasRace
                              ? (daysLeft != null && daysLeft < 0
                                  ? '$name — completed'
                                  : name)
                              : 'Schedule a race',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: pal.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: pal.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.onOpenTab != null) ...[
                    const SizedBox(width: AppTheme.spaceSM),
                    _dashboardPill(pal, hasRace),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _dashboardPill(HitPalette pal, bool hasRace) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _openMarathon,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: hasRace ? pal.accent.withValues(alpha: 0.14) : pal.surfaceAlt,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: hasRace
                ? pal.accentText.withValues(alpha: 0.35)
                : pal.hairline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'COCKPIT',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
                color: hasRace ? pal.accentText : pal.textMuted,
              ),
            ),
            const SizedBox(width: 3),
            Icon(
              Icons.arrow_forward_rounded,
              size: 12,
              color: hasRace ? pal.accentText : pal.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  void _openMarathon() {
    HitHaptics.selectionClick();
    widget.onOpenTab?.call(3);
  }

  List<Widget> _buildPlanList(
    HitPalette pal,
    List<ScheduledExerciseRow> items,
  ) {
    if (items.isEmpty) {
      return [
        GlassCard(
          onTap: _showExercisePicker,
          child: Row(
            children: [
              Icon(
                Icons.event_available_outlined,
                size: 20,
                color: pal.textMuted,
              ),
              const SizedBox(width: AppTheme.spaceMD),
              Expanded(
                child: Text(
                  'Plan your ${_dayNames[_selectedDay - 1]} split — exercises appear automatically on your active workout screen.',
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
      ];
    }

    return [
      for (var i = 0; i < items.length; i++)
        _buildPlanRow(pal, items[i], i + 1),
    ];
  }

  Widget _buildPlanRow(
    HitPalette pal,
    ScheduledExerciseRow item,
    int index,
  ) {
    final exercise = ExerciseCatalog.exerciseByName(item.exerciseName);
    final color = ExerciseCatalog.colorFor(exercise.muscleGroup);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.spaceXS),
      child: Dismissible(
        key: ValueKey('plan-${item.id}'),
        direction: DismissDirection.endToStart,
        onDismissed: (direction) {
          HitHaptics.lightImpact();
          DatabaseProvider.instance.deleteScheduledExercise(item.id);
        },
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: AppTheme.spaceLG),
          decoration: BoxDecoration(
            color: pal.coral,
            borderRadius: BorderRadius.circular(AppTheme.radiusXL),
          ),
          child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
        ),
        child: GlassCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spaceMD,
            vertical: 13,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 22,
                child: Text(
                  '$index',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: pal.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: AppTheme.spaceXS),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                ),
                child: Icon(exercise.icon, color: color, size: 18),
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
                      '${exercise.type.label} · ${exercise.muscleGroup}',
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
                  size: 19,
                  color: pal.textMuted,
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () => showExerciseDemoSheet(context, exercise),
                tooltip: 'Watch demo',
              ),
              IconButton(
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: pal.textMuted,
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  HitHaptics.lightImpact();
                  DatabaseProvider.instance.deleteScheduledExercise(item.id);
                },
                tooltip: 'Remove',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

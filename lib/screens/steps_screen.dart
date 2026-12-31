import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';

import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../models/walk_models.dart';
import '../services/hit_settings.dart';
import '../services/step_tracker.dart';
import '../theme/app_theme.dart';
import '../theme/aurora_background.dart';
import '../theme/glass_card.dart';
import '../widgets/hit_widgets.dart';
import 'marathon_screen.dart';
import 'walk_screen.dart';

class StepsScreen extends StatefulWidget {
  const StepsScreen({super.key});

  @override
  State<StepsScreen> createState() => _StepsScreenState();
}

class _StepsScreenState extends State<StepsScreen> {
  final NumberFormat _fmtInt = NumberFormat('#,##0');

  int _tab = 0;
  List<WalkSession> _walks = [];
  StreamSubscription<List<WalkSessionRow>>? _walksSub;
  int _stepGoal = 8000;
  StreamSubscription<int>? _goalSub;

  @override
  void initState() {
    super.initState();

    _walksSub = DatabaseProvider.instance.watchAllWalks().listen((rows) {
      if (mounted) {
        setState(() => _walks = rows.map(_toModel).toList());
      }
    });
    _goalSub = DatabaseProvider.instance.watchStepGoal().listen((goal) {
      if (mounted) setState(() => _stepGoal = goal);
    });

    StepTracker.I.ensureStarted();
    StepTracker.I.addListener(_onTrackerUpdate);
  }

  void _onTrackerUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    StepTracker.I.removeListener(_onTrackerUpdate);
    _walksSub?.cancel();
    _goalSub?.cancel();
    super.dispose();
  }

  int get _treadmillStepsToday {
    final today = DateTime.now();
    final dayStart = DateTime(today.year, today.month, today.day);
    return _walks
        .where(
          (w) => !w.date.isBefore(dayStart) && w.mode == WalkMode.treadmill,
        )
        .fold(0, (sum, w) => sum + w.steps);
  }

  int get _todaySteps => StepTracker.I.steps + _treadmillStepsToday;
  double get _todayDistanceMeters => _todaySteps * 0.75;
  double get _progress =>
      _stepGoal > 0 ? (_todaySteps / _stepGoal).clamp(0.0, 1.0) : 0.0;

  WalkSession _toModel(WalkSessionRow row) {
    return WalkSession(
      date: row.startTime,
      duration: Duration(seconds: row.durationSeconds),
      mode: row.mode == 'treadmill' ? WalkMode.treadmill : WalkMode.gps,
      distanceMeters: row.distanceMeters,
      steps: row.steps,
      route: AppDatabase.parseRoute(row.routeJson)
          .map((p) => GeoPoint(p.lat, p.lng))
          .toList(),
    );
  }

  Future<void> _showGoalDialog() async {
    var tempGoal = _stepGoal;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final pal = AppTheme.paletteOf(dialogContext);
          return AlertDialog(
            title: const Text('Daily step goal'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _fmtInt.format(tempGoal),
                  style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                    color: pal.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  'steps per day',
                  style: TextStyle(fontSize: 12, color: pal.textMuted),
                ),
                const SizedBox(height: AppTheme.spaceMD),
                Slider(
                  value: tempGoal.clamp(1000, 25000).toDouble(),
                  min: 1000,
                  max: 25000,
                  divisions: 48,
                  label: _fmtInt.format(tempGoal),
                  onChanged: (v) => setDialogState(() => tempGoal = v.round()),
                ),
                const SizedBox(height: AppTheme.spaceSM),
                Wrap(
                  spacing: AppTheme.spaceXS,
                  runSpacing: AppTheme.spaceXS,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final preset in [5000, 8000, 10000, 12000, 15000])
                      HitChip(
                        label: '${preset ~/ 1000}k',
                        selected: tempGoal == preset,
                        onTap: () => setDialogState(() => tempGoal = preset),
                      ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  DatabaseProvider.instance
                      .setSetting('step_goal', tempGoal.toString());
                },
                child: const Text('Save goal'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              ScreenTitle(
                'Steps',
                subtitle: DateFormat('EEEE, MMM d')
                    .format(DateTime.now())
                    .toUpperCase(),
              ),
              const SizedBox(height: AppTheme.spaceXS),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceLG),
                child: SegmentSwitch(
                  options: const ['Today', 'Marathon'],
                  index: _tab,
                  onChanged: (i) => setState(() => _tab = i),
                ),
              ),
              const SizedBox(height: AppTheme.spaceXS),
              Expanded(
                child: _tab == 0
                    ? _buildStepsTab(context)
                    : _buildMarathonTab(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMarathonTab(BuildContext context) {
    return ListView(
      key: const ValueKey('steps-marathon'),
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceLG,
        AppTheme.spaceMD,
        AppTheme.spaceLG,
        112,
      ),
      children: const [
        MarathonScreen(embedded: true),
      ],
    );
  }

  Widget _buildStepsTab(BuildContext context) {
    final pal = AppTheme.paletteOf(context);

    return ListView(
      key: const ValueKey('steps-today'),
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceLG,
        AppTheme.spaceMD,
        AppTheme.spaceLG,
        112,
      ),
      children: [
        _buildHeroCard(pal),
        if (!StepTracker.I.sensorAvailable) ...[
          const SizedBox(height: AppTheme.spaceMD),
          _buildSensorCard(pal),
        ],
        const SizedBox(height: AppTheme.spaceMD),
        _buildStatStrip(pal),
        const SizedBox(height: AppTheme.spaceMD),
        _startWalkButton(pal),
        const SizedBox(height: AppTheme.spaceMD),
        _buildRacePreviewCard(pal),
        if (_walks.isNotEmpty) ...[
          const SectionHeader('RECENT WALKS'),
          ..._buildWalkCards(pal),
        ] else ...[
          const SectionHeader('WALKS'),
          GlassCard(
            child: Row(
              children: [
                Icon(Icons.map_outlined, size: 20, color: pal.textMuted),
                const SizedBox(width: AppTheme.spaceMD),
                Expanded(
                  child: Text(
                    'No walks logged yet. Start an outdoor GPS walk or log a treadmill session above.',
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
        ],
      ],
    );
  }

  Widget _buildHeroCard(HitPalette pal) {
    final remaining = _stepGoal - _todaySteps;

    return GlassCard(
      glow: _progress >= 1.0,
      accentBarColor: pal.mint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'DAILY STEPS',
                style: TextStyle(
                  fontSize: 10.5,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w700,
                  color: pal.textMuted,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _showGoalDialog,
                child: Text(
                  'Edit goal',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: pal.accentText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceSM),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(end: _todaySteps.toDouble()),
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => Text(
                  _fmtInt.format(value.round()),
                  style: TextStyle(
                    fontSize: 46,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.6,
                    color: pal.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '/ ${_fmtInt.format(_stepGoal)}',
                  style: TextStyle(
                    fontSize: 15,
                    color: pal.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceMD),
          GradientBar(progress: _progress, height: 7),
          const SizedBox(height: AppTheme.spaceSM),
          Text(
            _progress >= 1.0
                ? 'Daily goal reached'
                : '${_fmtInt.format(remaining)} steps remaining',
            style: TextStyle(
              fontSize: 12.5,
              color: _progress >= 1.0 ? pal.mint : pal.textMuted,
              fontWeight: _progress >= 1.0 ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSensorCard(HitPalette pal) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sensors_off_rounded, size: 20, color: pal.textMuted),
              const SizedBox(width: AppTheme.spaceMD),
              Expanded(
                child: Text(
                  StepTracker.I.sensorError ?? 'Step sensor unavailable',
                  style: TextStyle(
                    fontSize: 13,
                    color: pal.text,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          if (Platform.isAndroid) ...[
            const SizedBox(height: AppTheme.spaceSM),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () async {
                    if (StepTracker.I.permissionPermanentlyDenied) {
                      await openAppSettings();
                    } else {
                      StepTracker.I.restart();
                    }
                  },
                  child: const Text('Open settings'),
                ),
                if (!StepTracker.I.permissionPermanentlyDenied)
                  TextButton(
                    onPressed: StepTracker.I.restart,
                    child: Text(
                      'Retry',
                      style: TextStyle(color: pal.textMuted),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatStrip(HitPalette pal) {
    return GlassCard(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          children: [
            _statCell(
              pal,
              _fmtInt.format(_todaySteps),
              'STEPS',
              accent: true,
            ),
            _vd(pal),
            _statCell(pal, _fmtDistance(_todayDistanceMeters), 'EST. DIST'),
            _vd(pal),
            _statCell(pal, '${(_progress * 100).round()}%', 'OF GOAL'),
          ],
        ),
      ),
    );
  }

  Widget _vd(HitPalette pal) => Container(
        width: 1,
        margin: const EdgeInsets.symmetric(vertical: 12),
        color: pal.hairline,
      );

  Widget _statCell(
    HitPalette pal,
    String val,
    String label, {
    bool accent = false,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Column(
          children: [
            Text(
              val,
              style: TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                color: accent ? pal.accentText : pal.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 9,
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

  Widget _startWalkButton(HitPalette pal) {
    return Material(
      color: pal.accent,
      borderRadius: BorderRadius.circular(AppTheme.radiusLG),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _startWalk,
        child: SizedBox(
          height: 54,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLG),
            child: Row(
              children: [
                Icon(Icons.directions_walk_rounded,
                    size: 21, color: pal.onAccent),
                const SizedBox(width: AppTheme.spaceXS),
                Text(
                  'Start a walk',
                  style: TextStyle(
                    fontSize: 15,
                    color: pal.onAccent,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
                const Spacer(),
                Icon(Icons.arrow_forward_rounded,
                    size: 20, color: pal.onAccent),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRacePreviewCard(HitPalette pal) {
    return AnimatedBuilder(
      animation: HitSettings.I.listenable,
      builder: (context, _) {
        final name = HitSettings.I.raceName.value.trim();
        final date = HitSettings.I.raceDate.value;
        final hasRace = name.isNotEmpty && date != null;
        final daysLeft = date == null
            ? null
            : DateTime(date.year, date.month, date.day)
                .difference(DateTime.now())
                .inDays;

        return GlassCard(
          onTap: () {
            HitHaptics.selectionClick();
            setState(() => _tab = 1);
          },
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spaceMD,
            vertical: 14,
          ),
          child: Row(
            children: [
              Icon(
                Icons.flag_outlined,
                size: 19,
                color: hasRace ? pal.mint : pal.textMuted,
              ),
              const SizedBox(width: AppTheme.spaceSM),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasRace ? name : 'Marathon & pace cockpit',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: pal.text,
                      ),
                    ),
                    Text(
                      hasRace && daysLeft != null && daysLeft >= 0
                          ? '$daysLeft days out · ${HitSettings.I.raceDistanceKm.value.toStringAsFixed(1)} km'
                          : 'Set a target race for split tables & predictions',
                      style: TextStyle(
                        fontSize: 12,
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
      },
    );
  }

  List<Widget> _buildWalkCards(HitPalette pal) {
    return [
      for (final walk in _walks.take(10))
        Padding(
          padding: const EdgeInsets.only(bottom: AppTheme.spaceXS),
          child: GlassCard(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.spaceMD,
              vertical: 14,
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: (walk.mode == WalkMode.gps ? pal.mint : pal.sun)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                  ),
                  child: Icon(
                    walk.mode == WalkMode.gps
                        ? Icons.map_rounded
                        : Icons.directions_run_rounded,
                    size: 19,
                    color: walk.mode == WalkMode.gps ? pal.mint : pal.sun,
                  ),
                ),
                const SizedBox(width: AppTheme.spaceSM),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${walk.mode.label} · '
                        '${DateFormat('EEE, MMM d').format(walk.date)}',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: pal.text,
                        ),
                      ),
                      Text(
                        '${_fmtDuration(walk.duration)} · '
                        '${_fmtInt.format(walk.steps)} steps',
                        style: TextStyle(
                          fontSize: 12,
                          color: pal.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  _fmtDistance(walk.distanceMeters),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: pal.accentText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  Future<void> _startWalk() async {
    HitHaptics.mediumImpact();
    final result = await Navigator.push<WalkSession>(
      context,
      MaterialPageRoute(builder: (context) => const WalkScreen()),
    );
    if (result == null || !mounted) return;

    await DatabaseProvider.instance.insertWalk(
      startTime: result.date,
      duration: result.duration,
      distanceMeters: result.distanceMeters,
      steps: result.steps,
      mode: result.mode.name,
      route: result.route
          .map((p) => GeoPointData(lat: p.latitude, lng: p.longitude))
          .toList(),
    );
  }

  String _fmtDistance(double meters) => meters >= 1000
      ? '${(meters / 1000).toStringAsFixed(2)} km'
      : '${meters.round()} m';

  String _fmtDuration(Duration d) => d.inHours > 0
      ? '${d.inHours}h ${d.inMinutes.remainder(60)}m'
      : '${d.inMinutes}m';
}

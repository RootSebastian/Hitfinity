import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../services/hit_settings.dart';
import '../theme/app_theme.dart';
import '../theme/glass_card.dart';
import '../widgets/hit_widgets.dart';

class MarathonScreen extends StatefulWidget {
  const MarathonScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<MarathonScreen> createState() => _MarathonScreenState();
}

class _MarathonScreenState extends State<MarathonScreen> {
  List<WalkSessionRow> _walks = [];
  StreamSubscription<List<WalkSessionRow>>? _sub;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _sub = DatabaseProvider.instance.watchAllWalks().listen((rows) {
      if (mounted) setState(() => _walks = rows);
    });
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  DateTime get _raceDay {
    final d = HitSettings.I.raceDate.value;
    if (d != null) return DateTime(d.year, d.month, d.day);
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day).add(const Duration(days: 90));
  }

  Duration get _untilRace => _raceDay.difference(DateTime.now());
  bool get _racePassed => _untilRace.isNegative;
  bool get _hasRace =>
      HitSettings.I.raceName.value.trim().isNotEmpty &&
      HitSettings.I.raceDate.value != null;

  double get _distanceKm => HitSettings.I.raceDistanceKm.value;
  int get _targetSeconds => HitSettings.I.raceTargetSeconds.value;
  int get _targetPacePerKm =>
      _targetSeconds > 0 ? (_targetSeconds / _distanceKm).round() : 0;

  String _fmtDuration(int seconds) {
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:'
          '${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:'
        '${s.toString().padLeft(2, '0')}';
  }

  List<WalkSessionRow> get _timedWalks {
    final cutoff = DateTime.now().subtract(const Duration(days: 180));
    return _walks
        .where((w) =>
            w.distanceMeters >= 1000 &&
            w.durationSeconds >= 300 &&
            !w.startTime.isBefore(cutoff))
        .toList()
      ..sort((a, b) => b.startTime.compareTo(a.startTime));
  }

  double get _longestWalkKm {
    var best = 0.0;
    for (final w in _timedWalks) {
      best = math.max(best, w.distanceMeters / 1000);
    }
    return best;
  }

  double get _km28d {
    final cutoff = DateTime.now().subtract(const Duration(days: 28));
    var meters = 0.0;
    for (final w in _walks) {
      if (!w.startTime.isBefore(cutoff)) {
        meters += w.distanceMeters;
      }
    }
    return meters / 1000;
  }

  WalkSessionRow? get _seed {
    final list = _timedWalks;
    if (list.isEmpty) return null;
    var seed = list.first;
    for (final w in list) {
      if (w.distanceMeters > seed.distanceMeters * 1.10) {
        seed = w;
      } else if ((w.distanceMeters - seed.distanceMeters).abs() <=
          seed.distanceMeters * 0.10) {
        final wPace = w.durationSeconds / (w.distanceMeters / 1000);
        final sPace = seed.durationSeconds / (seed.distanceMeters / 1000);
        if (wPace < sPace) seed = w;
      }
    }
    return seed;
  }

  int _predict(int t1Seconds, double d1Km, double d2Km) =>
      (t1Seconds * math.pow(d2Km / d1Km, 1.06)).round();

  void _showRaceSheet() => showRaceSetupSheet(context);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);

    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _dashboardSections(theme, pal),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Marathon')),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.spaceLG,
            0,
            AppTheme.spaceLG,
            AppTheme.space2XL,
          ),
          children: _dashboardSections(theme, pal),
        ),
      ),
    );
  }

  List<Widget> _dashboardSections(ThemeData theme, HitPalette pal) => [
        _buildCountdownCard(theme, pal),
        const SectionHeader('TARGET PACE'),
        _buildPaceCard(pal),
        const SectionHeader('RACE PREDICTIONS'),
        _buildPredictionCard(pal),
        const SectionHeader('TRAINING BASE'),
        _buildTrainingCard(pal),
        const SectionHeader('RACE DAY CHECKLIST'),
        _buildChecklistCard(pal),
      ];

  Widget _buildCountdownCard(ThemeData theme, HitPalette pal) {
    final raceName = HitSettings.I.raceName.value.trim();

    if (!_hasRace || _racePassed) {
      return GlassCard(
        glow: true,
        onTap: _showRaceSheet,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: pal.accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                  ),
                  child:
                      Icon(Icons.flag_rounded, color: pal.accentText, size: 20),
                ),
                const SizedBox(width: AppTheme.spaceMD),
                Expanded(
                  child: Text(
                    _racePassed
                        ? 'Race day has passed'
                        : 'No race scheduled',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: pal.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.spaceSM),
            Text(
              _racePassed
                  ? 'Set your next race — countdown, pace splits and predictions reset automatically.'
                  : 'Set a distance, date and optional finish goal. Pace math and Riegel predictions update from your walks.',
              style: TextStyle(
                fontSize: 12.5,
                color: pal.textMuted,
                height: 1.45,
              ),
            ),
            const SizedBox(height: AppTheme.spaceMD),
            FilledButton.icon(
              onPressed: _showRaceSheet,
              icon: const Icon(Icons.flag_rounded, size: 18),
              label: const Text('Set up race'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 44),
              ),
            ),
          ],
        ),
      );
    }

    final until = _untilRace;
    final days = until.inDays;
    final hours = until.inHours % 24;
    final minutes = until.inMinutes % 60;
    final hasTarget = _targetSeconds > 0;

    return GlassCard(
      glow: days <= 14,
      accentBarColor: pal.mint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: pal.mint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                ),
                child: Text(
                  DateFormat('EEE, d MMM yyyy').format(_raceDay).toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: pal.mint,
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: _showRaceSheet,
                icon: Icon(Icons.edit_outlined, size: 17, color: pal.textMuted),
                visualDensity: VisualDensity.compact,
                tooltip: 'Edit race',
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceXS),
          Text(
            raceName.isEmpty ? 'Race day' : raceName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              color: pal.text,
            ),
          ),
          const SizedBox(height: AppTheme.spaceSM),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _CountCell(days, 'DAYS'),
              _CountCell(hours, 'HRS'),
              _CountCell(minutes, 'MIN'),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _distanceKm.toStringAsFixed(1),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                      color: pal.accentText,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    'KM',
                    style: TextStyle(
                      fontSize: 9.5,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w700,
                      color: pal.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (hasTarget) ...[
            const SizedBox(height: AppTheme.spaceMD),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: pal.surfaceAlt,
                borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                border: Border.all(color: pal.hairline),
              ),
              child: Row(
                children: [
                  Icon(Icons.timer_outlined, size: 16, color: pal.accentText),
                  const SizedBox(width: 8),
                  Text(
                    'Goal ${_fmtDuration(_targetSeconds)}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: pal.text,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${_fmtDuration(_targetPacePerKm)} / km',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: pal.mint,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<double> get _checkpoints {
    final raw = <double>[
      for (var i = 1; i < 5; i++) _distanceKm * i / 5,
      if (_distanceKm > 30.5) 30.0,
      if (_distanceKm > 40.5) 40.0,
      _distanceKm,
    ];
    final sorted = raw
        .where((c) => c >= 1 && c <= _distanceKm + 0.01)
        .toList()
      ..sort();
    final out = <double>[];
    for (final c in sorted) {
      if (out.isEmpty || c - out.last > 0.05) out.add(c);
    }
    return out;
  }

  Widget _buildPaceCard(HitPalette pal) {
    if (!_hasRace || _targetSeconds <= 0) {
      return GlassCard(
        child: Text(
          'Add a finish-time goal in race setup to generate an even-split pace table.',
          style: TextStyle(
            fontSize: 13,
            color: pal.textMuted,
            height: 1.45,
          ),
        ),
      );
    }

    final pace = _targetPacePerKm;

    return GlassCard(
      padding: EdgeInsets.zero,
      child: Column(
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
                Icon(Icons.speed_rounded, size: 17, color: pal.accentText),
                const SizedBox(width: 8),
                Text(
                  'Even split · ${_fmtDuration(pace)} /km',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: pal.text,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: pal.hairline),
          for (var i = 0; i < _checkpoints.length; i++)
            _checkpointRow(
              pal,
              _checkpoints[i],
              pace,
              isLast: i == _checkpoints.length - 1,
              isWall: (_checkpoints[i] - 30).abs() < 0.05 ||
                  (_checkpoints[i] - 40).abs() < 0.05,
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _checkpointRow(
    HitPalette pal,
    double km,
    int pace, {
    bool isLast = false,
    bool isWall = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spaceMD,
        vertical: 7,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(
              km.toStringAsFixed(1),
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: pal.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Text(
            'km',
            style: TextStyle(fontSize: 11, color: pal.textMuted),
          ),
          const Spacer(),
          Text(
            _fmtDuration((km * pace).round()),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: isWall ? pal.sun : pal.text,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 36,
            child: Text(
              isLast ? 'FIN' : '${(km / _distanceKm * 100).round()}%',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: pal.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPredictionCard(HitPalette pal) {
    final s = _seed;

    if (s == null) {
      return GlassCard(
        child: Text(
          'Log a GPS or treadmill walk of at least 1 km (5+ min) to unlock Riegel race projections.',
          style: TextStyle(
            fontSize: 13,
            color: pal.textMuted,
            height: 1.45,
          ),
        ),
      );
    }

    final seedKm = s.distanceMeters / 1000;
    final seedTime = s.durationSeconds;
    final seedPace = (seedTime / seedKm).round();
    const rows = <double>[5, 10, 21.1, 42.2];

    return GlassCard(
      padding: EdgeInsets.zero,
      child: Column(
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
                Icon(Icons.directions_run_rounded, size: 17, color: pal.mint),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Seed ${seedKm.toStringAsFixed(1)} km @ ${_fmtDuration(seedPace)} /km',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: pal.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: pal.hairline),
          for (var i = 0; i < rows.length; i++)
            _predictionRow(
              pal,
              rows[i],
              seedTime,
              seedKm,
              highlight: (rows[i] - _distanceKm).abs() < 0.3,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.spaceMD,
              8,
              AppTheme.spaceMD,
              12,
            ),
            child: Text(
              'Riegel projection: T2 = T1 × (D2 ÷ D1)^1.06',
              style: TextStyle(
                fontSize: 11,
                color: pal.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _predictionRow(
    HitPalette pal,
    double d,
    int seedTime,
    double seedKm, {
    bool highlight = false,
  }) {
    final predicted = _predict(seedTime, seedKm, d);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spaceMD,
        vertical: 7,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 46,
            child: Text(
              d == 21.1
                  ? 'HALF'
                  : d == 42.2
                      ? 'FULL'
                      : '${d.toStringAsFixed(0)}K',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: highlight ? pal.mint : pal.text,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: GradientBar(
                progress: (d / 42.2).clamp(0.0, 1.0),
                height: 5,
              ),
            ),
          ),
          Text(
            _fmtDuration(predicted),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: highlight ? pal.accentText : pal.text,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrainingCard(HitPalette pal) {
    final longest = _longestWalkKm;
    final km28 = _km28d;
    final weekly = km28 / 4;
    final longRunShare =
        _distanceKm > 0 ? (longest / _distanceKm).clamp(0.0, 1.0) : 0.0;

    return GlassCard(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: StatTile(
                  icon: Icons.route_rounded,
                  value: km28 == 0 ? '—' : km28.toStringAsFixed(0),
                  label: 'KM / 28D',
                  color: pal.mint,
                ),
              ),
              const SizedBox(width: AppTheme.spaceSM),
              Expanded(
                child: StatTile(
                  icon: Icons.directions_walk_rounded,
                  value: weekly == 0 ? '—' : weekly.toStringAsFixed(1),
                  label: 'KM / WK',
                  color: pal.sky,
                ),
              ),
              const SizedBox(width: AppTheme.spaceSM),
              Expanded(
                child: StatTile(
                  icon: Icons.emoji_events_rounded,
                  value: longest == 0 ? '—' : longest.toStringAsFixed(1),
                  label: 'LONGEST',
                  color: pal.sun,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceMD),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Long run vs race distance',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: pal.textMuted,
                  ),
                ),
              ),
              Text(
                '${(longRunShare * 100).round()}%',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: pal.accentText,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          GradientBar(progress: longRunShare, height: 6),
          const SizedBox(height: AppTheme.spaceSM),
          Text(
            longest == 0
                ? 'Log a walk to track your build toward race distance.'
                : longRunShare < 0.5
                    ? 'Longest session covers ${(longRunShare * 100).round()}% of the race.'
                    : 'Strong long-run base — keep easy volume steady.',
            style: TextStyle(
              fontSize: 12,
              color: pal.textMuted,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChecklistCard(HitPalette pal) {
    final days = _daysLeft;
    final List<(String, String)> items;
    if (!_hasRace) {
      items = const [];
    } else if (days > 42) {
      items = const [
        ('BASE', 'Build weekly mileage — 80% of it easy pace'),
        ('TEST', 'Run a 5K or 10K effort to calibrate Riegel'),
      ];
    } else if (days > 21) {
      items = const [
        ('PEAK', 'Longest effort of the block with race-pace segments'),
        ('FUEL', 'Practice hydration and nutrition at goal pace'),
      ];
    } else if (days > 7) {
      items = const [
        ('TAPER', 'Cut volume ~30%, keep strides sharp'),
        ('KIT', 'Lock in shoes and gear — nothing new on race day'),
      ];
    } else {
      items = const [
        ('FUEL', 'Prioritize carbs and hydration two days out'),
        ('SLEEP', 'Protect rest two nights before race day'),
      ];
    }

    if (items.isEmpty) {
      return GlassCard(
        child: Text(
          'Schedule a race to unlock phase-specific prep reminders.',
          style: TextStyle(
            fontSize: 13,
            color: pal.textMuted,
            height: 1.45,
          ),
        ),
      );
    }

    return GlassCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, color: pal.hairline),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceMD,
                vertical: 13,
              ),
              child: Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: pal.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                    ),
                    child: Text(
                      items[i].$1,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: pal.accentText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      items[i].$2,
                      style: TextStyle(
                        fontSize: 13,
                        color: pal.text,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  int get _daysLeft => _untilRace.inDays;
}

Future<void> showRaceSetupSheet(BuildContext context) async {
  HitHaptics.mediumImpact();
  final nameCtrl = TextEditingController()..text = HitSettings.I.raceName.value;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _RaceSheet(nameCtrl: nameCtrl),
  );
  nameCtrl.dispose();
}

class _RaceSheet extends StatefulWidget {
  const _RaceSheet({required this.nameCtrl});

  final TextEditingController nameCtrl;

  @override
  State<_RaceSheet> createState() => _RaceSheetState();
}

class _RaceSheetState extends State<_RaceSheet> {
  static const _distances = [
    (5.0, '5K'),
    (10.0, '10K'),
    (15.0, '15K'),
    (21.1, 'HALF'),
    (30.0, '30K'),
    (42.2, 'FULL'),
  ];

  late DateTime _date = HitSettings.I.raceDate.value ??
      DateTime.now().add(const Duration(days: 90));
  late double _km = HitSettings.I.raceDistanceKm.value;
  late int _hours = HitSettings.I.raceTargetSeconds.value >= 3600
      ? HitSettings.I.raceTargetSeconds.value ~/ 3600
      : 4;
  late int _minutes = HitSettings.I.raceTargetSeconds.value >= 3600
      ? (HitSettings.I.raceTargetSeconds.value % 3600) ~/ 60
      : 0;
  bool _targetOn = HitSettings.I.raceTargetSeconds.value > 0;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final editing = HitSettings.I.raceName.value.trim().isNotEmpty;

    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppTheme.radius2XL),
        ),
        border: Border(top: BorderSide(color: pal.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.spaceLG,
              AppTheme.spaceSM,
              AppTheme.spaceLG,
              AppTheme.spaceLG,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: pal.track,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  'Race setup',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: pal.text,
                  ),
                ),
                const SizedBox(height: AppTheme.spaceLG),
                Text('RACE NAME', style: _labelStyle(pal)),
                const SizedBox(height: AppTheme.spaceXS),
                TextField(
                  controller: widget.nameCtrl,
                  maxLength: 24,
                  textCapitalization: TextCapitalization.words,
                  style: TextStyle(color: pal.text),
                  decoration: const InputDecoration(
                    hintText: 'City Marathon',
                    counter: SizedBox.shrink(),
                  ),
                ),
                const SizedBox(height: AppTheme.spaceMD),
                Text('DISTANCE', style: _labelStyle(pal)),
                const SizedBox(height: AppTheme.spaceXS),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (km, label) in _distances)
                      HitChip(
                        label: label,
                        selected: _km == km,
                        onTap: () => setState(() => _km = km),
                      ),
                  ],
                ),
                const SizedBox(height: AppTheme.spaceLG),
                Row(
                  children: [
                    Expanded(child: _dateField(pal)),
                    const SizedBox(width: AppTheme.spaceMD),
                    Expanded(child: _goalField(pal)),
                  ],
                ),
                if (_targetOn) ...[
                  const SizedBox(height: AppTheme.spaceMD),
                  Row(
                    children: [
                      Expanded(
                        child: _stepper(
                          pal,
                          'HOURS',
                          _hours,
                          0,
                          12,
                          (v) => setState(() => _hours = v),
                        ),
                      ),
                      const SizedBox(width: AppTheme.spaceMD),
                      Expanded(
                        child: _stepper(
                          pal,
                          'MINUTES',
                          _minutes,
                          0,
                          59,
                          (v) => setState(() => _minutes = v),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: AppTheme.spaceXL),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.flag_rounded, size: 18),
                    label: Text(editing ? 'Save race' : 'Set race'),
                  ),
                ),
                if (editing) ...[
                  const SizedBox(height: AppTheme.spaceXS),
                  Center(
                    child: TextButton(
                      onPressed: () {
                        HitHaptics.lightImpact();
                        HitSettings.I.clearRace();
                        Navigator.pop(context);
                      },
                      child: Text(
                        'Remove race',
                        style: TextStyle(fontSize: 12, color: pal.coral),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dateField(HitPalette pal) {
    return GestureDetector(
      onTap: _pickDate,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('RACE DAY', style: _labelStyle(pal)),
          const SizedBox(height: AppTheme.spaceXS),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: pal.surfaceAlt,
              borderRadius: BorderRadius.circular(AppTheme.radiusSM),
              border: Border.all(color: pal.hairline),
            ),
            child: Row(
              children: [
                Icon(Icons.event_rounded, size: 16, color: pal.mint),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    DateFormat('EEE, d MMM yy').format(_date),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: pal.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _goalField(HitPalette pal) {
    return GestureDetector(
      onTap: () => setState(() => _targetOn = !_targetOn),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('FINISH GOAL', style: _labelStyle(pal)),
          const SizedBox(height: AppTheme.spaceXS),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: pal.surfaceAlt,
              borderRadius: BorderRadius.circular(AppTheme.radiusSM),
              border: Border.all(color: pal.hairline),
            ),
            child: Row(
              children: [
                Icon(
                  _targetOn ? Icons.timer_rounded : Icons.watch_later_outlined,
                  size: 16,
                  color: _targetOn ? pal.accentText : pal.textMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _targetOn
                        ? '${_two(_hours)}:${_two(_minutes)} target'
                        : 'Just finish',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _targetOn ? pal.text : pal.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(DateTime.now()) ? _date : DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Widget _stepper(
    HitPalette pal,
    String label,
    int value,
    int min,
    int max,
    ValueChanged<int> onChanged,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: pal.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTheme.radiusSM),
        border: Border.all(color: pal.hairline),
      ),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.remove_rounded, size: 18, color: pal.textMuted),
            onPressed: value > min
                ? () {
                    HitHaptics.selectionClick();
                    onChanged((value - 1).clamp(min, max));
                  }
                : null,
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  _two(value),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: pal.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 8.5,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w700,
                    color: pal.textMuted,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.add_rounded, size: 18, color: pal.textMuted),
            onPressed: value < max
                ? () {
                    HitHaptics.selectionClick();
                    onChanged((value + 1).clamp(min, max));
                  }
                : null,
          ),
        ],
      ),
    );
  }

  void _save() {
    final target = _targetOn ? _hours * 3600 + _minutes * 60 : 0;
    HitHaptics.mediumImpact();
    final name = widget.nameCtrl.text.trim().isEmpty
        ? 'Race day'
        : widget.nameCtrl.text.trim();
    HitSettings.I.setRace(name, _date, _km, target);
    Navigator.pop(context);
  }

  TextStyle _labelStyle(HitPalette pal) => TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.3,
        color: pal.textMuted,
      );

  String _two(int v) => v.toString().padLeft(2, '0');
}

class _CountCell extends StatelessWidget {
  const _CountCell(this.value, this.label);

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return Padding(
      padding: const EdgeInsets.only(right: AppTheme.spaceLG),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value.toString().padLeft(2, '0'),
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -1.5,
              color: pal.text,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              letterSpacing: 1.3,
              fontWeight: FontWeight.w700,
              color: pal.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

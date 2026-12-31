import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/walk_models.dart';
import '../services/hit_settings.dart';
import '../theme/app_theme.dart';
import '../theme/glass_card.dart';
import '../widgets/hit_widgets.dart';

class WalkScreen extends StatefulWidget {
  const WalkScreen({super.key});

  @override
  State<WalkScreen> createState() => _WalkScreenState();
}

class _WalkScreenState extends State<WalkScreen> with WidgetsBindingObserver {
  WalkMode _mode = WalkMode.gps;

  static const double _metersPerStep = 0.75;

  final DateTime _startTime = DateTime.now();
  Duration _banked = Duration.zero;
  DateTime? _segmentStart;
  late Timer _timer;

  bool get _isRunning => _segmentStart != null;

  Duration get _elapsed =>
      _banked +
      (_segmentStart != null
          ? DateTime.now().difference(_segmentStart!)
          : Duration.zero);

  bool get _hasData =>
      _gpsDistanceMeters > 0 ||
      _routePoints.length >= 2 ||
      (double.tryParse(_treadmillDistanceCtrl.text) ?? 0) > 0;

  StreamSubscription<Position>? _positionSubscription;
  final List<LatLng> _routePoints = [];
  double _gpsDistanceMeters = 0;
  Position? _lastPosition;
  double? _gpsAccuracy;
  String? _gpsError;
  final MapController _mapController = MapController();

  bool _followUser = true;

  final _treadmillDistanceCtrl = TextEditingController();
  final _treadmillStepsCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _isRunning) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer.cancel();
    _positionSubscription?.cancel();
    _treadmillDistanceCtrl.dispose();
    _treadmillStepsCtrl.dispose();
    super.dispose();
  }

  String get _formattedElapsed {
    final h = _elapsed.inHours.toString().padLeft(2, '0');
    final m = _elapsed.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = _elapsed.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  double get _currentDistance {
    if (_mode == WalkMode.gps) return _gpsDistanceMeters;
    final km = double.tryParse(_treadmillDistanceCtrl.text) ?? 0;
    return km * 1000;
  }

  int get _currentSteps {
    if (_mode == WalkMode.treadmill) {
      final typed = int.tryParse(_treadmillStepsCtrl.text);
      if (typed != null && typed > 0) return typed;
    }
    return (_currentDistance / _metersPerStep).round();
  }

  Future<void> _startGpsTracking() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      setState(
        () => _gpsError =
            'Location services are disabled. Enable them in Settings.',
      );
      return;
    }

    if (Platform.isAndroid) {
      await Permission.notification.request();
      final battery = await Permission.ignoreBatteryOptimizations.status;
      if (battery.isDenied) {
        await Permission.ignoreBatteryOptimizations.request();
      }
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        setState(() => _gpsError = 'Location permission denied.');
        return;
      }
    }
    if (permission == LocationPermission.deniedForever) {
      setState(
        () => _gpsError =
            'Location permission permanently denied. Enable it in app settings.',
      );
      return;
    }

    final LocationSettings locationSettings = Platform.isAndroid
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 3,
            foregroundNotificationConfig: const ForegroundNotificationConfig(
              notificationTitle: 'Hitfinity',
              notificationText:
                  'Walk in progress — route & distance keep recording',
              enableWakeLock: true,
            ),
          )
        : const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 3,
          );

    _positionSubscription =
        Geolocator.getPositionStream(locationSettings: locationSettings).listen(
      (Position position) {
        if (!mounted || !_isRunning) return;

        setState(() {
          _gpsAccuracy = position.accuracy;
          final here = LatLng(position.latitude, position.longitude);

          if (_lastPosition != null) {
            final segmentMeters = Geolocator.distanceBetween(
              _lastPosition!.latitude,
              _lastPosition!.longitude,
              position.latitude,
              position.longitude,
            );
            if (segmentMeters >= 2) {
              _gpsDistanceMeters += segmentMeters;
              _routePoints.add(here);
              if (_followUser && _routePoints.length > 1) {
                _mapController.move(here, _mapController.camera.zoom);
              }
            }
          } else {
            _routePoints.add(here);
            _mapController.move(here, 16.0);
          }
          _lastPosition = position;
        });
      },
      onError: (error) {
        if (!mounted) return;
        setState(() => _gpsError = 'GPS error: $error');
      },
    );
  }

  void _stopGpsTracking() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
  }

  void _toggleStart() {
    if (_isRunning) {
      setState(() {
        _banked = _elapsed;
        _segmentStart = null;
      });
      HitHaptics.selectionClick();
      if (_mode == WalkMode.gps) _stopGpsTracking();
    } else {
      HitHaptics.mediumImpact();
      setState(() {
        _segmentStart = DateTime.now();
        _gpsError = null;
      });
      if (_mode == WalkMode.gps) {
        if (!Platform.isAndroid && !Platform.isIOS) {
          setState(
            () => _gpsError = 'GPS tracking requires an Android/iOS device.',
          );
          return;
        }
        _startGpsTracking();
      }
    }
  }

  void _finishWalk() {
    if (!_hasData) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nothing to save yet — start tracking first.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final session = WalkSession(
      date: _startTime,
      duration: _elapsed,
      mode: _mode,
      distanceMeters: _currentDistance,
      steps: _currentSteps,
      route: _routePoints
          .map((p) => GeoPoint(p.latitude, p.longitude))
          .toList(),
    );

    HitHaptics.heavyImpact();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Finish walk?'),
        content: Text(
          '${session.formattedDistance} · $_currentSteps steps\n'
          'Active time: $_formattedElapsed',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Keep going'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              Navigator.pop(context, session);
            },
            child: const Text('Save walk'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(pal),
            if (!_isRunning && _banked == Duration.zero)
              _buildModeSelector(pal),
            _buildStatsBar(pal),
            Expanded(
              child: _mode == WalkMode.gps
                  ? _buildGpsContent(pal)
                  : _buildTreadmillContent(pal),
            ),
            _buildControls(pal),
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
        AppTheme.spaceLG,
        0,
      ),
      child: Row(
        children: [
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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isRunning || _banked > Duration.zero
                      ? (_mode == WalkMode.gps
                          ? 'GPS Walk'
                          : 'Treadmill Walk')
                      : 'New Walk',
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
                  'Track distance, time and steps',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: pal.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppTheme.spaceSM),
          _statusPill(pal),
        ],
      ),
    );
  }

  Widget _statusPill(HitPalette pal) {
    final live = _isRunning;
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: live ? pal.accent : pal.surfaceAlt,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: live ? Colors.transparent : pal.hairline,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: live ? pal.onAccent : pal.accentText,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            live ? 'LIVE' : 'READY',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: live ? pal.onAccent : pal.text,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeSelector(HitPalette pal) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceLG,
        AppTheme.spaceMD,
        AppTheme.spaceLG,
        0,
      ),
      child: SegmentSwitch(
        options: const ['GPS Outdoor', 'Treadmill'],
        index: _mode == WalkMode.gps ? 0 : 1,
        onChanged: (i) =>
            setState(() => _mode = i == 0 ? WalkMode.gps : WalkMode.treadmill),
      ),
    );
  }

  Widget _buildStatsBar(HitPalette pal) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceLG,
        AppTheme.spaceMD,
        AppTheme.spaceLG,
        AppTheme.spaceMD,
      ),
      child: GlassCard(
        padding: EdgeInsets.zero,
        child: IntrinsicHeight(
          child: Row(
            children: [
              _stat(pal, _formattedElapsed, 'TIME', accent: true),
              _statDivider(pal),
              _stat(pal, _formatDistance(_currentDistance), 'DIST'),
              _statDivider(pal),
              _stat(pal, '$_currentSteps', 'STEPS'),
              if (_mode == WalkMode.gps && _gpsAccuracy != null) ...[
                _statDivider(pal),
                _stat(pal, '±${_gpsAccuracy!.round()}m', 'GPS'),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _statDivider(HitPalette pal) => Container(
        width: 1,
        margin: const EdgeInsets.symmetric(vertical: 12),
        color: pal.hairline,
      );

  Widget _stat(
    HitPalette pal,
    String value,
    String label, {
    bool accent = false,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16.5,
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
                letterSpacing: 1.0,
                color: pal.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGpsContent(HitPalette pal) {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return _buildPlatformWarning(pal);
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLG),
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusLG),
        border: Border.all(color: pal.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: const LatLng(51.5074, -0.1278),
              initialZoom: 13.0,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
              ),
              onPositionChanged: (camera, hasGesture) {
                if (hasGesture && _followUser && mounted) {
                  setState(() => _followUser = false);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.hitfinity.app',
              ),
              if (_routePoints.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _routePoints,
                      strokeWidth: 5,
                      color: pal.accent,
                      borderStrokeWidth: 8,
                      borderColor: Colors.white,
                    ),
                  ],
                ),
              if (_lastPosition != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: LatLng(
                        _lastPosition!.latitude,
                        _lastPosition!.longitude,
                      ),
                      width: 40,
                      height: 40,
                      child: _buildPositionDot(pal),
                    ),
                  ],
                ),
              RichAttributionWidget(
                attributions: [
                  TextSourceAttribution(
                    'OpenStreetMap contributors',
                    onTap: () {},
                  ),
                ],
              ),
            ],
          ),
          if (!_followUser && _lastPosition != null)
            Positioned(
              right: AppTheme.spaceMD,
              bottom: AppTheme.spaceMD,
              child: _buildRecenterButton(pal),
            ),
          if (_gpsError != null)
            Positioned(
              top: AppTheme.spaceMD,
              left: AppTheme.spaceMD,
              right: AppTheme.spaceMD,
              child: Container(
                padding: const EdgeInsets.all(AppTheme.spaceMD),
                decoration: BoxDecoration(
                  color: pal.surface.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                  border: Border.all(color: pal.coral.withValues(alpha: 0.6)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline_rounded, color: pal.coral),
                    const SizedBox(width: AppTheme.spaceSM),
                    Expanded(
                      child: Text(
                        _gpsError!,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: pal.text,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_isRunning && _routePoints.isEmpty)
            Center(
              child: GlassCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 36,
                      height: 36,
                      child: CircularProgressIndicator(
                        color: pal.accentText,
                        strokeWidth: 3,
                      ),
                    ),
                    const SizedBox(height: AppTheme.spaceMD),
                    Text(
                      'Acquiring GPS signal…',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: pal.text,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Best accuracy outdoors',
                      style: TextStyle(fontSize: 12, color: pal.textMuted),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPositionDot(HitPalette pal) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: pal.accent.withValues(alpha: 0.25),
      ),
      child: Center(
        child: Container(
          width: 15,
          height: 15,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: pal.accent,
            border: Border.all(color: Colors.white, width: 3),
          ),
        ),
      ),
    );
  }

  Widget _buildRecenterButton(HitPalette pal) {
    return Material(
      color: pal.surface,
      shape: CircleBorder(side: BorderSide(color: pal.hairline)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HitHaptics.selectionClick();
          setState(() => _followUser = true);
          _mapController.move(
            LatLng(_lastPosition!.latitude, _lastPosition!.longitude),
            _mapController.camera.zoom < 15 ? 16.0 : _mapController.camera.zoom,
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Icon(Icons.my_location_rounded, size: 21, color: pal.accentText),
        ),
      ),
    );
  }

  Widget _buildPlatformWarning(HitPalette pal) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spaceXL),
        child: GlassCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.phone_android_rounded, size: 28, color: pal.textMuted),
              const SizedBox(height: AppTheme.spaceMD),
              Text(
                'GPS tracking requires Android or iOS',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: pal.text,
                ),
              ),
              const SizedBox(height: AppTheme.spaceXS),
              Text(
                'Treadmill mode works on any platform.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: pal.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTreadmillContent(HitPalette pal) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceLG,
        0,
        AppTheme.spaceLG,
        AppTheme.spaceMD,
      ),
      children: [
        GlassCard(
          padding: const EdgeInsets.all(AppTheme.spaceMD),
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 19, color: pal.accentText),
              const SizedBox(width: AppTheme.spaceMD),
              Expanded(
                child: Text(
                  "Enter the distance shown on your treadmill console. Steps are optional.",
                  style: TextStyle(
                    fontSize: 12.5,
                    color: pal.textMuted,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SectionHeader('DISTANCE (KM)'),
        TextField(
          controller: _treadmillDistanceCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            hintText: 'e.g., 3.5',
            suffixText: 'km',
            prefixIcon: Icon(Icons.straighten_rounded),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SectionHeader('STEPS (OPTIONAL)'),
        TextField(
          controller: _treadmillStepsCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            hintText: 'e.g., 4500',
            prefixIcon: Icon(Icons.directions_walk_rounded),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppTheme.spaceSM),
        Text(
          'Leave steps blank to estimate from distance (~1,333 steps/km).',
          style: TextStyle(fontSize: 12, color: pal.textMuted),
        ),
      ],
    );
  }

  Widget _buildControls(HitPalette pal) {
    final started = _isRunning || _banked > Duration.zero;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceLG,
        AppTheme.spaceMD,
        AppTheme.spaceLG,
        AppTheme.spaceLG,
      ),
      child: Row(
        children: [
          Expanded(
            child: _controlBtn(
              pal: pal,
              label: _isRunning ? 'Pause' : (started ? 'Resume' : 'Start'),
              icon: _isRunning
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              onPressed: _toggleStart,
              primary: !_isRunning,
            ),
          ),
          if (started) ...[
            const SizedBox(width: AppTheme.spaceSM),
            Expanded(
              child: _controlBtn(
                pal: pal,
                label: 'Finish',
                icon: Icons.flag_rounded,
                onPressed: _finishWalk,
                primary: true,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _controlBtn({
    required HitPalette pal,
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
    bool primary = false,
  }) {
    return Material(
      color: primary ? pal.accent : pal.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusMD),
        side: primary ? BorderSide.none : BorderSide(color: pal.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          height: 54,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 21,
                color: primary ? pal.onAccent : pal.accentText,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  color: primary ? pal.onAccent : pal.text,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDistance(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(2)} km';
    }
    return '${meters.round()} m';
  }
}

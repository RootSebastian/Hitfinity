import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';

import '../database/database_provider.dart';

/// App-wide ambient step counting.
///
/// The pedometer stream used to live inside the Steps screen, so
/// steps only accumulated while that tab was open — and the
/// summary's steps card only counted logged walks, so the two
/// numbers never agreed. This singleton owns the stream for the
/// whole app instead: it boots on the first screen that calls
/// [ensureStarted] (the landing tab), survives tab switches, and
/// because the OS step counter is cumulative since boot, the next
/// event after an app resume catches the day's count up on its
/// own. The only state persisted is the day's baseline.
class StepTracker extends ChangeNotifier {
  StepTracker._();

  /// Shared instance — call [ensureStarted] to boot it.
  static final StepTracker I = StepTracker._();

  bool _started = false;
  bool _starting = false;

  StreamSubscription<StepCount>? _stepSub;
  Timer? _watchdog;
  bool _awaitingFirstEvent = true;

  int _currentBootSteps = 0;
  int _baselineBootSteps = 0;
  String _baselineDay = '';
  bool _baselineReady = false;
  bool _baselineInFlight = false;

  bool _sensorAvailable = true;
  bool _permissionPermanentlyDenied = false;
  String? _sensorError;

  /// Steps counted today from the sensor. Treadmill walks are
  /// typed by hand and are added on top by the UI — the same
  /// formula the Steps tab has always used.
  int get steps =>
      (_sensorAvailable && _baselineReady)
          ? (_currentBootSteps - _baselineBootSteps).clamp(0, 9999999)
          : 0;

  bool get sensorAvailable => _sensorAvailable;

  bool get permissionPermanentlyDenied =>
      _permissionPermanentlyDenied;

  String? get sensorError => _sensorError;

  /// Boots the tracker once. Safe to call from every screen's
  /// initState — only the first call starts the stream.
  void ensureStarted() {
    if (_started || _starting) return;
    unawaited(_start());
  }

  /// Full restart — used by the Steps tab's TRY AGAIN button
  /// after a permission change or a dead sensor.
  void restart() => unawaited(_start());

  Future<void> _start() async {
    if (_starting) return;
    _starting = true;
    try {
      _sensorAvailable = true;
      _sensorError = null;
      _permissionPermanentlyDenied = false;
      _awaitingFirstEvent = true;

      if (!Platform.isAndroid && !Platform.isIOS) {
        _sensorAvailable = false;
        _sensorError =
            'Step sensor not available on this platform.\n'
            'Use your Android phone for automatic counting — '
            'or log treadmill walks, which count everywhere.';
        return;
      }

      if (Platform.isAndroid) {
        var status = await Permission.activityRecognition.status;
        if (!status.isGranted) {
          status = await Permission.activityRecognition.request();
        }
        if (!status.isGranted) {
          _sensorAvailable = false;
          _permissionPermanentlyDenied =
              status.isPermanentlyDenied;
          _sensorError = _permissionPermanentlyDenied
              ? 'Step counting was permanently denied.\n'
                  'Enable "Physical activity" for PulseTrack in '
                  'Settings, then tap Try again.'
              : 'PulseTrack needs the "Physical activity" '
                  'permission to count your steps.';
          return;
        }
      }

      _watchdog?.cancel();
      _watchdog = Timer(const Duration(seconds: 6), () {
        if (_awaitingFirstEvent) {
          _sensorAvailable = false;
          _sensorError =
              "The step sensor isn't responding on this device.\n"
              'You can still track walks with GPS — steps are '
              'estimated from distance.';
          _notify();
        }
      });

      _stepSub?.cancel();
      _stepSub = Pedometer.stepCountStream.listen(
        _onStepEvent,
        onError: (error) {
          _watchdog?.cancel();
          _sensorAvailable = false;
          _sensorError =
              'Step sensor error.\n'
              'GPS walks still count steps from distance.';
          _notify();
        },
      );
    } finally {
      _starting = false;
      _started = true;
      _notify();
    }
  }

  Future<void> _onStepEvent(StepCount event) async {
    _awaitingFirstEvent = false;
    _watchdog?.cancel();
    _currentBootSteps = event.steps;

    final now = DateTime.now();
    final todayKey = _dayKey(now);

    if (_baselineInFlight) {
      // The stored baseline is being read; events are cumulative
      // since boot, so this one can be dropped — the next event
      // re-syncs and nothing is lost.
      _notify();
      return;
    }

    if (!_baselineReady) {
      _baselineInFlight = true;
      try {
        final stored =
            await DatabaseProvider.instance.getStepBaseline();

        final needsReset = stored == null ||
            stored.day != todayKey ||
            event.steps < stored.bootSteps;

        if (needsReset) {
          // New day, phone rebooted, or first ever run — today's
          // counting starts from this event.
          _baselineDay = todayKey;
          _baselineBootSteps = event.steps;
          await DatabaseProvider.instance
              .setStepBaseline(now, event.steps);
        } else {
          _baselineDay = stored.day;
          _baselineBootSteps = stored.bootSteps;
        }
        _baselineReady = true;
      } finally {
        _baselineInFlight = false;
      }
    } else if (_baselineDay != todayKey) {
      // Midnight rollover — a brand new day starts counting here.
      _baselineDay = todayKey;
      _baselineBootSteps = event.steps;
      await DatabaseProvider.instance
          .setStepBaseline(now, event.steps);
    }

    _notify();
  }

  String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _notify() {
    if (hasListeners) notifyListeners();
  }
}

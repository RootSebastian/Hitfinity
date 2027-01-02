import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HitSettings {
  HitSettings._();

  static final HitSettings I = HitSettings._();

  static const String _kMode = 'hit.themeMode';
  static const String _kAmoled = 'hit.amoled';
  static const String _kAurora = 'hit.aurora';
  static const String _kHaptics = 'hit.haptics';
  static const String _kAccent = 'hit.accent';

  // Marathon / race feature keys.
  static const String _kRaceName = 'hit.race.name';
  static const String _kRaceDate = 'hit.race.date';
  static const String _kRaceDistance = 'hit.race.distanceKm';
  static const String _kRaceTarget = 'hit.race.targetSeconds';
  static const String _kTermsVersion = 'hit.termsAcceptedVersion';
  static const String currentTermsVersion = '2027-01-02';

  static const int kAccentNone = -1;

  SharedPreferences? _p;

  final ValueNotifier<ThemeMode> mode =
      ValueNotifier<ThemeMode>(ThemeMode.dark);

  final ValueNotifier<bool> amoled = ValueNotifier<bool>(false);

  final ValueNotifier<bool> aurora = ValueNotifier<bool>(true);

  final ValueNotifier<bool> haptics = ValueNotifier<bool>(true);

  final ValueNotifier<int> accent = ValueNotifier<int>(kAccentNone);

  /// The race the athlete is training for. Null fields mean the
  /// race is not set up yet (name empty / date in the past).
  final ValueNotifier<String> raceName =
      ValueNotifier<String>('');
  final ValueNotifier<DateTime?> raceDate =
      ValueNotifier<DateTime?>(null);
  final ValueNotifier<double> raceDistanceKm =
      ValueNotifier<double>(42.2);
  /// Goal finish time in seconds; 0 means "just finish".
  final ValueNotifier<int> raceTargetSeconds =
      ValueNotifier<int>(0);

  final ValueNotifier<String> termsAcceptedVersion =
      ValueNotifier<String>('');

  bool get hasAcceptedCurrentTerms =>
      termsAcceptedVersion.value == currentTermsVersion;

  Color? get accentColor =>
      accent.value == kAccentNone ? null : Color(accent.value);

  Listenable get listenable => Listenable.merge([
        mode,
        amoled,
        aurora,
        haptics,
        accent,
        raceName,
        raceDate,
        raceDistanceKm,
        raceTargetSeconds,
        termsAcceptedVersion,
      ]);

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    final m = _p!.getInt(_kMode);
    if (m != null && m >= 0 && m < ThemeMode.values.length) {
      mode.value = ThemeMode.values[m];
    }
    amoled.value = _p!.getBool(_kAmoled) ?? false;
    aurora.value = _p!.getBool(_kAurora) ?? true;
    haptics.value = _p!.getBool(_kHaptics) ?? true;
    final a = _p!.getInt(_kAccent);
    accent.value =
        (a == null || a < kAccentNone || a > 0xFFFFFFFF) ? kAccentNone : a;

    raceName.value = _p!.getString(_kRaceName) ?? '';
    final ms = _p!.getInt(_kRaceDate);
    raceDate.value = ms == null || ms <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    final km = _p!.getDouble(_kRaceDistance);
    raceDistanceKm.value = (km == null || km <= 0) ? 42.2 : km;
    final tgt = _p!.getInt(_kRaceTarget);
    raceTargetSeconds.value = tgt == null || tgt < 0 ? 0 : tgt;
    termsAcceptedVersion.value = _p!.getString(_kTermsVersion) ?? '';
  }

  Future<void> acceptCurrentTerms() async {
    termsAcceptedVersion.value = currentTermsVersion;
    await _p?.setString(_kTermsVersion, currentTermsVersion);
  }

  void setMode(ThemeMode value) {
    mode.value = value;
    _p?.setInt(_kMode, value.index);
  }

  void setAmoled(bool value) {
    amoled.value = value;
    _p?.setBool(_kAmoled, value);
  }

  void setAurora(bool value) {
    aurora.value = value;
    _p?.setBool(_kAurora, value);
  }

  void setHaptics(bool value) {
    haptics.value = value;
    _p?.setBool(_kHaptics, value);
  }

  void setAccent(Color c, {bool persist = true}) {
    accent.value = c.toARGB32();
    if (persist) _p?.setInt(_kAccent, accent.value);
  }

  void clearAccent() {
    accent.value = kAccentNone;
    _p?.setInt(_kAccent, kAccentNone);
  }

  // ── Race ─────────────────────────────────────────

  void setRace(String name, DateTime date, double distanceKm,
      int targetSeconds) {
    raceName.value = name;
    raceDate.value = date;
    raceDistanceKm.value = distanceKm;
    raceTargetSeconds.value = targetSeconds;
    _p?.setString(_kRaceName, name);
    _p?.setInt(_kRaceDate, date.millisecondsSinceEpoch);
    _p?.setDouble(_kRaceDistance, distanceKm);
    _p?.setInt(_kRaceTarget, targetSeconds);
  }

  void clearRace() {
    raceName.value = '';
    raceDate.value = null;
    raceDistanceKm.value = 42.2;
    raceTargetSeconds.value = 0;
    _p?.remove(_kRaceName);
    _p?.remove(_kRaceDate);
    _p?.remove(_kRaceDistance);
    _p?.remove(_kRaceTarget);
  }
}

class HitHaptics {
  HitHaptics._();

  static bool get _on => HitSettings.I.haptics.value;

  static void selectionClick() {
    if (_on) HapticFeedback.selectionClick();
  }

  static void lightImpact() {
    if (_on) HapticFeedback.lightImpact();
  }

  static void mediumImpact() {
    if (_on) HapticFeedback.mediumImpact();
  }

  static void heavyImpact() {
    if (_on) HapticFeedback.heavyImpact();
  }

  static void vibrate() {
    if (_on) HapticFeedback.vibrate();
  }
}

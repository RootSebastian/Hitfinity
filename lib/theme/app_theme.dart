import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/hit_settings.dart';

@immutable
class HitPalette extends ThemeExtension<HitPalette> {
  const HitPalette({
    required this.bg,
    required this.bgDeep,
    required this.surface,
    required this.surfaceAlt,
    required this.track,
    required this.text,
    required this.textMuted,
    required this.hairline,
    required this.accent,
    required this.accentText,
    required this.onAccent,
    required this.mint,
    required this.sky,
    required this.coral,
    required this.sun,
  });

  final Color bg;
  final Color bgDeep;
  final Color surface;
  final Color surfaceAlt;
  final Color track;
  final Color text;
  final Color textMuted;
  final Color hairline;
  final Color accent;
  final Color accentText;
  final Color onAccent;
  final Color mint;
  final Color sky;
  final Color coral;
  final Color sun;

  @override
  HitPalette copyWith({
    Color? bg,
    Color? bgDeep,
    Color? surface,
    Color? surfaceAlt,
    Color? track,
    Color? text,
    Color? textMuted,
    Color? hairline,
    Color? accent,
    Color? accentText,
    Color? onAccent,
    Color? mint,
    Color? sky,
    Color? coral,
    Color? sun,
  }) {
    return HitPalette(
      bg: bg ?? this.bg,
      bgDeep: bgDeep ?? this.bgDeep,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      track: track ?? this.track,
      text: text ?? this.text,
      textMuted: textMuted ?? this.textMuted,
      hairline: hairline ?? this.hairline,
      accent: accent ?? this.accent,
      accentText: accentText ?? this.accentText,
      onAccent: onAccent ?? this.onAccent,
      mint: mint ?? this.mint,
      sky: sky ?? this.sky,
      coral: coral ?? this.coral,
      sun: sun ?? this.sun,
    );
  }

  @override
  HitPalette lerp(ThemeExtension<HitPalette>? other, double t) {
    if (other is! HitPalette) return this;
    return HitPalette(
      bg: Color.lerp(bg, other.bg, t)!,
      bgDeep: Color.lerp(bgDeep, other.bgDeep, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      track: Color.lerp(track, other.track, t)!,
      text: Color.lerp(text, other.text, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentText: Color.lerp(accentText, other.accentText, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      mint: Color.lerp(mint, other.mint, t)!,
      sky: Color.lerp(sky, other.sky, t)!,
      coral: Color.lerp(coral, other.coral, t)!,
      sun: Color.lerp(sun, other.sun, t)!,
    );
  }
}

class AppTheme {
  AppTheme._();

  static const Color _limeCanvas = Color(0xFF0A0E08);
  static const Color _limeCanvasDeep = Color(0xFF060904);
  static const Color _limeSurface = Color(0xFF141A10);
  static const Color _limeSurfaceAlt = Color(0xFF1B2317);
  static const Color _limeTrack = Color(0xFF232C1E);
  static const Color _limeText = Color(0xFFEDF2E4);
  static const Color _limeTextMuted = Color(0xFF8A9484);
  static const Color _limeMint = Color(0xFF34E5B0);
  static const Color _limeSky = Color(0xFF7DB2FF);

  static const Color _limePaper = Color(0xFFF1F4E9);
  static const Color _limePaperHi = Color(0xFFE3E8D8);
  static const Color _limeTrackLight = Color(0xFFD6DEC9);
  static const Color _limeInkPaper = Color(0xFF171C12);
  static const Color _limeVariantPaper = Color(0xFF5D6656);
  static const Color _limeTertiaryLight = Color(0xFF2D6BCE);
  static const Color _limeMintLight = Color(0xFF0E9F72);

  static const Color limeDefault = Color(0xFFA6F511);

  static final double _limeHue = HSVColor.fromColor(limeDefault).hue;

  static int? _paletteKey;
  static Color _canvas = _limeCanvas;
  static Color _canvasDeep = _limeCanvasDeep;
  static Color _surface = _limeSurface;
  static Color _surfaceAlt = _limeSurfaceAlt;
  static Color _track = _limeTrack;
  static Color _text = _limeText;
  static Color _textMuted = _limeTextMuted;
  static Color _mint = _limeMint;
  static Color _sky = _limeSky;
  static Color _paper = _limePaper;
  static Color _paperHi = _limePaperHi;
  static Color _trackLight = _limeTrackLight;
  static Color _inkPaper = _limeInkPaper;
  static Color _variantPaper = _limeVariantPaper;
  static Color _tertiaryLight = _limeTertiaryLight;
  static Color _mintLight = _limeMintLight;

  static Color _shift(Color c, double d) {
    if (d == 0) return c;
    final h = HSVColor.fromColor(c);
    return h.withHue((h.hue + d) % 360.0).toColor();
  }

  static void _sync() {
    final k = HitSettings.I.accent.value;
    if (_paletteKey == k) return;
    _paletteKey = k;

    final a = HitSettings.I.accentColor;
    if (a == null) {
      _canvas = _limeCanvas;
      _canvasDeep = _limeCanvasDeep;
      _surface = _limeSurface;
      _surfaceAlt = _limeSurfaceAlt;
      _track = _limeTrack;
      _text = _limeText;
      _textMuted = _limeTextMuted;
      _mint = _limeMint;
      _sky = _limeSky;
      _paper = _limePaper;
      _paperHi = _limePaperHi;
      _trackLight = _limeTrackLight;
      _inkPaper = _limeInkPaper;
      _variantPaper = _limeVariantPaper;
      _tertiaryLight = _limeTertiaryLight;
      _mintLight = _limeMintLight;
      return;
    }

    final d = (HSVColor.fromColor(a).hue - _limeHue) % 360.0;
    _canvas = _shift(_limeCanvas, d);
    _canvasDeep = _shift(_limeCanvasDeep, d);
    _surface = _shift(_limeSurface, d);
    _surfaceAlt = _shift(_limeSurfaceAlt, d);
    _track = _shift(_limeTrack, d);
    _text = _shift(_limeText, d);
    _textMuted = _shift(_limeTextMuted, d);
    _mint = _shift(_limeMint, d);
    _sky = _shift(_limeSky, d);
    _paper = _shift(_limePaper, d);
    _paperHi = _shift(_limePaperHi, d);
    _trackLight = _shift(_limeTrackLight, d);
    _inkPaper = _shift(_limeInkPaper, d);
    _variantPaper = _shift(_limeVariantPaper, d);
    _tertiaryLight = _shift(_limeTertiaryLight, d);
    _mintLight = _shift(_limeMintLight, d);
  }

  static Color get canvas {
    _sync();
    return _canvas;
  }

  static Color get canvasDeep {
    _sync();
    return _canvasDeep;
  }

  static Color get surface {
    _sync();
    return _surface;
  }

  static Color get surfaceAlt {
    _sync();
    return _surfaceAlt;
  }

  static Color get track {
    _sync();
    return _track;
  }

  static Color get lime => HitSettings.I.accentColor ?? limeDefault;

  static Color get accent => lime;

  static Color get limeSoft => Color.lerp(lime, Colors.white, 0.36)!;

  static Color get ink => onColor(lime);

  static Color onColor(Color c) =>
      ThemeData.estimateBrightnessForColor(c) == Brightness.dark
          ? const Color(0xFFF4FFE9)
          : inkDark;

  static Color _readableAccentLight(Color c) {
    final lum = c.computeLuminance();
    if (lum <= 0.34) return c;
    final hsv = HSVColor.fromColor(c);
    return hsv
        .withValue((hsv.value * 0.56).clamp(0.28, 0.58))
        .withSaturation(math.max(hsv.saturation, 0.72).clamp(0.0, 1.0))
        .toColor();
  }

  static Color get mint {
    _sync();
    return _mint;
  }

  static Color get sky {
    _sync();
    return _sky;
  }

  static const Color coral = Color(0xFFE14B2E);
  static const Color sun = Color(0xFFFBBF68);

  static Color get text {
    _sync();
    return _text;
  }

  static Color get textMuted {
    _sync();
    return _textMuted;
  }

  static const Color inkDark = Color(0xFF0B0F0A);

  static Color get lightPaper {
    _sync();
    return _paper;
  }

  static Color get lightPaperHi {
    _sync();
    return _paperHi;
  }

  static Color get lightInk {
    _sync();
    return _inkPaper;
  }

  static Color get lightInkMuted {
    _sync();
    return _variantPaper;
  }

  static const Color protein = Color(0xFF5B9CF6);
  static const Color carbs = Color(0xFF34D399);
  static const Color fat = sun;

  static const Color hairlineDark = Color(0x18FFFFFF);
  static const Color hairlineLight = Color(0x1A171C12);

  static Color hairline(Brightness b) =>
      b == Brightness.dark ? hairlineDark : hairlineLight;

  static HitPalette paletteOf(BuildContext context) {
    final ext = Theme.of(context).extension<HitPalette>();
    if (ext != null) return ext;
    final dark = Theme.of(context).brightness == Brightness.dark;
    _sync();
    return dark ? _darkPalette(amoled: false) : _lightPalette();
  }

  static Color bgOf(BuildContext context) => paletteOf(context).bg;
  static Color bgDeepOf(BuildContext context) => paletteOf(context).bgDeep;
  static Color surfaceOf(BuildContext context) => paletteOf(context).surface;
  static Color surfaceAltOf(BuildContext context) =>
      paletteOf(context).surfaceAlt;
  static Color trackOf(BuildContext context) => paletteOf(context).track;
  static Color textOf(BuildContext context) => paletteOf(context).text;
  static Color mutedOf(BuildContext context) => paletteOf(context).textMuted;
  static Color hairlineOf(BuildContext context) => paletteOf(context).hairline;
  static Color accentOf(BuildContext context) => paletteOf(context).accent;
  static Color accentTextOf(BuildContext context) =>
      paletteOf(context).accentText;
  static Color onAccentOf(BuildContext context) => paletteOf(context).onAccent;
  static Color mintOf(BuildContext context) => paletteOf(context).mint;
  static Color skyOf(BuildContext context) => paletteOf(context).sky;
  static Color coralOf(BuildContext context) => paletteOf(context).coral;
  static Color sunOf(BuildContext context) => paletteOf(context).sun;

  static const LinearGradient _limeMintDefault = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF8FE830), Color(0xFF34E5B0)],
  );

  static LinearGradient get limeMint {
    final a = HitSettings.I.accentColor;
    return a == null ? _limeMintDefault : gradientOf(a);
  }

  static LinearGradient get heroGradient => limeMint;

  static LinearGradient gradientOf(Color accent) {
    final base = HSVColor.fromColor(accent);
    final end = base
        .withHue((base.hue + 72) % 360.0)
        .withSaturation((base.saturation * 0.85).clamp(0.35, 1.0))
        .withValue(math.max(0.78, base.value))
        .toColor();
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color.lerp(accent, end, 0.18)!, end],
    );
  }

  static const double space3XS = 4;
  static const double space2XS = 6;
  static const double spaceXS = 8;
  static const double spaceSM = 12;
  static const double spaceMD = 16;
  static const double spaceLG = 20;
  static const double spaceXL = 24;
  static const double space2XL = 32;
  static const double space3XL = 40;

  static const double radiusSM = 10;
  static const double radiusMD = 14;
  static const double radiusLG = 18;
  static const double radiusXL = 22;
  static const double radius2XL = 28;

  static HitPalette _darkPalette({required bool amoled}) {
    final primary = HitSettings.I.accentColor ?? limeDefault;
    return HitPalette(
      bg: amoled ? _canvasDeep : _canvas,
      bgDeep: _canvasDeep,
      surface: amoled ? const Color(0xFF0E120B) : _surface,
      surfaceAlt: amoled ? const Color(0xFF151B11) : _surfaceAlt,
      track: _track,
      text: _text,
      textMuted: _textMuted,
      hairline: hairlineDark,
      accent: primary,
      accentText: primary,
      onAccent: onColor(primary),
      mint: _mint,
      sky: _sky,
      coral: coral,
      sun: sun,
    );
  }

  static HitPalette _lightPalette() {
    final primary = HitSettings.I.accentColor ?? limeDefault;
    return HitPalette(
      bg: _paper,
      bgDeep: _paperHi,
      surface: const Color(0xFFFAFBF7),
      surfaceAlt: _paperHi,
      track: _trackLight,
      text: _inkPaper,
      textMuted: _variantPaper,
      hairline: hairlineLight,
      accent: primary,
      accentText: _readableAccentLight(primary),
      onAccent: onColor(primary),
      mint: _mintLight,
      sky: _tertiaryLight,
      coral: const Color(0xFFC93B20),
      sun: const Color(0xFFC47A14),
    );
  }

  @visibleForTesting
  static bool skipGoogleFonts = false;

  static ThemeData dark({bool amoled = false}) {
    _sync();

    final custom = HitSettings.I.accentColor;
    final primary = custom ?? limeDefault;
    final pal = _darkPalette(amoled: amoled);

    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
    ).copyWith(
      primary: primary,
      onPrimary: pal.onAccent,
      primaryContainer: custom == null
          ? const Color(0xFF273512)
          : Color.lerp(custom, _canvas, 0.7)!,
      onPrimaryContainer: custom == null
          ? const Color(0xFFCDFF66)
          : Color.lerp(custom, Colors.white, 0.36)!,
      secondary: _mint,
      onSecondary: inkDark,
      tertiary: _sky,
      onTertiary: inkDark,
      surface: pal.bg,
      onSurface: _text,
      surfaceContainerHighest: _track,
      onSurfaceVariant: _textMuted,
      outlineVariant: hairlineDark,
      error: coral,
      onError: Colors.white,
      errorContainer: const Color(0x2EE14B2E),
      onErrorContainer: coral,
    );

    final baseDarkText = ThemeData(brightness: Brightness.dark).textTheme.apply(
          bodyColor: _text,
          displayColor: _text,
        );
    final textTheme = _athleticTextTheme(baseDarkText);

    return _buildTheme(
      brightness: Brightness.dark,
      scheme: scheme,
      pal: pal,
      textTheme: textTheme,
    );
  }

  static ThemeData light() {
    _sync();

    final custom = HitSettings.I.accentColor;
    final primary = custom ?? limeDefault;
    final pal = _lightPalette();

    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: primary,
      onPrimary: pal.onAccent,
      primaryContainer: Color.lerp(primary, Colors.white, 0.78)!,
      onPrimaryContainer: _inkPaper,
      secondary: _mintLight,
      onSecondary: Colors.white,
      tertiary: _tertiaryLight,
      onTertiary: Colors.white,
      surface: pal.bg,
      onSurface: _inkPaper,
      surfaceContainerHighest: _paperHi,
      onSurfaceVariant: _variantPaper,
      outlineVariant: hairlineLight,
      error: pal.coral,
      onError: Colors.white,
      errorContainer: const Color(0x22C93B20),
      onErrorContainer: pal.coral,
    );

    final baseLightText =
        ThemeData(brightness: Brightness.light).textTheme.apply(
              bodyColor: _inkPaper,
              displayColor: _inkPaper,
            );
    final textTheme = _athleticTextTheme(baseLightText);

    return _buildTheme(
      brightness: Brightness.light,
      scheme: scheme,
      pal: pal,
      textTheme: textTheme,
    );
  }

  static TextTheme _athleticTextTheme(TextTheme base) {
    if (skipGoogleFonts) return base;
    final body = GoogleFonts.barlowTextTheme(base);
    final display = GoogleFonts.barlowCondensedTextTheme(base);
    return body.copyWith(
      displayLarge: display.displayLarge?.copyWith(fontWeight: FontWeight.w800),
      displayMedium: display.displayMedium?.copyWith(fontWeight: FontWeight.w800),
      displaySmall: display.displaySmall?.copyWith(fontWeight: FontWeight.w800),
      headlineLarge: display.headlineLarge?.copyWith(fontWeight: FontWeight.w800),
      headlineMedium: display.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
      headlineSmall: display.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
    );
  }

  static ThemeData _buildTheme({
    required Brightness brightness,
    required ColorScheme scheme,
    required HitPalette pal,
    required TextTheme textTheme,
  }) {
    final isDark = brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: pal.bg,
      textTheme: textTheme,
      splashFactory: InkRipple.splashFactory,
      extensions: [pal],
      appBarTheme: AppBarTheme(
        backgroundColor: pal.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: pal.text,
        iconTheme: IconThemeData(color: pal.text),
        actionsIconTheme: IconThemeData(color: pal.text),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: pal.text,
        ),
      ),
      cardTheme: CardThemeData(
        color: pal.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXL),
          side: BorderSide(color: pal.hairline),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: pal.accent,
          foregroundColor: pal.onAccent,
          disabledBackgroundColor: pal.track,
          disabledForegroundColor: pal.textMuted,
          minimumSize: const Size(52, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMD),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
            letterSpacing: 0.4,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: pal.text,
          side: BorderSide(color: pal.hairline, width: 1.2),
          minimumSize: const Size(52, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMD),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
            letterSpacing: 0.3,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: pal.accentText,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: pal.surfaceAlt,
        selectedColor: pal.accent,
        checkmarkColor: pal.onAccent,
        labelStyle: TextStyle(
          color: pal.textMuted,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: TextStyle(
          color: pal.onAccent,
          fontWeight: FontWeight.w700,
        ),
        side: BorderSide(color: pal.hairline),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: pal.surface,
        hintStyle: TextStyle(color: pal.textMuted),
        labelStyle: TextStyle(color: pal.textMuted),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          borderSide: BorderSide(color: pal.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          borderSide: BorderSide(color: pal.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          borderSide: BorderSide(
              color: pal.accentText.withValues(alpha: 0.8), width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          borderSide: BorderSide(color: pal.coral.withValues(alpha: 0.7)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          borderSide: BorderSide(color: pal.coral, width: 1.5),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: pal.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXL),
          side: BorderSide(color: pal.hairline),
        ),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: pal.text,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: pal.surface,
        modalBackgroundColor: pal.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(radius2XL)),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: pal.accent,
        linearTrackColor: pal.track,
        circularTrackColor: pal.track,
      ),
      dividerTheme: DividerThemeData(
        color: pal.hairline,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: pal.textMuted,
        textColor: pal.text,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMD),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? pal.surfaceAlt : pal.text,
        contentTextStyle: TextStyle(
          color: isDark ? pal.text : pal.surface,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMD),
        ),
        elevation: isDark ? 2 : 4,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return pal.onAccent;
          return pal.textMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return pal.accent;
          return pal.track;
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: pal.accent,
        inactiveTrackColor: pal.track,
        thumbColor: pal.accent,
        overlayColor: pal.accent.withValues(alpha: 0.14),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: pal.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMD),
          side: BorderSide(color: pal.hairline),
        ),
        textStyle: TextStyle(color: pal.textMuted, fontSize: 14),
      ),
    );
  }

  static ThemeData theme(Brightness b) =>
      b == Brightness.dark ? dark() : light();

  static ThemeData get darkTheme => dark();
  static ThemeData get lightTheme => light();
}

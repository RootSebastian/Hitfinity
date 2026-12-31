import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/hit_settings.dart';
import 'app_theme.dart';

/// Restrained top-edge atmospheric wash when `HitSettings.I.aurora` is enabled.
/// Keeps the canvas quiet and legible without drifting neon blobs.
class AuroraBackground extends StatelessWidget {
  final Widget child;
  final bool enabled;

  const AuroraBackground({
    super.key,
    required this.child,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: HitSettings.I.aurora,
      builder: (context, auroraOn, _) {
        if (!enabled || !auroraOn) return child;
        final pal = AppTheme.paletteOf(context);
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return CustomPaint(
          painter: _SubtleHeaderWashPainter(
            accent: pal.accent,
            secondary: pal.mint,
            isDark: isDark,
          ),
          child: child,
        );
      },
    );
  }
}

class _SubtleHeaderWashPainter extends CustomPainter {
  _SubtleHeaderWashPainter({
    required this.accent,
    required this.secondary,
    required this.isDark,
  });

  final Color accent;
  final Color secondary;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final topLeft = Offset(w * 0.14, h * 0.06);
    final r1 = w * 0.72;
    canvas.drawCircle(
      topLeft,
      r1,
      Paint()
        ..shader = ui.Gradient.radial(
          topLeft,
          r1,
          [
            accent.withValues(alpha: isDark ? 0.055 : 0.06),
            accent.withValues(alpha: 0.0),
          ],
        ),
    );

    final topRight = Offset(w * 0.92, h * 0.24);
    final r2 = w * 0.50;
    canvas.drawCircle(
      topRight,
      r2,
      Paint()
        ..shader = ui.Gradient.radial(
          topRight,
          r2,
          [
            secondary.withValues(alpha: isDark ? 0.035 : 0.03),
            secondary.withValues(alpha: 0.0),
          ],
        ),
    );
  }

  @override
  bool shouldRepaint(_SubtleHeaderWashPainter old) =>
      old.accent != accent ||
      old.secondary != secondary ||
      old.isDark != isDark;
}

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Clean architectural card container with hairline border, optional
/// left accent rule, and adaptive Light / Dark / AMOLED surface tokens.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppTheme.spaceLG),
    this.color,
    this.gradient,
    this.radius,
    this.borderColor,
    this.glow = false,
    this.accentBarColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Gradient? gradient;
  final double? radius;
  final Color? borderColor;
  final bool glow;
  final Color? accentBarColor;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final r = radius ?? AppTheme.radiusXL;

    final edge = borderColor ??
        (glow
            ? pal.accentText.withValues(alpha: isDark ? 0.34 : 0.42)
            : pal.hairline);

    final bg = gradient == null ? (color ?? pal.surface) : null;

    final content = accentBarColor == null
        ? Padding(padding: padding, child: child)
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 3.5,
                  color: accentBarColor,
                ),
                Expanded(child: Padding(padding: padding, child: child)),
              ],
            ),
          );

    final box = DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        gradient: gradient,
        borderRadius: BorderRadius.circular(r),
        border: Border.all(color: edge, width: 1),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.035),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(r),
        child: content,
      ),
    );

    if (onTap == null) return box;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(r),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(r),
        child: box,
      ),
    );
  }
}

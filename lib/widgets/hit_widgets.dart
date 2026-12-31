import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/hit_settings.dart';
import '../theme/app_theme.dart';

class GreetingHeader extends StatelessWidget {
  const GreetingHeader({
    super.key,
    this.name,
    this.subtitle,
    this.initials,
    this.onSettingsTap,
  });

  final String? name;
  final String? subtitle;
  final String? initials;
  final VoidCallback? onSettingsTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);

    final hour = DateTime.now().hour;
    final salutation = hour < 12
        ? 'Good morning'
        : hour < 17
            ? 'Good afternoon'
            : 'Good evening';
    final cleanName = name?.trim() ?? '';
    final who = cleanName.isEmpty ? '' : ', $cleanName';

    final letter = initials ??
        (cleanName.isEmpty
            ? null
            : cleanName.substring(0, 1).toUpperCase());

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceLG,
        AppTheme.spaceMD,
        AppTheme.spaceLG,
        0,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: pal.surfaceAlt,
              borderRadius: BorderRadius.circular(AppTheme.radiusMD),
              border: Border.all(color: pal.hairline),
            ),
            child: Center(
              child: letter == null
                  ? Icon(
                      Icons.bolt_rounded,
                      size: 21,
                      color: pal.accentText,
                    )
                  : Text(
                      letter,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: pal.accentText,
                        letterSpacing: -0.4,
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
                  '$salutation$who',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: pal.text,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: pal.textMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onSettingsTap != null) ...[
            const SizedBox(width: AppTheme.spaceSM),
            _HeaderBubble(
              icon: Icons.tune_rounded,
              onTap: onSettingsTap,
            ),
          ],
        ],
      ),
    );
  }
}

class _HeaderBubble extends StatelessWidget {
  const _HeaderBubble({
    required this.icon,
    this.onTap,
  });

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return Material(
      color: pal.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusMD),
        side: BorderSide(color: pal.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(icon, size: 19, color: pal.textMuted),
        ),
      ),
    );
  }
}

/// Editorial focus/target progress banner — clean surface with subtle
/// accent framing and segmented or linear progress.
class ChallengeBanner extends StatelessWidget {
  const ChallengeBanner({
    super.key,
    this.eyebrow = 'WEEKLY TARGET',
    this.title = 'Stay consistent',
    this.subtitle,
    this.cta = 'TRAIN',
    this.progress,
    this.completedSegments,
    this.totalSegments,
    this.onTap,
  });

  final String eyebrow;
  final String title;
  final String? subtitle;
  final String cta;
  final double? progress;
  final int? completedSegments;
  final int? totalSegments;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final clamped = progress?.clamp(0.0, 1.0);
    final segTotal = totalSegments;
    final segDone = completedSegments;

    return Material(
      color: pal.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusXL),
        side: BorderSide(
          color: pal.accentText.withValues(alpha: isDark ? 0.28 : 0.34),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                HitHaptics.mediumImpact();
                onTap!();
              },
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spaceMD),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: pal.accent.withValues(alpha: isDark ? 0.14 : 0.24),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      eyebrow,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: pal.accentText,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (onTap != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: pal.accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            cta,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: pal.onAccent,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 13,
                            color: pal.onAccent,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppTheme.spaceSM),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: pal.text,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: pal.textMuted,
                  ),
                ),
              ],
              if (segTotal != null && segTotal > 0 && segDone != null) ...[
                const SizedBox(height: AppTheme.spaceSM),
                Row(
                  children: [
                    for (var i = 0; i < segTotal; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            color: i < segDone ? pal.accent : pal.track,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ] else if (clamped != null) ...[
                const SizedBox(height: AppTheme.spaceSM),
                GradientBar(progress: clamped, height: 6),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.weekStart,
    this.today,
    this.markedDays = const <int>{},
    this.selectedDay,
    this.onDayTap,
  });

  final DateTime weekStart;
  final DateTime? today;
  final Set<int> markedDays;
  final int? selectedDay;
  final ValueChanged<int>? onDayTap;

  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final now = today ?? DateTime.now();

    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: _dayChip(context, i, now),
            ),
          ),
      ],
    );
  }

  Widget _dayChip(BuildContext context, int i, DateTime now) {
    final pal = AppTheme.paletteOf(context);
    final date = DateTime(weekStart.year, weekStart.month, weekStart.day + i);
    final isToday = date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
    final isSelected = selectedDay != null
        ? selectedDay == i
        : (isToday &&
            !now.isBefore(date) &&
            now.isBefore(date.add(const Duration(days: 1))));
    final marked = markedDays.contains(i);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onDayTap == null
          ? null
          : () {
              HitHaptics.selectionClick();
              onDayTap!(i);
            },
      child: Column(
        children: [
          Text(
            _letters[i],
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: isToday ? pal.accentText : pal.textMuted,
            ),
          ),
          const SizedBox(height: AppTheme.space2XS),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isSelected ? pal.accent : pal.surface,
              borderRadius: BorderRadius.circular(AppTheme.radiusMD),
              border: Border.all(
                color: isSelected
                    ? Colors.transparent
                    : (isToday
                        ? pal.accentText.withValues(alpha: 0.5)
                        : pal.hairline),
                width: 1,
              ),
            ),
            child: Center(
              child: Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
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
              color: marked ? pal.accentText : Colors.transparent,
            ),
          ),
        ],
      ),
    );
  }
}

class HitChip extends StatelessWidget {
  const HitChip({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap == null
            ? null
            : () {
                HitHaptics.selectionClick();
                onTap!();
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          height: 38,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          decoration: BoxDecoration(
            color: selected ? pal.accent : pal.surfaceAlt,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? Colors.transparent : pal.hairline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 16,
                  color: selected ? pal.onAccent : pal.textMuted,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                  color: selected ? pal.onAccent : pal.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.color,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);
    final c = color ?? pal.accentText;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusLG),
        border: Border.all(color: pal.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: c),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: pal.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: 20,
              color: pal.text,
              letterSpacing: -0.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class SegmentSwitch extends StatelessWidget {
  const SegmentSwitch({
    super.key,
    required this.options,
    required this.index,
    required this.onChanged,
  });

  final List<String> options;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: pal.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTheme.radiusMD),
        border: Border.all(color: pal.hairline),
      ),
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++)
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                  onTap: () {
                    HitHaptics.selectionClick();
                    onChanged(i);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    height: 36,
                    decoration: BoxDecoration(
                      color: i == index ? pal.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                    ),
                    child: Center(
                      child: Text(
                        options[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.1,
                          color: i == index ? pal.onAccent : pal.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class GradientBar extends StatelessWidget {
  const GradientBar({
    super.key,
    required this.progress,
    this.height = 8,
    this.gradient,
    this.colors,
    this.trackColor,
  });

  final double progress;
  final Gradient? gradient;
  final List<Color>? colors;
  final double height;
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final clamped = progress.clamp(0.0, 1.0);
    final fill = gradient ??
        (colors != null
            ? LinearGradient(colors: colors!)
            : LinearGradient(colors: [pal.accent, pal.mint]));

    return SizedBox(
      width: double.infinity,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Container(
          color: trackColor ?? pal.track,
          child: clamped <= 0
              ? null
              : FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: clamped,
                  child: DecoratedBox(
                    decoration: BoxDecoration(gradient: fill),
                  ),
                ),
        ),
      ),
    );
  }
}

class GlowRing extends StatelessWidget {
  const GlowRing({
    super.key,
    required this.progress,
    this.size = 170,
    this.strokeWidth = 11,
    this.child,
  });

  final double progress;
  final double size;
  final double strokeWidth;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
          progress.clamp(0.0, 1.0),
          strokeWidth,
          pal.track,
          [pal.accent, pal.mint],
        ),
        child: child == null ? null : Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress, this.strokeWidth, this.trackColor, this.colors);

  final double progress;
  final double strokeWidth;
  final Color trackColor;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(strokeWidth / 2);
    const start = -math.pi / 2;

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = trackColor;

    canvas.drawArc(arcRect, 0, math.pi * 2, false, track);

    if (progress <= 0) return;

    final sweep = math.pi * 2 * progress;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: start,
        endAngle: start + sweep,
        colors: colors,
      ).createShader(rect);

    canvas.drawArc(arcRect, start, sweep, false, arc);
  }

  bool _sameColors(List<Color> other) {
    if (other.length != colors.length) return false;
    for (var i = 0; i < colors.length; i++) {
      if (other[i] != colors[i]) return false;
    }
    return true;
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress ||
      old.strokeWidth != strokeWidth ||
      old.trackColor != trackColor ||
      !_sameColors(old.colors);
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.label, {super.key, this.trailing});

  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return Padding(
      padding: const EdgeInsets.only(
        top: AppTheme.spaceXL,
        bottom: AppTheme.spaceSM,
      ),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
              color: pal.textMuted,
            ),
          ),
          const SizedBox(width: AppTheme.spaceMD),
          Expanded(
            child: Container(height: 1, color: pal.hairline),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppTheme.spaceSM),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.title, {super.key, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceLG,
        AppTheme.spaceMD,
        AppTheme.spaceLG,
        AppTheme.spaceXS,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.8,
                    color: pal.text,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                      color: pal.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class HitNavItem {
  const HitNavItem(this.icon, this.label, {this.activeIcon});

  final IconData icon;
  final IconData? activeIcon;
  final String label;
}

/// Floating pill bottom navigation bar with an elevated center hub
/// slot and theme-adaptive Light/Dark/AMOLED surfaces.
class HitBottomNav extends StatelessWidget {
  const HitBottomNav({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
    this.centerIndex,
  });

  final List<HitNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final int? centerIndex;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppTheme.spaceMD,
        0,
        AppTheme.spaceMD,
        bottomInset > 0 ? bottomInset + 2 : 12,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: pal.surface.withValues(alpha: isDark ? 0.94 : 0.97),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: pal.hairline, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.10),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceXS,
          vertical: 6,
        ),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: _NavTab(
                  item: items[i],
                  active: selectedIndex == i,
                  isCenter: centerIndex == i,
                  onTap: () {
                    HitHaptics.selectionClick();
                    onChanged(i);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.item,
    required this.active,
    required this.onTap,
    this.isCenter = false,
  });

  final HitNavItem item;
  final bool active;
  final VoidCallback onTap;
  final bool isCenter;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isCenter && active
        ? pal.onAccent
        : (active ? pal.accentText : pal.textMuted);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                width: active && !isCenter ? 16 : 0,
                height: 2.5,
                margin: const EdgeInsets.only(bottom: 3),
                decoration: BoxDecoration(
                  color: active && !isCenter
                      ? pal.accentText
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                padding: EdgeInsets.symmetric(
                  horizontal: MediaQuery.sizeOf(context).width < 360
                      ? (isCenter ? 11 : 8)
                      : (isCenter ? 16 : 12),
                  vertical: isCenter ? 6 : 4,
                ),
                decoration: BoxDecoration(
                  color: isCenter
                      ? (active
                          ? pal.accent
                          : pal.accent.withValues(alpha: isDark ? 0.14 : 0.18))
                      : (active
                          ? pal.accent.withValues(alpha: isDark ? 0.14 : 0.24)
                          : Colors.transparent),
                  borderRadius: BorderRadius.circular(999),
                  border: isCenter && !active
                      ? Border.all(
                          color: pal.accent.withValues(alpha: 0.35),
                          width: 1,
                        )
                      : null,
                ),
                child: Icon(
                  active ? (item.activeIcon ?? item.icon) : item.icon,
                  size: isCenter ? 21 : 19,
                  color: fg,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? pal.text : pal.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

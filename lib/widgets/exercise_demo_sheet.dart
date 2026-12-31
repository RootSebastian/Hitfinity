import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../data/exercise_catalog.dart';
import '../data/exercise_media.dart';
import '../models/models.dart';
import '../services/hit_settings.dart';
import '../theme/app_theme.dart';
import '../theme/glass_card.dart';

Future<void> showExerciseDemoSheet(BuildContext context, Exercise exercise) {
  HitHaptics.selectionClick();
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => _ExerciseDemoSheet(exercise: exercise),
  );
}

class _ExerciseDemoSheet extends StatefulWidget {
  const _ExerciseDemoSheet({required this.exercise});

  final Exercise exercise;

  @override
  State<_ExerciseDemoSheet> createState() => _ExerciseDemoSheetState();
}

class _ExerciseDemoSheetState extends State<_ExerciseDemoSheet> {
  Timer? _timer;
  bool _showEnd = false;
  bool _playing = true;
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 700), (_) {
      if (mounted && _playing) {
        setState(() => _showEnd = !_showEnd);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      final media = kExerciseMedia[widget.exercise.name];
      if (media != null) {
        precacheImage(
          CachedNetworkImageProvider(media.startUrl, maxWidth: 640),
          context,
        );
        precacheImage(
          CachedNetworkImageProvider(media.endUrl, maxWidth: 640),
          context,
        );
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final media = kExerciseMedia[widget.exercise.name];
    final muscleColor = ExerciseCatalog.colorFor(widget.exercise.muscleGroup);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceMD,
        48,
        AppTheme.spaceMD,
        AppTheme.spaceMD,
      ),
      child: GlassCard(
        accentBarColor: muscleColor,
        padding: const EdgeInsets.all(AppTheme.spaceLG),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: AppTheme.spaceMD),
                    decoration: BoxDecoration(
                      color: pal.track,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.exercise.name,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                              color: pal.text,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _chip(
                                pal,
                                widget.exercise.muscleGroup,
                                muscleColor,
                              ),
                              if (media != null && media.target.isNotEmpty)
                                _chip(pal, media.target, pal.mint),
                              if (media != null && media.equipment.isNotEmpty)
                                _chip(pal, media.equipment, pal.sky),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close_rounded, color: pal.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: AppTheme.spaceMD),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.radiusLG),
                  child: Stack(
                    children: [
                      Container(
                        height: 220,
                        width: double.infinity,
                        color: Colors.black,
                        child: media == null
                            ? Center(
                                child: Icon(
                                  widget.exercise.icon,
                                  size: 48,
                                  color: muscleColor,
                                ),
                              )
                            : IndexedStack(
                                index: _showEnd ? 1 : 0,
                                sizing: StackFit.expand,
                                children: [
                                  _cachedFrame(media.startUrl, muscleColor, pal),
                                  _cachedFrame(media.endUrl, muscleColor, pal),
                                ],
                              ),
                      ),
                      if (media != null)
                        Positioned(
                          left: 10,
                          bottom: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _showEnd ? 'PEAK' : 'START',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.0,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      if (media != null)
                        Positioned(
                          right: 8,
                          bottom: 6,
                          child: IconButton.filledTonal(
                            onPressed: () {
                              HitHaptics.selectionClick();
                              setState(() => _playing = !_playing);
                            },
                            icon: Icon(
                              _playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 18,
                            ),
                            tooltip: _playing ? 'Pause demo' : 'Play demo',
                          ),
                        ),
                    ],
                  ),
                ),
                if (media != null && media.steps.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.spaceMD),
                  Text(
                    'FORM CUES',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                      color: pal.textMuted,
                    ),
                  ),
                  const SizedBox(height: AppTheme.spaceSM),
                  for (var i = 0; i < media.steps.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 20,
                          height: 20,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: muscleColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: muscleColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            media.steps[i],
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.45,
                              color: pal.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cachedFrame(String url, Color muscleColor, HitPalette pal) {
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.contain,
      memCacheWidth: 640,
      maxWidthDiskCache: 720,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      placeholder: (_, _) => Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          color: muscleColor,
        ),
      ),
      errorWidget: (_, _, _) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(widget.exercise.icon, size: 42, color: muscleColor),
          const SizedBox(height: 8),
          Text(
            'Connect to internet to load demo',
            style: TextStyle(fontSize: 12, color: pal.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _chip(HitPalette pal, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: color,
        ),
      ),
    );
  }
}

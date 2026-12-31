import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../data/exercise_catalog.dart';
import '../data/exercise_media.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import 'exercise_demo_sheet.dart';

class ExerciseTile extends StatelessWidget {
  final Exercise exercise;
  final int doneCount;
  final VoidCallback onTap;

  const ExerciseTile({
    super.key,
    required this.exercise,
    required this.doneCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);
    final muscleColor = ExerciseCatalog.colorFor(exercise.muscleGroup);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spaceMD,
        vertical: 3,
      ),
      child: Material(
        color: pal.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLG),
          side: BorderSide(color: pal.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.spaceSM,
              vertical: 11,
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                  child: Container(
                    width: 42,
                    height: 42,
                    color: muscleColor.withValues(alpha: 0.12),
                    child: kExerciseMedia[exercise.name] != null
                        ? CachedNetworkImage(
                            imageUrl: kExerciseMedia[exercise.name]!.imageUrl,
                            fit: BoxFit.cover,
                            memCacheWidth: 96,
                            memCacheHeight: 96,
                            maxWidthDiskCache: 180,
                            fadeInDuration: const Duration(milliseconds: 120),
                            placeholder: (_, _) => Icon(
                              exercise.icon,
                              color: muscleColor,
                              size: 19,
                            ),
                            errorWidget: (_, _, _) => Icon(
                              exercise.icon,
                              color: muscleColor,
                              size: 19,
                            ),
                          )
                        : Icon(
                            exercise.icon,
                            color: muscleColor,
                            size: 19,
                          ),
                  ),
                ),
                const SizedBox(width: AppTheme.spaceSM),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        exercise.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: pal.text,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${exercise.type.label} · ${exercise.muscleGroup}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: pal.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppTheme.spaceXS),
                IconButton(
                  onPressed: () => showExerciseDemoSheet(context, exercise),
                  icon: Icon(
                    Icons.play_circle_outline_rounded,
                    color: pal.textMuted,
                    size: 20,
                  ),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Watch demo',
                ),
                if (doneCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: pal.accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_rounded,
                          size: 13,
                          color: pal.accentText,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '$doneCount',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: pal.accentText,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Icon(
                    Icons.add_rounded,
                    color: pal.textMuted,
                    size: 20,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

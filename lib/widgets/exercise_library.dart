import 'package:flutter/material.dart';
import '../data/exercise_catalog.dart';
import '../models/models.dart';
import '../services/hit_settings.dart';
import '../theme/app_theme.dart';
import 'exercise_tile.dart';

class ExerciseLibrary extends StatefulWidget {
  final Map<String, int> doneCounts;
  final void Function(Exercise exercise) onSelect;

  const ExerciseLibrary({
    super.key,
    required this.doneCounts,
    required this.onSelect,
  });

  @override
  State<ExerciseLibrary> createState() => _ExerciseLibraryState();
}

class _ExerciseLibraryState extends State<ExerciseLibrary> {
  final _searchController = TextEditingController();
  String _selectedFilter = 'All';

  List<Exercise> get _filtered {
    var result = ExerciseCatalog.all;
    if (_selectedFilter != 'All') {
      result = result
          .where((e) => e.muscleGroup == _selectedFilter)
          .toList();
    }
    final query = _searchController.text.toLowerCase();
    if (query.isNotEmpty) {
      result = result
          .where((e) => e.name.toLowerCase().contains(query))
          .toList();
    }
    return result;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);

    final grouped = <String, List<Exercise>>{};
    for (final ex in filtered) {
      grouped.putIfAbsent(ex.muscleGroup, () => []).add(ex);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMD),
          child: TextField(
            controller: _searchController,
            cursorColor: pal.accentText,
            decoration: InputDecoration(
              hintText: 'Search ${ExerciseCatalog.all.length} exercises...',
              prefixIcon: Icon(
                Icons.search_rounded,
                color: pal.textMuted,
              ),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: Icon(
                        Icons.clear_rounded,
                        color: pal.textMuted,
                      ),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceMD,
                vertical: 12,
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(height: AppTheme.spaceSM),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMD),
            itemCount: ExerciseCatalog.muscleGroups.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final filter = ExerciseCatalog.muscleGroups[index];
              final isSelected = filter == _selectedFilter;
              final dotColor = filter == 'All'
                  ? pal.accentText
                  : ExerciseCatalog.colorFor(filter);

              return GestureDetector(
                onTap: () {
                  HitHaptics.selectionClick();
                  setState(() => _selectedFilter = filter);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected ? pal.accent : pal.surfaceAlt,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: isSelected ? Colors.transparent : pal.hairline,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isSelected && filter != 'All') ...[
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        filter,
                        style: TextStyle(
                          color: isSelected ? pal.onAccent : pal.text,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppTheme.spaceSM),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppTheme.spaceXL),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.search_off_rounded,
                    size: 28,
                    color: pal.textMuted,
                  ),
                  const SizedBox(height: AppTheme.spaceSM),
                  Text(
                    'No exercises match "${_searchController.text}"',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: pal.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Builder(
            builder: (context) {
              final rows = <Object>[];
              for (final entry in grouped.entries) {
                rows.add((entry.key, entry.value.length));
                rows.addAll(entry.value);
              }
              return ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final item = rows[index];
                  if (item is (String, int)) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppTheme.spaceLG,
                        AppTheme.spaceMD,
                        AppTheme.spaceLG,
                        AppTheme.spaceXS,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 4,
                            height: 12,
                            decoration: BoxDecoration(
                              color: ExerciseCatalog.colorFor(item.$1),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${item.$1.toUpperCase()} · ${item.$2}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                              color: pal.textMuted,
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  final ex = item as Exercise;
                  return ExerciseTile(
                    exercise: ex,
                    doneCount: widget.doneCounts[ex.name] ?? 0,
                    onTap: () => widget.onSelect(ex),
                  );
                },
              );
            },
          ),
      ],
    );
  }
}

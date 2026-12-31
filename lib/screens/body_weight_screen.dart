import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../data/food_catalog.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../services/hit_settings.dart';
import '../theme/app_theme.dart';
import '../theme/aurora_background.dart';
import '../theme/glass_card.dart';
import '../widgets/hit_widgets.dart';
import 'diet_planner_screen.dart';

class BodyWeightScreen extends StatefulWidget {
  const BodyWeightScreen({super.key});

  @override
  State<BodyWeightScreen> createState() => _BodyScreenState();
}

class _BodyScreenState extends State<BodyWeightScreen> {
  final NumberFormat _fmt = NumberFormat('#,##0.0');
  final NumberFormat _fmtInt = NumberFormat('#,##0');

  static const _proteinColor = AppTheme.protein;
  static const _carbColor = AppTheme.carbs;
  static const _fatColor = AppTheme.fat;

  late final Stream<List<BodyWeightRow>> _weightsStream =
      DatabaseProvider.instance.watchBodyWeights();

  final _inputCtrl = TextEditingController();
  String? _inputError;

  late final Stream<List<FoodEntryRow>> _foodStream =
      DatabaseProvider.instance.watchFoodEntriesForDay(DateTime.now());

  DietGoals _goals = const DietGoals();
  StreamSubscription<DietGoals>? _goalsSub;

  @override
  void initState() {
    super.initState();
    _goalsSub = DatabaseProvider.instance.watchDietGoals().listen((g) {
      if (mounted) setState(() => _goals = g);
    });
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _goalsSub?.cancel();
    super.dispose();
  }

  Future<void> _saveWeight() async {
    final text = _inputCtrl.text.trim().replaceAll(',', '.');
    final value = double.tryParse(text);

    if (value == null || value <= 20 || value >= 400) {
      setState(() => _inputError = 'Enter a valid weight (e.g., 74.5)');
      return;
    }

    await DatabaseProvider.instance.insertBodyWeight(
      date: DateTime.now(),
      weightKg: value,
    );

    if (mounted) {
      _inputCtrl.clear();
      setState(() => _inputError = null);
      HitHaptics.mediumImpact();
    }
  }

  Future<void> _showFoodPicker() async {
    final searchCtrl = TextEditingController();
    var category = 'All';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final pal = AppTheme.paletteOf(sheetContext);
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final foods = FoodCatalog.search(searchCtrl.text, category);

            return Container(
              height: MediaQuery.of(sheetContext).size.height * 0.85,
              decoration: BoxDecoration(
                color: pal.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppTheme.radius2XL),
                ),
                border: Border(top: BorderSide(color: pal.hairline)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: pal.track,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppTheme.spaceLG,
                      AppTheme.spaceMD,
                      AppTheme.spaceSM,
                      AppTheme.spaceSM,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Add food',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: pal.text,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded, color: pal.textMuted),
                          onPressed: () => Navigator.pop(sheetContext),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.spaceMD,
                    ),
                    child: TextField(
                      controller: searchCtrl,
                      autofocus: false,
                      decoration: const InputDecoration(
                        hintText: 'Search 75+ foods…',
                        prefixIcon: Icon(Icons.search_rounded),
                        isDense: true,
                      ),
                      onChanged: (_) => setSheetState(() {}),
                    ),
                  ),
                  const SizedBox(height: AppTheme.spaceSM),
                  SizedBox(
                    height: 40,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.spaceMD,
                      ),
                      itemCount: FoodCatalog.categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, index) {
                        final c = FoodCatalog.categories[index];
                        return HitChip(
                          label: c,
                          selected: c == category,
                          onTap: () => setSheetState(() => category = c),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: AppTheme.spaceSM),
                  Expanded(
                    child: foods.isEmpty
                        ? Center(
                            child: Text(
                              'No foods found',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: pal.textMuted,
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.only(
                              bottom: AppTheme.spaceSM,
                            ),
                            itemCount: foods.length,
                            itemBuilder: (context, index) {
                              final food = foods[index];
                              return ListTile(
                                dense: true,
                                title: Text(
                                  food.name,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: pal.text,
                                  ),
                                ),
                                subtitle: Text(
                                  '${food.kcal.round()} kcal / 100 ${food.unit}\n'
                                  'P ${_trim(food.protein)}g · '
                                  'C ${_trim(food.carbs)}g · '
                                  'F ${_trim(food.fat)}g',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: pal.textMuted,
                                  ),
                                ),
                                isThreeLine: true,
                                trailing: Icon(
                                  Icons.add_circle_outline_rounded,
                                  size: 21,
                                  color: pal.accentText,
                                ),
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  _showAmountDialog(food);
                                },
                              );
                            },
                          ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.all(AppTheme.spaceMD),
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _showQuickCaloriesDialog();
                        },
                        icon: const Icon(Icons.bolt_rounded, size: 18),
                        label: const Text('Quick add — calories only'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    searchCtrl.dispose();
  }

  Future<void> _showAmountDialog(FoodItem food) async {
    final amountCtrl = TextEditingController(
      text: food.servings.isNotEmpty
          ? food.servings.first.amount.toString()
          : '100',
    );
    var chosenLabel =
        food.servings.isNotEmpty ? food.servings.first.label : '';

    final result = await showDialog<({double amount, String label})>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final pal = AppTheme.paletteOf(dialogContext);
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final amount = double.tryParse(amountCtrl.text) ?? 0;
            final factor = amount / 100;
            final kcal = food.kcal * factor;
            final p = food.protein * factor;
            final c = food.carbs * factor;
            final f = food.fat * factor;

            return AlertDialog(
              title: Text(food.name),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: amountCtrl,
                    autofocus: true,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    decoration: InputDecoration(
                      labelText:
                          'Amount (${food.unit == 'ml' ? 'ml' : 'grams'})',
                      suffixText: food.unit,
                    ),
                    onChanged: (_) => setDialogState(() => chosenLabel = ''),
                  ),
                  const SizedBox(height: AppTheme.spaceMD),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in food.servings)
                        ActionChip(
                          label: Text(s.label),
                          onPressed: () {
                            amountCtrl.text = s.amount.toString();
                            setDialogState(() => chosenLabel = s.label);
                          },
                        ),
                      if (food.servings.isEmpty)
                        for (final g in [50, 100, 150, 200])
                          ActionChip(
                            label: Text('$g${food.unit}'),
                            onPressed: () {
                              amountCtrl.text = g.toString();
                              setDialogState(() => chosenLabel = '');
                            },
                          ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.spaceMD),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppTheme.spaceMD),
                    decoration: BoxDecoration(
                      color: pal.surfaceAlt,
                      borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                      border: Border.all(color: pal.hairline),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '${kcal.round()} kcal',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: pal.accentText,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Protein ${_trim(p)}g · '
                          'Carbs ${_trim(c)}g · '
                          'Fat ${_trim(f)}g',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: pal.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final a = double.tryParse(amountCtrl.text);
                    if (a == null || a <= 0) return;
                    final label = chosenLabel.isNotEmpty
                        ? chosenLabel
                        : '${_trim(a)} ${food.unit}';
                    Navigator.pop(dialogContext, (amount: a, label: label));
                  },
                  child: const Text('Add'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result != null) {
      final factor = result.amount / 100;
      await DatabaseProvider.instance.insertFoodEntry(
        date: DateTime.now(),
        name: food.name,
        calories: food.kcal * factor,
        proteinG: food.protein * factor,
        carbsG: food.carbs * factor,
        fatG: food.fat * factor,
        servingLabel: result.label,
      );
      if (mounted) HitHaptics.mediumImpact();
    }
    amountCtrl.dispose();
  }

  Future<void> _showQuickCaloriesDialog() async {
    final nameCtrl = TextEditingController();
    final kcalCtrl = TextEditingController();
    final proteinCtrl = TextEditingController();

    final result =
        await showDialog<({String name, double kcal, double protein})>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Quick add'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Item (optional)',
                hintText: 'e.g., Meal',
                prefixIcon: Icon(Icons.restaurant_rounded),
              ),
            ),
            const SizedBox(height: AppTheme.spaceMD),
            TextField(
              controller: kcalCtrl,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
              ],
              decoration: const InputDecoration(
                labelText: 'Calories (kcal)',
                hintText: 'e.g., 350',
                prefixIcon: Icon(Icons.local_fire_department_rounded),
              ),
            ),
            const SizedBox(height: AppTheme.spaceMD),
            TextField(
              controller: proteinCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
              ],
              decoration: const InputDecoration(
                labelText: 'Protein (g, optional)',
                hintText: 'e.g., 20',
                prefixIcon: Icon(Icons.fitness_center_rounded),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final kcal = double.tryParse(kcalCtrl.text);
              if (kcal == null || kcal <= 0) return;
              Navigator.pop(dialogContext, (
                name: nameCtrl.text.trim().isEmpty
                    ? 'Quick add'
                    : nameCtrl.text.trim(),
                kcal: kcal,
                protein: double.tryParse(proteinCtrl.text) ?? 0,
              ));
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (result != null) {
      await DatabaseProvider.instance.insertFoodEntry(
        date: DateTime.now(),
        name: result.name,
        calories: result.kcal,
        proteinG: result.protein,
        servingLabel: '',
      );
      if (mounted) HitHaptics.mediumImpact();
    }
    nameCtrl.dispose();
    kcalCtrl.dispose();
    proteinCtrl.dispose();
  }

  Future<void> _showGoalsDialog() async {
    final kcalCtrl = TextEditingController(text: _goals.calories.toString());
    final pCtrl = TextEditingController(text: _goals.protein.toString());
    final cCtrl = TextEditingController(text: _goals.carbs.toString());
    final fCtrl = TextEditingController(text: _goals.fat.toString());

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Daily goals'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _goalField(
              kcalCtrl,
              'Calories (kcal)',
              Icons.local_fire_department_rounded,
            ),
            const SizedBox(height: AppTheme.spaceMD),
            _goalField(pCtrl, 'Protein (g)', Icons.fitness_center_rounded),
            const SizedBox(height: AppTheme.spaceMD),
            _goalField(cCtrl, 'Carbs (g)', Icons.grain_rounded),
            const SizedBox(height: AppTheme.spaceMD),
            _goalField(fCtrl, 'Fat (g)', Icons.water_drop_outlined),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final kcal = int.tryParse(kcalCtrl.text);
              final p = int.tryParse(pCtrl.text);
              final c = int.tryParse(cCtrl.text);
              final f = int.tryParse(fCtrl.text);
              if (kcal == null ||
                  kcal <= 0 ||
                  p == null ||
                  c == null ||
                  f == null) {
                return;
              }
              Navigator.pop(dialogContext, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (result == true) {
      final db = DatabaseProvider.instance;
      await db.setSetting('calorie_goal', kcalCtrl.text);
      await db.setSetting('protein_goal', pCtrl.text);
      await db.setSetting('carb_goal', cCtrl.text);
      await db.setSetting('fat_goal', fCtrl.text);
    }
    kcalCtrl.dispose();
    pCtrl.dispose();
    cCtrl.dispose();
    fCtrl.dispose();
  }

  Widget _goalField(TextEditingController ctrl, String label, IconData icon) {
    return TextField(
      controller: ctrl,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        isDense: true,
      ),
    );
  }

  String _trim(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              ScreenTitle(
                'Diet',
                subtitle: DateFormat('EEEE, MMM d')
                    .format(DateTime.now())
                    .toUpperCase(),
              ),
              const SizedBox(height: AppTheme.spaceXS),
              Expanded(child: _buildDietView()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickAddBar(ThemeData theme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            controller: _inputCtrl,
            onChanged: (_) {
              if (_inputError != null) {
                setState(() => _inputError = null);
              }
            },
            onSubmitted: (_) => _saveWeight(),
            textInputAction: TextInputAction.done,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              hintText: "Today's weight…",
              errorText: _inputError,
              errorStyle: const TextStyle(fontSize: 11),
              prefixIcon: const Icon(Icons.monitor_weight_outlined),
              suffixText: 'kg',
            ),
          ),
        ),
        const SizedBox(width: AppTheme.spaceSM),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: _saveWeight,
            style: FilledButton.styleFrom(
              minimumSize: const Size(80, 52),
              padding: const EdgeInsets.symmetric(horizontal: 20),
            ),
            child: const Text('Log'),
          ),
        ),
      ],
    );
  }

  Widget _buildWeightHero(
    ThemeData theme,
    HitPalette pal,
    List<BodyWeightRow> entries,
  ) {
    final latest = entries.last;
    final previous =
        entries.length >= 2 ? entries[entries.length - 2] : null;
    final delta = previous != null ? latest.weightKg - previous.weightKg : null;
    final totalDelta = latest.weightKg - entries.first.weightKg;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'CURRENT WEIGHT',
          style: theme.textTheme.labelSmall?.copyWith(
            letterSpacing: 1.4,
            fontWeight: FontWeight.w700,
            color: pal.textMuted,
          ),
        ),
        const SizedBox(height: AppTheme.spaceXS),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: latest.weightKg),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => Text(
                _fmt.format(value),
                style: theme.textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.8,
                  color: pal.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'kg',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: pal.accentText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTheme.spaceMD),
        GlassCard(
          padding: EdgeInsets.zero,
          child: IntrinsicHeight(
            child: Row(
              children: [
                _deltaCell(theme, pal, 'SINCE LAST', delta),
                _vd(pal),
                _deltaCell(theme, pal, 'SINCE START', totalDelta),
                _vd(pal),
                _cell(theme, pal, '${entries.length}', 'ENTRIES'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _vd(HitPalette pal) => Container(
        width: 1,
        margin: const EdgeInsets.symmetric(vertical: 12),
        color: pal.hairline,
      );

  Widget _cell(ThemeData theme, HitPalette pal, String value, String label) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          children: [
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: pal.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 9,
                letterSpacing: 1.1,
                color: pal.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _deltaCell(
    ThemeData theme,
    HitPalette pal,
    String label,
    double? delta,
  ) {
    final isUp = (delta ?? 0) >= 0;
    final color = delta == null
        ? pal.textMuted
        : (isUp ? pal.coral : pal.mint);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  delta == null
                      ? Icons.remove
                      : (isUp
                          ? Icons.arrow_upward_rounded
                          : Icons.arrow_downward_rounded),
                  size: 13,
                  color: color,
                ),
                const SizedBox(width: 4),
                Text(
                  delta == null
                      ? '—'
                      : '${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(1)}',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 9,
                letterSpacing: 1.1,
                color: pal.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChartCard(
    ThemeData theme,
    HitPalette pal,
    List<BodyWeightRow> entries,
  ) {
    final firstDate = entries.first.date;

    final spots = <FlSpot>[
      for (final e in entries)
        FlSpot(
          e.date.difference(firstDate).inDays.toDouble(),
          e.weightKg,
        ),
    ];

    final weights = entries.map((e) => e.weightKg).toList();
    final minY = weights.reduce((a, b) => a < b ? a : b) - 1.5;
    final maxY = weights.reduce((a, b) => a > b ? a : b) + 1.5;

    return GlassCard(
      child: SizedBox(
        height: 200,
        child: LineChart(
          LineChartData(
            minY: minY,
            maxY: maxY,
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: 1,
              getDrawingHorizontalLine: (v) => FlLine(
                color: pal.hairline,
                strokeWidth: 1,
              ),
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              rightTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 36,
                  getTitlesWidget: (value, meta) => Text(
                    value.toStringAsFixed(0),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: pal.textMuted,
                      fontSize: 9.5,
                    ),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: _labelInterval(entries.length),
                  getTitlesWidget: (value, meta) {
                    final date = firstDate.add(Duration(days: value.toInt()));
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        DateFormat('d MMM').format(date),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: pal.textMuted,
                          fontSize: 9.5,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            borderData: FlBorderData(show: false),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: true,
                preventCurveOverShooting: true,
                gradient: LinearGradient(colors: [pal.accent, pal.mint]),
                barWidth: 3,
                dotData: FlDotData(
                  show: true,
                  getDotPainter: (spot, percent, barData, index) =>
                      FlDotCirclePainter(
                    radius: 4.5,
                    color: pal.accentText,
                    strokeWidth: 2,
                    strokeColor: pal.surface,
                  ),
                ),
                belowBarData: BarAreaData(
                  show: true,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      pal.accent.withValues(alpha: 0.18),
                      pal.accent.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ],
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => pal.surfaceAlt,
                getTooltipItems: (spots) => spots
                    .map((s) => LineTooltipItem(
                          '${s.y.toStringAsFixed(1)} kg',
                          TextStyle(
                            color: pal.text,
                            fontWeight: FontWeight.w700,
                          ),
                        ))
                    .toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  double _labelInterval(int count) {
    if (count <= 7) return 1;
    if (count <= 14) return 2;
    if (count <= 30) return 5;
    return 10;
  }

  Widget _buildChartHint(ThemeData theme, HitPalette pal) {
    return GlassCard(
      child: Row(
        children: [
          Icon(Icons.show_chart_rounded, color: pal.accentText, size: 22),
          const SizedBox(width: AppTheme.spaceMD),
          Expanded(
            child: Text(
              'One more entry and your trend line appears here.',
              style: theme.textTheme.bodyMedium?.copyWith(color: pal.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildHistoryList(
    ThemeData theme,
    HitPalette pal,
    List<BodyWeightRow> entries,
  ) {
    final display = entries.reversed.toList();
    return [
      for (var i = 0; i < display.length; i++)
        _buildWeightEntryRow(
          theme,
          pal,
          display[i],
          i + 1 < display.length ? display[i + 1] : null,
        ),
    ];
  }

  Widget _buildWeightEntryRow(
    ThemeData theme,
    HitPalette pal,
    BodyWeightRow entry,
    BodyWeightRow? prev,
  ) {
    final delta = prev != null ? entry.weightKg - prev.weightKg : null;
    final isUp = (delta ?? 0) >= 0;
    final pillColor = isUp ? pal.coral : pal.mint;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.spaceXS),
      child: Dismissible(
        key: ValueKey('weight-${entry.id}'),
        direction: DismissDirection.endToStart,
        onDismissed: (direction) {
          HitHaptics.lightImpact();
          DatabaseProvider.instance.deleteBodyWeight(entry.id);
        },
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: AppTheme.spaceLG),
          decoration: BoxDecoration(
            color: pal.coral,
            borderRadius: BorderRadius.circular(AppTheme.radiusXL),
          ),
          child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
        ),
        child: GlassCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spaceMD,
            vertical: 14,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      DateFormat('EEE, MMM d').format(entry.date),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: pal.text,
                      ),
                    ),
                    Text(
                      DateFormat('HH:mm').format(entry.date),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: pal.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (delta != null)
                Container(
                  margin: const EdgeInsets.only(right: AppTheme.spaceMD),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: pillColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isUp
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 12,
                        color: pillColor,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(1)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: pillColor,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              Text(
                '${_fmt.format(entry.weightKg)} kg',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: pal.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWeightEmptyState(ThemeData theme, HitPalette pal) {
    return GlassCard(
      child: Row(
        children: [
          Icon(Icons.scale_rounded, color: pal.textMuted, size: 22),
          const SizedBox(width: AppTheme.spaceMD),
          Expanded(
            child: Text(
              "Enter today's weight above and tap Log. The trend line starts after your second weigh-in.",
              style: theme.textTheme.bodyMedium?.copyWith(
                color: pal.textMuted,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDietView() {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);

    return StreamBuilder<List<FoodEntryRow>>(
      stream: _foodStream,
      builder: (context, snapshot) {
        final entries = snapshot.data ?? [];

        final consumed = entries.fold(0.0, (a, e) => a + e.calories);
        final protein = entries.fold(0.0, (a, e) => a + e.proteinG);
        final carbs = entries.fold(0.0, (a, e) => a + e.carbsG);
        final fat = entries.fold(0.0, (a, e) => a + e.fatG);

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.spaceLG,
            AppTheme.spaceMD,
            AppTheme.spaceLG,
            112,
          ),
          children: [
            _buildCalorieCard(theme, pal, consumed, entries.length),
            const SizedBox(height: AppTheme.spaceMD),
            _buildMacroCard(theme, pal, protein, carbs, fat),
            const SizedBox(height: AppTheme.spaceMD),
            _buildQuickActions(theme),
            const SizedBox(height: AppTheme.spaceMD),
            const DietPlannerSection(),
            const SectionHeader('BODY WEIGHT'),
            StreamBuilder<List<BodyWeightRow>>(
              stream: _weightsStream,
              builder: (context, wSnap) {
                final newest = wSnap.data ?? [];
                final wEntries = newest.reversed.toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildQuickAddBar(theme),
                    const SizedBox(height: AppTheme.spaceMD),
                    if (wEntries.isEmpty)
                      _buildWeightEmptyState(theme, pal)
                    else ...[
                      _buildWeightHero(theme, pal, wEntries),
                      const SizedBox(height: AppTheme.spaceMD),
                      wEntries.length >= 2
                          ? _buildChartCard(theme, pal, wEntries)
                          : _buildChartHint(theme, pal),
                      const SizedBox(height: AppTheme.spaceSM),
                      ..._buildHistoryList(theme, pal, wEntries),
                    ],
                  ],
                );
              },
            ),
            if (entries.isEmpty)
              _buildDietEmptyState(theme, pal)
            else ...[
              const SectionHeader("TODAY'S LOG"),
              ..._buildFoodEntryList(theme, pal, entries),
            ],
          ],
        );
      },
    );
  }

  Widget _buildCalorieCard(
    ThemeData theme,
    HitPalette pal,
    double consumed,
    int entryCount,
  ) {
    final progress = (consumed / _goals.calories).clamp(0.0, 1.0);
    final remaining = _goals.calories - consumed.round();
    final over = remaining < 0;

    return GlassCard(
      glow: true,
      padding: const EdgeInsets.all(AppTheme.spaceLG),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                'TODAY',
                style: theme.textTheme.labelSmall?.copyWith(
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w700,
                  color: pal.textMuted,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: Icon(Icons.tune_rounded, size: 18, color: pal.textMuted),
                onPressed: _showGoalsDialog,
                tooltip: 'Edit goals',
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceXS),
          GlowRing(
            progress: progress,
            size: 164,
            strokeWidth: 11,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _fmtInt.format(over ? -remaining : remaining),
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.5,
                    color: pal.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  over ? 'kcal over' : 'kcal left',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: pal.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.spaceMD),
          Text(
            '${_fmtInt.format(consumed.round())} of '
            '${_fmtInt.format(_goals.calories)} kcal · '
            '$entryCount ${entryCount == 1 ? 'entry' : 'entries'}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: pal.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMacroCard(
    ThemeData theme,
    HitPalette pal,
    double protein,
    double carbs,
    double fat,
  ) {
    return GlassCard(
      child: Column(
        children: [
          _macroRow(
            theme,
            pal,
            label: 'Protein',
            color: _proteinColor,
            value: protein,
            goal: _goals.protein,
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: pal.hairline),
          const SizedBox(height: 14),
          _macroRow(
            theme,
            pal,
            label: 'Carbs',
            color: _carbColor,
            value: carbs,
            goal: _goals.carbs,
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: pal.hairline),
          const SizedBox(height: 14),
          _macroRow(
            theme,
            pal,
            label: 'Fat',
            color: _fatColor,
            value: fat,
            goal: _goals.fat,
          ),
        ],
      ),
    );
  }

  Widget _macroRow(
    ThemeData theme,
    HitPalette pal, {
    required String label,
    required Color color,
    required double value,
    required int goal,
  }) {
    final progress = goal > 0 ? (value / goal).clamp(0.0, 1.0) : 0.0;

    return Column(
      children: [
        Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: pal.text,
                ),
              ),
            ),
            Text(
              '${_trim(value)} / $goal g',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: pal.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        GradientBar(
          progress: progress,
          height: 5,
          colors: [color.withValues(alpha: 0.6), color],
        ),
      ],
    );
  }

  Widget _buildQuickActions(ThemeData theme) {
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: _showFoodPicker,
            icon: const Icon(Icons.restaurant_menu_rounded, size: 19),
            label: const Text('Add food'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
          ),
        ),
        const SizedBox(width: AppTheme.spaceSM),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _showQuickCaloriesDialog,
            icon: const Icon(Icons.bolt_rounded, size: 19),
            label: const Text('Quick kcal'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildFoodEntryList(
    ThemeData theme,
    HitPalette pal,
    List<FoodEntryRow> entries,
  ) {
    return [
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.only(bottom: AppTheme.spaceXS),
          child: Dismissible(
            key: ValueKey('food-${e.id}'),
            direction: DismissDirection.endToStart,
            onDismissed: (direction) {
              HitHaptics.lightImpact();
              DatabaseProvider.instance.deleteFoodEntry(e.id);
            },
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: AppTheme.spaceLG),
              decoration: BoxDecoration(
                color: pal.coral,
                borderRadius: BorderRadius.circular(AppTheme.radiusXL),
              ),
              child: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.white,
              ),
            ),
            child: GlassCard(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceMD,
                vertical: 14,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.name,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: pal.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${e.servingLabel.isEmpty ? '' : '${e.servingLabel} · '}${DateFormat('HH:mm').format(e.date)}\n'
                          'P ${_trim(e.proteinG)}g · C ${_trim(e.carbsG)}g · F ${_trim(e.fatG)}g',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: pal.textMuted,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppTheme.spaceMD),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${e.calories.round()}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: pal.accentText,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        'kcal',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: pal.textMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  Widget _buildDietEmptyState(ThemeData theme, HitPalette pal) {
    return Padding(
      padding: const EdgeInsets.only(top: AppTheme.spaceLG),
      child: GlassCard(
        child: Row(
          children: [
            Icon(Icons.restaurant_rounded, color: pal.textMuted, size: 22),
            const SizedBox(width: AppTheme.spaceMD),
            Expanded(
              child: Text(
                'No meals logged today. Search the catalog or quick-add calories above.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: pal.textMuted,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_provider.dart';
import '../services/hit_settings.dart';
import '../theme/app_theme.dart';
import '../theme/glass_card.dart';
import '../widgets/hit_widgets.dart';

class _MealOption {
  const _MealOption(this.name, this.short, this.p, this.c, this.f);

  final String name;
  final String short;
  final int p;
  final int c;
  final int f;

  int get kcal => p * 4 + c * 4 + f * 9;
}

class _MealSlot {
  const _MealSlot(this.label, this.icon, this.share, this.options);

  final String label;
  final IconData icon;
  final double share;
  final List<_MealOption> options;
}

const _slots = [
  _MealSlot('BREAKFAST', Icons.free_breakfast_rounded, 0.25, [
    _MealOption('Oats, whey & banana', 'Oats & whey', 42, 70, 16),
    _MealOption('3-egg scramble, 2 toast & fruit', 'Egg toast', 30, 60, 26),
    _MealOption('Greek yogurt, granola & berries', 'Yogurt bowl', 34, 54, 18),
    _MealOption('Peanut-butter toast & milk', 'PB toast', 26, 66, 26),
  ]),
  _MealSlot('LUNCH', Icons.lunch_dining_rounded, 0.30, [
    _MealOption('Chicken, rice & veg bowl', 'Chicken rice', 48, 95, 18),
    _MealOption('Paneer, rice & dal bowl', 'Paneer bowl', 32, 100, 30),
    _MealOption('Egg & rice bowl + salad', 'Egg rice', 26, 98, 20),
    _MealOption('Chicken pasta salad', 'Pasta bowl', 40, 88, 22),
  ]),
  _MealSlot('DINNER', Icons.dinner_dining_rounded, 0.30, [
    _MealOption('Chicken, potatoes & greens', 'Chicken plate', 46, 80, 20),
    _MealOption('Fish, rice & vegetables', 'Fish & rice', 42, 85, 18),
    _MealOption('Dal, rice & veggies', 'Dal & rice', 24, 92, 20),
    _MealOption('Tofu noodle stir-fry', 'Tofu noodles', 32, 82, 24),
  ]),
  _MealSlot('SNACK', Icons.blender_rounded, 0.15, [
    _MealOption('Whey shake & almonds', 'Whey & nuts', 30, 12, 16),
    _MealOption('Fruit & Greek yogurt', 'Fruit & yogurt', 16, 34, 6),
    _MealOption('Protein bar & milk', 'Bar & milk', 28, 34, 10),
    _MealOption('Roasted chickpeas & fruit', 'Chana & fruit', 16, 48, 8),
  ]),
];

const _activities = [
  ('Sedentary', 1.2, 'desk-bound, little or no exercise'),
  ('Light', 1.375, 'light exercise 1-3 days / week'),
  ('Moderate', 1.55, 'moderate exercise 3-5 days / week'),
  ('High', 1.725, 'hard exercise 6-7 days / week'),
  ('Athlete', 1.9, 'hard daily exercise + physical job'),
];

class _DietPlan {
  const _DietPlan({
    required this.bmr,
    required this.tdee,
    required this.kcal,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.rate,
    required this.bmi,
  });

  final int bmr;
  final int tdee;
  final int kcal;
  final int protein;
  final int carbs;
  final int fat;
  final double rate;
  final double bmi;
}

class DietPlannerSection extends StatefulWidget {
  const DietPlannerSection({super.key});

  @override
  State<DietPlannerSection> createState() => _DietPlannerSectionState();
}

class _DietPlannerSectionState extends State<DietPlannerSection> {
  final NumberFormat _fmtInt = NumberFormat('#,##0');

  final _ageCtrl = TextEditingController();
  final _heightCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();

  bool _male = true;
  int _activityIdx = 2;
  int _goalIdx = 1;
  bool _expanded = false;

  final Map<int, int> _mealPick = {};

  static const _proteinColor = AppTheme.protein;
  static const _carbColor = AppTheme.carbs;
  static const _fatColor = AppTheme.fat;

  List<({String label, IconData icon, Color color, double mult, double pPerKg})>
      _goalDefs(HitPalette pal) => [
            (
              label: 'CUT',
              icon: Icons.trending_down_rounded,
              color: pal.coral,
              mult: 0.82,
              pPerKg: 2.2,
            ),
            (
              label: 'MAINTAIN',
              icon: Icons.trending_flat_rounded,
              color: pal.sky,
              mult: 1.0,
              pPerKg: 1.8,
            ),
            (
              label: 'BULK',
              icon: Icons.trending_up_rounded,
              color: pal.accentText,
              mult: 1.12,
              pPerKg: 2.0,
            ),
          ];

  @override
  void initState() {
    super.initState();

    void onChanged() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      _persistProfile();
    }

    _ageCtrl.addListener(onChanged);
    _heightCtrl.addListener(onChanged);
    _weightCtrl.addListener(onChanged);

    _load();

    DatabaseProvider.instance.watchBodyWeights().first.then((rows) {
      if (!mounted || rows.isEmpty) return;
      if (_weightCtrl.text.isEmpty) {
        _weightCtrl.text = _trimKg(rows.first.weightKg);
      }
    });
  }

  @override
  void dispose() {
    _ageCtrl.dispose();
    _heightCtrl.dispose();
    _weightCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    if (p.containsKey('hit.diet.male')) {
      _male = p.getBool('hit.diet.male') ?? true;
      _activityIdx = p.getInt('hit.diet.activity') ?? 2;
      _goalIdx = p.getInt('hit.diet.goal') ?? 1;
      final age = p.getString('hit.diet.age');
      final height = p.getString('hit.diet.height');
      final weight = p.getString('hit.diet.weight');
      if (age != null && age.isNotEmpty) _ageCtrl.text = age;
      if (height != null && height.isNotEmpty) {
        _heightCtrl.text = height;
      }
      if (weight != null && weight.isNotEmpty) {
        _weightCtrl.text = weight;
      }
      if (mounted) setState(() {});
    }
  }

  Future<void> _persistProfile() async {
    final p = await SharedPreferences.getInstance();
    p.setBool('hit.diet.male', _male);
    p.setString('hit.diet.age', _ageCtrl.text);
    p.setString('hit.diet.height', _heightCtrl.text);
    p.setString('hit.diet.weight', _weightCtrl.text);
    p.setInt('hit.diet.activity', _activityIdx);
    p.setInt('hit.diet.goal', _goalIdx);
  }

  void _toggleExpanded() {
    HitHaptics.selectionClick();
    setState(() => _expanded = !_expanded);
  }

  ({int age, int height, double weight})? get _body {
    final a = int.tryParse(_ageCtrl.text.trim());
    final h = int.tryParse(_heightCtrl.text.trim());
    final w = double.tryParse(_weightCtrl.text.trim().replaceAll(',', '.'));
    if (a == null || h == null || w == null) return null;
    if (a < 10 || a > 100) return null;
    if (h < 100 || h > 250) return null;
    if (w < 30 || w > 250) return null;
    return (age: a, height: h, weight: w);
  }

  _DietPlan? _computePlan(HitPalette pal) {
    final body = _body;
    if (body == null) return null;

    final goal = _goalDefs(pal)[_goalIdx];
    final bmr = (10 * body.weight +
            6.25 * body.height -
            5 * body.age +
            (_male ? 5 : -161))
        .round();
    final tdee = (bmr * _activities[_activityIdx].$2).round();
    final kcal = ((tdee * goal.mult) / 10).round() * 10;
    final protein = (body.weight * goal.pPerKg).round();
    final fat = (kcal * 0.25 / 9).round();
    final carbs = ((kcal - protein * 4 - fat * 9) / 4).round();
    final rate = (kcal - tdee) * 7 / 7700;
    final hM = body.height / 100;
    final bmi = body.weight / (hM * hM);

    return _DietPlan(
      bmr: bmr,
      tdee: tdee,
      kcal: kcal,
      protein: protein,
      carbs: carbs < 0 ? 0 : carbs,
      fat: fat,
      rate: rate,
      bmi: bmi,
    );
  }

  int _mealChoice(int slotIdx, int targetKcal) {
    final pick = _mealPick[slotIdx];
    if (pick != null) return pick;
    final options = _slots[slotIdx].options;
    var best = 0;
    for (var i = 1; i < options.length; i++) {
      if ((options[i].kcal - targetKcal).abs() <
          (options[best].kcal - targetKcal).abs()) {
        best = i;
      }
    }
    return best;
  }

  ({int kcal, int p, int c, int f}) _mealTotals(_DietPlan plan) {
    var kcal = 0, p = 0, c = 0, f = 0;
    for (var i = 0; i < _slots.length; i++) {
      final slotTarget = (plan.kcal * _slots[i].share).round();
      final m = _slots[i].options[_mealChoice(i, slotTarget)];
      kcal += m.kcal;
      p += m.p;
      c += m.c;
      f += m.f;
    }
    return (kcal: kcal, p: p, c: c, f: f);
  }

  Future<void> _applyGoals(_DietPlan plan) async {
    final db = DatabaseProvider.instance;
    await db.setSetting('calorie_goal', plan.kcal.toString());
    await db.setSetting('protein_goal', plan.protein.toString());
    await db.setSetting('carb_goal', plan.carbs.toString());
    await db.setSetting('fat_goal', plan.fat.toString());
    HitHaptics.mediumImpact();
    if (mounted) {
      setState(() => _expanded = false);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Daily goals updated — ${_fmtInt.format(plan.kcal)} kcal, ${plan.protein}g protein',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);
    final plan = _computePlan(pal);

    return GlassCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _buildHeaderRow(theme, pal, plan),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded
                ? _buildExpandedBody(theme, pal, plan)
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderRow(ThemeData theme, HitPalette pal, _DietPlan? plan) {
    final goalLabel = _goalDefs(pal)[_goalIdx].label;

    return InkWell(
      onTap: _toggleExpanded,
      borderRadius: BorderRadius.circular(AppTheme.radiusXL),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceMD,
          vertical: 14,
        ),
        child: Row(
          children: [
            Icon(Icons.calculate_outlined, size: 20, color: pal.accentText),
            const SizedBox(width: AppTheme.spaceSM),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Diet planner',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: pal.text,
                    ),
                  ),
                  Text(
                    plan == null
                        ? 'Calculate daily calories & macros from your stats'
                        : '${_fmtInt.format(plan.kcal)} kcal / day · ${goalLabel.toLowerCase()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: pal.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            AnimatedRotation(
              turns: _expanded ? 0.5 : 0,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: Icon(
                Icons.expand_more_rounded,
                size: 20,
                color: pal.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpandedBody(
    ThemeData theme,
    HitPalette pal,
    _DietPlan? plan,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(height: 1, color: pal.hairline),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.spaceMD,
            AppTheme.spaceXS,
            AppTheme.spaceMD,
            AppTheme.spaceLG,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader('YOUR STATS'),
              _buildSexChips(),
              const SizedBox(height: AppTheme.spaceMD),
              _buildFieldsRow(),
              const SectionHeader('ACTIVITY'),
              _buildActivityChips(theme, pal),
              const SectionHeader('GOAL'),
              _buildGoalTiles(theme, pal),
              if (plan == null) ...[
                const SizedBox(height: AppTheme.spaceLG),
                _buildHintCard(theme, pal),
              ] else ...[
                const SectionHeader('DAILY TARGET'),
                _buildTargetsCard(theme, pal, plan),
                const SectionHeader('MACROS'),
                _buildMacrosCard(theme, pal, plan),
                const SectionHeader('SAMPLE MEALS'),
                for (var i = 0; i < _slots.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppTheme.spaceMD),
                    child: _buildMealCard(theme, pal, plan, i),
                  ),
                _buildTotalsCard(theme, pal, plan),
                const SizedBox(height: AppTheme.spaceLG),
                _buildApplyButton(plan),
                const SizedBox(height: AppTheme.spaceMD),
                _buildFootnote(theme, pal),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSexChips() {
    return Row(
      children: [
        Expanded(
          child: HitChip(
            label: 'Male',
            icon: Icons.male_rounded,
            selected: _male,
            onTap: () {
              setState(() => _male = true);
              _persistProfile();
            },
          ),
        ),
        const SizedBox(width: AppTheme.spaceSM),
        Expanded(
          child: HitChip(
            label: 'Female',
            icon: Icons.female_rounded,
            selected: !_male,
            onTap: () {
              setState(() => _male = false);
              _persistProfile();
            },
          ),
        ),
      ],
    );
  }

  Widget _numField(
    TextEditingController ctrl,
    String label,
    String suffix, {
    bool decimal = false,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          RegExp(decimal ? r'^\d*\.?\d*' : r'^\d*'),
        ),
      ],
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        isDense: true,
      ),
    );
  }

  Widget _buildFieldsRow() {
    return Row(
      children: [
        Expanded(child: _numField(_ageCtrl, 'Age', 'yr')),
        const SizedBox(width: AppTheme.spaceSM),
        Expanded(child: _numField(_heightCtrl, 'Height', 'cm')),
        const SizedBox(width: AppTheme.spaceSM),
        Expanded(
          child: _numField(_weightCtrl, 'Weight', 'kg', decimal: true),
        ),
      ],
    );
  }

  Widget _buildActivityChips(ThemeData theme, HitPalette pal) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppTheme.spaceXS,
          runSpacing: AppTheme.spaceXS,
          children: [
            for (var i = 0; i < _activities.length; i++)
              HitChip(
                label: _activities[i].$1,
                selected: i == _activityIdx,
                onTap: () {
                  setState(() => _activityIdx = i);
                  _persistProfile();
                },
              ),
          ],
        ),
        const SizedBox(height: AppTheme.spaceSM),
        Text(
          '${_activities[_activityIdx].$1} — ${_activities[_activityIdx].$3} · ×${_activities[_activityIdx].$2}',
          style: theme.textTheme.bodySmall?.copyWith(color: pal.textMuted),
        ),
      ],
    );
  }

  Widget _buildGoalTiles(ThemeData theme, HitPalette pal) {
    final goals = _goalDefs(pal);
    return Row(
      children: [
        for (var i = 0; i < goals.length; i++) ...[
          if (i > 0) const SizedBox(width: AppTheme.spaceSM),
          Expanded(
            child: GlassCard(
              onTap: () {
                HitHaptics.selectionClick();
                setState(() => _goalIdx = i);
                _persistProfile();
              },
              color: i == _goalIdx ? pal.surfaceAlt : pal.surface,
              borderColor: i == _goalIdx
                  ? goals[i].color.withValues(alpha: 0.55)
                  : pal.hairline,
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceXS,
                vertical: 14,
              ),
              child: Column(
                children: [
                  Icon(goals[i].icon, size: 20, color: goals[i].color),
                  const SizedBox(height: 6),
                  Text(
                    goals[i].label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                      color: i == _goalIdx ? pal.text : pal.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    i == 0
                        ? '-18% kcal'
                        : i == 1
                            ? 'At TDEE'
                            : '+12% kcal',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: goals[i].color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildHintCard(ThemeData theme, HitPalette pal) {
    return GlassCard(
      color: pal.surfaceAlt,
      child: Row(
        children: [
          Icon(Icons.calculate_outlined, size: 20, color: pal.accentText),
          const SizedBox(width: AppTheme.spaceMD),
          Expanded(
            child: Text(
              'Enter your age, height and weight to compute calorie and macro targets locally.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: pal.textMuted,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTargetsCard(ThemeData theme, HitPalette pal, _DietPlan plan) {
    final body = _body!;
    final hM = body.height / 100;
    final lo = 18.5 * hM * hM;
    final hi = 24.9 * hM * hM;
    final delta = plan.kcal - plan.tdee;
    final deltaColor = delta < 0
        ? pal.mint
        : (delta > 0 ? pal.coral : pal.textMuted);

    return GlassCard(
      glow: true,
      color: pal.surfaceAlt,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.bottomLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _fmtInt.format(plan.kcal),
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.5,
                          color: pal.accentText,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          'kcal / day',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: pal.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppTheme.spaceSM),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: deltaColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  delta == 0
                      ? 'Maintenance'
                      : '${delta > 0 ? '+' : ''}$delta kcal',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: deltaColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceMD),
          IntrinsicHeight(
            child: Row(
              children: [
                _cell(theme, pal, _fmtInt.format(plan.bmr), 'BMR'),
                _vd(pal),
                _cell(theme, pal, _fmtInt.format(plan.tdee), 'TDEE'),
                _vd(pal),
                _cell(theme, pal, _fmtRate(plan.rate), 'KG/WK'),
                _vd(pal),
                _cell(theme, pal, plan.bmi.toStringAsFixed(1), 'BMI'),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.spaceSM),
          Text(
            'BMI ${plan.bmi.toStringAsFixed(1)} (${_bmiCategory(plan.bmi)}) · healthy range for ${body.height} cm is ${_trimKg(lo)}–${_trimKg(hi)} kg',
            style: theme.textTheme.bodySmall?.copyWith(color: pal.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildMacrosCard(ThemeData theme, HitPalette pal, _DietPlan plan) {
    final rows = [
      ('Protein', plan.protein, plan.protein * 4, _proteinColor),
      ('Carbs', plan.carbs, plan.carbs * 4, _carbColor),
      ('Fat', plan.fat, plan.fat * 9, _fatColor),
    ];

    return GlassCard(
      color: pal.surfaceAlt,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: AppTheme.spaceMD),
            Column(
              children: [
                Row(
                  children: [
                    Text(
                      rows[i].$1,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: rows[i].$4,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${rows[i].$2} g',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: pal.text,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${rows[i].$3} kcal · ${(rows[i].$3 / plan.kcal * 100).round()}%',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: pal.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                GradientBar(
                  progress: (rows[i].$3 / plan.kcal).clamp(0.0, 1.0),
                  height: 5,
                  colors: [rows[i].$4.withValues(alpha: 0.6), rows[i].$4],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMealCard(
    ThemeData theme,
    HitPalette pal,
    _DietPlan plan,
    int slotIdx,
  ) {
    final slot = _slots[slotIdx];
    final slotTarget = (plan.kcal * slot.share).round();
    final chosen = _mealChoice(slotIdx, slotTarget);
    final m = slot.options[chosen];

    return GlassCard(
      color: pal.surfaceAlt,
      padding: const EdgeInsets.all(AppTheme.spaceMD),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(slot.icon, size: 18, color: pal.accentText),
              const SizedBox(width: AppTheme.spaceSM),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${slot.label} · ~${_fmtInt.format(slotTarget)} kcal',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        letterSpacing: 1,
                        fontWeight: FontWeight.w700,
                        color: pal.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      m.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: pal.text,
                      ),
                    ),
                    Text(
                      'P ${m.p}g · C ${m.c}g · F ${m.f}g',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: pal.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${m.kcal} kcal',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: pal.accentText,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceSM),
          Wrap(
            spacing: AppTheme.spaceXS,
            runSpacing: AppTheme.spaceXS,
            children: [
              for (var oi = 0; oi < slot.options.length; oi++)
                HitChip(
                  label: slot.options[oi].short,
                  selected: oi == chosen,
                  onTap: () => setState(() => _mealPick[slotIdx] = oi),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTotalsCard(ThemeData theme, HitPalette pal, _DietPlan plan) {
    final t = _mealTotals(plan);
    final pct = (t.kcal / plan.kcal).clamp(0.0, 1.0);
    final diff = t.kcal - plan.kcal;
    final onTarget = diff.abs() / plan.kcal <= 0.08;

    return GlassCard(
      color: pal.surfaceAlt,
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _fmtInt.format(t.kcal),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: pal.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '/ ${_fmtInt.format(plan.kcal)} kcal',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: pal.textMuted,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color:
                      (onTarget ? pal.mint : pal.sun).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  onTarget
                      ? 'On target'
                      : '${diff > 0 ? '+' : ''}$diff kcal',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: onTarget ? pal.mint : pal.sun,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceMD),
          GradientBar(progress: pct, height: 6),
          const SizedBox(height: AppTheme.spaceMD),
          _macroRow(
            theme,
            pal,
            'Protein',
            t.p.toDouble(),
            plan.protein.toDouble(),
            _proteinColor,
          ),
          const SizedBox(height: 10),
          _macroRow(
            theme,
            pal,
            'Carbs',
            t.c.toDouble(),
            plan.carbs.toDouble(),
            _carbColor,
          ),
          const SizedBox(height: 10),
          _macroRow(
            theme,
            pal,
            'Fat',
            t.f.toDouble(),
            plan.fat.toDouble(),
            _fatColor,
          ),
        ],
      ),
    );
  }

  Widget _macroRow(
    ThemeData theme,
    HitPalette pal,
    String label,
    double value,
    double goal,
    Color color,
  ) {
    final progress = goal > 0 ? (value / goal).clamp(0.0, 1.0) : 0.0;
    return Column(
      children: [
        Row(
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: pal.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            Text(
              '${_trimKg(value)} / ${_trimKg(goal)} g',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: pal.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        GradientBar(
          progress: progress,
          height: 5,
          colors: [color.withValues(alpha: 0.6), color],
        ),
      ],
    );
  }

  Widget _buildApplyButton(_DietPlan plan) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: () => _applyGoals(plan),
        icon: const Icon(Icons.check_rounded, size: 19),
        label: const Text('Apply as daily goals'),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
        ),
      ),
    );
  }

  Widget _buildFootnote(ThemeData theme, HitPalette pal) {
    return Text(
      'Mifflin-St Jeor estimate · ~7,700 kcal per kg body weight.',
      textAlign: TextAlign.center,
      style: theme.textTheme.bodySmall?.copyWith(
        color: pal.textMuted,
        height: 1.4,
      ),
    );
  }

  Widget _cell(ThemeData theme, HitPalette pal, String value, String label) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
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
                letterSpacing: 1,
                color: pal.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _vd(HitPalette pal) => Container(
        width: 1,
        margin: const EdgeInsets.symmetric(vertical: 12),
        color: pal.hairline,
      );

  String _fmtRate(double r) =>
      r == 0 ? '0' : (r > 0 ? '+' : '') + r.toStringAsFixed(2);

  String _bmiCategory(double bmi) => bmi < 18.5
      ? 'underweight'
      : bmi < 25
          ? 'healthy'
          : bmi < 30
              ? 'overweight'
              : 'high';

  String _trimKg(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
}

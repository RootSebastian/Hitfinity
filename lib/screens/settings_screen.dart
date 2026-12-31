import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../services/auth_service.dart';
import '../services/hit_settings.dart';
import '../services/secure_launcher.dart';
import '../services/update_checker.dart';
import '../theme/app_theme.dart';
import '../theme/aurora_background.dart';
import '../theme/glass_card.dart';
import '../widgets/hit_widgets.dart';
import 'auth_screen.dart';
import 'backup_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  void initState() {
    super.initState();
    HitSettings.I.listenable.addListener(_refresh);
  }

  @override
  void dispose() {
    HitSettings.I.listenable.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _confirmDeleteData(BuildContext context) async {
    HitHaptics.selectionClick();
    final signedIn = AuthService.instance.isSignedIn;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(signedIn ? 'Delete cloud & Arena data?' : 'Reset Arena data?'),
        content: Text(
          signedIn
              ? 'This permanently removes your Supabase profile, friendships, duels, workout posts, and signs you out. Local SQLite workouts stay on your device.'
              : 'This resets your local Arena handle, friends, and duels back to defaults.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await AuthService.instance.deleteAccountAndData();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Arena & cloud data deleted.')),
      );
      Navigator.of(context).pop();
    }
  }

  int get _activeOption {
    final s = HitSettings.I;
    if (s.mode.value == ThemeMode.light) return 3;
    if (s.mode.value == ThemeMode.system) return 0;
    return s.amoled.value ? 2 : 1;
  }

  void _selectOption(int i) {
    HitHaptics.selectionClick();
    final s = HitSettings.I;
    if (i == 0) {
      s.setMode(ThemeMode.system);
      s.setAmoled(false);
    } else if (i == 1) {
      s.setMode(ThemeMode.dark);
      s.setAmoled(false);
    } else if (i == 2) {
      s.setMode(ThemeMode.dark);
      s.setAmoled(true);
    } else {
      s.setMode(ThemeMode.light);
      s.setAmoled(false);
    }
  }

  void _openAccentSheet() {
    HitHaptics.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AccentPickerSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _buildHeader(theme, pal),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    AppTheme.spaceLG,
                    AppTheme.spaceSM,
                    AppTheme.spaceLG,
                    48 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    const SectionHeader('APPEARANCE'),
                    _ThemeCard(
                      active: _activeOption,
                      onSelect: _selectOption,
                    ),
                    const SizedBox(height: AppTheme.spaceMD),
                    _AccentCard(onCustomize: _openAccentSheet),
                    const SizedBox(height: AppTheme.spaceMD),
                    GlassCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _ToggleRow(
                            icon: Icons.blur_on_rounded,
                            title: 'Ambient wash',
                            subtitle: 'Subtle tint along the top edge',
                            value: HitSettings.I.aurora.value,
                            onChanged: (v) {
                              HitHaptics.selectionClick();
                              HitSettings.I.setAurora(v);
                            },
                          ),
                          Divider(height: 1, color: pal.hairline, indent: 52),
                          _ToggleRow(
                            icon: Icons.vibration_rounded,
                            title: 'Haptics',
                            subtitle: 'Tactile feedback on actions',
                            value: HitSettings.I.haptics.value,
                            onChanged: (v) {
                              HitHaptics.selectionClick();
                              HitSettings.I.setHaptics(v);
                            },
                          ),
                        ],
                      ),
                    ),
                    const SectionHeader('DATA & UPDATES'),
                    GlassCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _ActionRow(
                            icon: Icons.backup_outlined,
                            title: 'Backup & restore',
                            subtitle: 'Export or restore local data',
                            onTap: () {
                              HitHaptics.selectionClick();
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const BackupScreen(),
                                ),
                              );
                            },
                          ),
                          Divider(height: 1, color: pal.hairline, indent: 52),
                          _ActionRow(
                            icon: Icons.system_update_alt_rounded,
                            title: 'Check for updates',
                            subtitle: 'Latest release on GitHub',
                            onTap: () {
                              HitHaptics.selectionClick();
                              UpdateChecker.maybeCheckAndPrompt(
                                context,
                                force: true,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SectionHeader('ACCOUNT'),
                    GlassCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _ActionRow(
                            icon: AuthService.instance.isSignedIn
                                ? Icons.logout_rounded
                                : Icons.login_rounded,
                            title: AuthService.instance.isSignedIn
                                ? 'Sign out'
                                : 'Sign in with Email or Google',
                            subtitle: AuthService.instance.isSignedIn
                                ? (AuthService.instance.currentUser?.email ??
                                    'Signed in')
                                : (AuthService.instance.isSupabaseReady
                                    ? 'Sync Arena stats & friends'
                                    : 'Local mode · tap to view sign-in'),
                            onTap: () async {
                              HitHaptics.selectionClick();
                              if (AuthService.instance.isSignedIn) {
                                await AuthService.instance.signOut();
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              } else if (AuthService.instance.isSupabaseReady) {
                                AuthService.instance.leaveGuestMode();
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              } else {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const AuthScreen(),
                                  ),
                                );
                              }
                            },
                          ),
                          Divider(height: 1, color: pal.hairline, indent: 52),
                          _ActionRow(
                            icon: Icons.delete_forever_outlined,
                            title: 'Delete cloud & Arena data',
                            subtitle: AuthService.instance.isSignedIn
                                ? 'Erase profile, duels, posts & sign out'
                                : 'Reset local Arena squad & duels',
                            onTap: () => _confirmDeleteData(context),
                          ),
                        ],
                      ),
                    ),
                    const SectionHeader('ABOUT'),
                    GlassCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          const _VersionRow(),
                          Divider(height: 1, color: pal.hairline, indent: 52),
                          _ActionRow(
                            icon: Icons.code_rounded,
                            title: 'View on GitHub',
                            subtitle: 'Source code & releases',
                            onTap: _openRepo,
                          ),
                          Divider(height: 1, color: pal.hairline, indent: 52),
                          _ActionRow(
                            icon: Icons.fitness_center_rounded,
                            title: 'Exercise data by RepDB',
                            subtitle: 'repdb.co · Illustrations & form cues',
                            onTap: () => SecureLauncher.open(
                              context,
                              'https://repdb.co',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTheme.space2XL),
                    Center(
                      child: Text(
                        'HITFINITY · OFFLINE-FIRST FITNESS',
                        style: TextStyle(
                          fontSize: 10,
                          letterSpacing: 1.6,
                          fontWeight: FontWeight.w700,
                          color: pal.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, HitPalette pal) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spaceLG,
        AppTheme.spaceMD,
        AppTheme.spaceLG,
        0,
      ),
      child: Row(
        children: [
          _BackBubble(
            onTap: () {
              HitHaptics.selectionClick();
              Navigator.of(context).maybePop();
            },
          ),
          const SizedBox(width: AppTheme.spaceSM),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Settings',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: pal.text,
                  ),
                ),
                Text(
                  'Appearance, data & preferences',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: pal.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openRepo() async {
    HitHaptics.selectionClick();
    await SecureLauncher.open(
      context,
      'https://github.com/${UpdateChecker.repoOwner}/${UpdateChecker.repoName}',
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.active, required this.onSelect});

  final int active;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    const labels = ['System', 'Dark', 'AMOLED', 'Light'];

    return GlassCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spaceMD,
        vertical: AppTheme.space2XS,
      ),
      child: Column(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            _ThemeOptionRow(
              label: labels[i],
              swatch: _ModePreview(mode: i),
              selected: active == i,
              onTap: () => onSelect(i),
            ),
            if (i < labels.length - 1)
              Divider(
                height: 1,
                color: pal.hairline,
                indent: 50,
              ),
          ],
        ],
      ),
    );
  }
}

class _ModePreview extends StatelessWidget {
  const _ModePreview({required this.mode});

  final int mode;
  static const double _size = 36;

  @override
  Widget build(BuildContext context) {
    final isLight = mode == 3;
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isLight ? AppTheme.hairlineLight : AppTheme.hairlineDark,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: mode == 0 ? _systemTile() : _appTile(),
      ),
    );
  }

  Widget _appTile() {
    final isLight = mode == 3;
    final bg = isLight
        ? AppTheme.lightPaper
        : (mode == 2 ? AppTheme.canvasDeep : AppTheme.canvas);
    final card = isLight
        ? AppTheme.lightPaperHi
        : (mode == 2
            ? Color.lerp(Colors.black, AppTheme.surface, 0.65)!
            : AppTheme.surface);
    final line = isLight ? AppTheme.lightInkMuted : AppTheme.textMuted;

    return Container(
      color: bg,
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: double.infinity,
            height: 13,
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            decoration: BoxDecoration(
              color: card,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color:
                    isLight ? AppTheme.hairlineLight : AppTheme.hairlineDark,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(height: 2, width: 13, color: line),
                Container(height: 2, width: 8, color: line),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Container(
            width: 19,
            height: 5,
            decoration: BoxDecoration(
              color: AppTheme.lime,
              borderRadius: BorderRadius.circular(2.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _systemTile() => SizedBox(
        width: _size,
        height: _size,
        child: Row(
          children: [
            Expanded(child: _systemHalf(dark: true)),
            Expanded(child: _systemHalf(dark: false)),
          ],
        ),
      );

  Widget _systemHalf({required bool dark}) {
    final bg = dark ? AppTheme.canvas : AppTheme.lightPaper;
    final card = dark ? AppTheme.surface : AppTheme.lightPaperHi;
    final line = dark ? AppTheme.textMuted : AppTheme.lightInkMuted;
    final border = dark ? AppTheme.hairlineDark : AppTheme.hairlineLight;

    return Container(
      color: bg,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 11,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: card,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: border),
            ),
            child: Container(width: 4, height: 2, color: line),
          ),
          const SizedBox(height: 2),
          Container(
            width: 9,
            height: 4,
            decoration: BoxDecoration(
              color: AppTheme.lime,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeOptionRow extends StatelessWidget {
  const _ThemeOptionRow({
    required this.label,
    required this.swatch,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final String label;
  final Widget swatch;
  final bool selected;
  final VoidCallback onTap;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusMD),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            swatch,
            const SizedBox(width: AppTheme.spaceMD),
            Expanded(
              child: subtitle == null
                  ? Text(
                      label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: pal.text,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: pal.text,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: pal.textMuted,
                          ),
                        ),
                      ],
                    ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: selected ? pal.accent : Colors.transparent,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? pal.accent : pal.hairline,
                ),
              ),
              child: selected
                  ? Icon(Icons.check_rounded, size: 14, color: pal.onAccent)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spaceMD,
        vertical: 10,
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: pal.accentText),
          const SizedBox(width: AppTheme.spaceMD),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: pal.text,
                  ),
                ),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: pal.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceMD,
          vertical: 14,
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: pal.accentText),
            const SizedBox(width: AppTheme.spaceMD),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: pal.text,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: pal.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 20, color: pal.textMuted),
          ],
        ),
      ),
    );
  }
}

class _VersionRow extends StatelessWidget {
  const _VersionRow();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spaceMD,
        vertical: 14,
      ),
      child: Row(
        children: [
          Icon(Icons.verified_outlined, size: 20, color: pal.accentText),
          const SizedBox(width: AppTheme.spaceMD),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Version',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: pal.text,
                  ),
                ),
                Text(
                  'Installed build',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: pal.textMuted,
                  ),
                ),
              ],
            ),
          ),
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snap) {
              final v = snap.data?.version;
              return Text(
                v == null ? '…' : 'v$v',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: pal.accentText,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _BackBubble extends StatelessWidget {
  const _BackBubble({required this.onTap});

  final VoidCallback onTap;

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
          width: 40,
          height: 40,
          child: Icon(
            Icons.arrow_back_rounded,
            size: 19,
            color: pal.text,
          ),
        ),
      ),
    );
  }
}

class _AccentCard extends StatelessWidget {
  const _AccentCard({required this.onCustomize});

  final VoidCallback onCustomize;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final custom = HitSettings.I.accentColor;

    return GlassCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spaceMD,
        vertical: AppTheme.space2XS,
      ),
      child: Column(
        children: [
          _ThemeOptionRow(
            label: 'Hitfinity lime',
            subtitle: 'Default accent palette',
            swatch: const _AccentSwatch(color: AppTheme.limeDefault),
            selected: custom == null,
            onTap: () {
              HitHaptics.selectionClick();
              HitSettings.I.clearAccent();
            },
          ),
          Divider(
            height: 1,
            color: pal.hairline,
            indent: 50,
          ),
          _ThemeOptionRow(
            label: 'Custom accent',
            subtitle: custom == null
                ? 'Pick any colour to tint the interface'
                : '#${_hex(custom)} · tap to change',
            swatch: _AccentSwatch(color: custom, rainbow: custom == null),
            selected: custom != null,
            onTap: onCustomize,
          ),
        ],
      ),
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({this.color, this.rainbow = false});

  final Color? color;
  final bool rainbow;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final c = color;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        gradient: rainbow
            ? const LinearGradient(
                colors: [
                  Color(0xFFA6F511),
                  Color(0xFF34E5B0),
                  Color(0xFF38BDF8),
                  Color(0xFFE14B2E),
                ],
              )
            : null,
        color: rainbow ? null : (c ?? AppTheme.limeDefault),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: pal.hairline),
      ),
      child: Center(
        child: Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: rainbow || c == null ? Colors.white : AppTheme.onColor(c),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

String _hex(Color c) =>
    c.toARGB32().toRadixString(16).toUpperCase().padLeft(8, '0').substring(2);

class _AccentPickerSheet extends StatefulWidget {
  const _AccentPickerSheet();

  @override
  State<_AccentPickerSheet> createState() => _AccentPickerSheetState();
}

class _AccentPickerSheetState extends State<_AccentPickerSheet> {
  static const List<Color> _presets = [
    Color(0xFFA6F511),
    Color(0xFF34E5B0),
    Color(0xFF14B8A6),
    Color(0xFF38BDF8),
    Color(0xFF3B82F6),
    Color(0xFF6366F1),
    Color(0xFFE14B2E),
    Color(0xFFF97316),
    Color(0xFFFBBF68),
    Color(0xFFD9F99D),
  ];

  static const List<Color> _spectrum = [
    Color(0xFFFF0000),
    Color(0xFFFFFF00),
    Color(0xFF00FF00),
    Color(0xFF00FFFF),
    Color(0xFF0000FF),
    Color(0xFFFF00FF),
    Color(0xFFFF0000),
  ];

  late double _hue;
  late double _sat;
  late double _val;

  @override
  void initState() {
    super.initState();
    final current = HitSettings.I.accentColor ?? AppTheme.limeDefault;
    final hsv = HSVColor.fromColor(current);
    _hue = hsv.hue;
    _sat = hsv.saturation;
    _val = hsv.value;
  }

  Color get _preview => HSVColor.fromAHSV(1, _hue, _sat, _val).toColor();

  void _apply() {
    HitHaptics.selectionClick();
    HitSettings.I.setAccent(_preview);
  }

  void _pickPreset(Color p) {
    setState(() {
      final hsv = HSVColor.fromColor(p);
      _hue = hsv.hue;
      _sat = hsv.saturation;
      _val = hsv.value;
    });
    if (p.toARGB32() == AppTheme.limeDefault.toARGB32()) {
      HitHaptics.selectionClick();
      HitSettings.I.clearAccent();
    } else {
      _apply();
    }
  }

  void _reset() {
    HitHaptics.selectionClick();
    HitSettings.I.clearAccent();
    setState(() {
      final hsv = HSVColor.fromColor(AppTheme.limeDefault);
      _hue = hsv.hue;
      _sat = hsv.saturation;
      _val = hsv.value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);
    final c = _preview;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.spaceLG,
          AppTheme.spaceSM,
          AppTheme.spaceLG,
          AppTheme.spaceLG,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppTheme.spaceMD),
                decoration: BoxDecoration(
                  color: pal.track,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Text(
              'Custom accent colour',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: pal.text,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Choose any hue to re-tint the entire interface',
              style: theme.textTheme.bodySmall?.copyWith(color: pal.textMuted),
            ),
            const SizedBox(height: AppTheme.spaceLG),
            Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c,
                    border: Border.all(color: pal.hairline),
                  ),
                ),
                const SizedBox(width: AppTheme.spaceMD),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '#${_hex(c)}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: pal.text,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        'Text contrast adjusts automatically',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: pal.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: c,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    'SAMPLE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: AppTheme.onColor(c),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.spaceLG),
            Text(
              'PRESETS',
              style: TextStyle(
                fontSize: 10,
                letterSpacing: 1.4,
                fontWeight: FontWeight.w700,
                color: pal.textMuted,
              ),
            ),
            const SizedBox(height: AppTheme.spaceSM),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final p in _presets)
                  _PresetDot(
                    color: p,
                    selected: _preview.toARGB32() == p.toARGB32(),
                    onTap: () => _pickPreset(p),
                  ),
              ],
            ),
            const SizedBox(height: AppTheme.spaceLG),
            _sliderLabel(pal, 'HUE'),
            _GradientSlider(
              value: _hue,
              max: 360,
              colors: _spectrum,
              onChanged: (v) => setState(() => _hue = v),
              onChangeEnd: (_) => _apply(),
            ),
            const SizedBox(height: AppTheme.spaceMD),
            _sliderLabel(pal, 'SATURATION'),
            _GradientSlider(
              value: _sat,
              max: 1,
              colors: [
                Colors.white,
                HSVColor.fromAHSV(1, _hue, 1, 1).toColor(),
              ],
              onChanged: (v) => setState(() => _sat = v),
              onChangeEnd: (_) => _apply(),
            ),
            const SizedBox(height: AppTheme.spaceMD),
            _sliderLabel(pal, 'BRIGHTNESS'),
            _GradientSlider(
              value: _val,
              max: 1,
              colors: [
                Colors.black,
                HSVColor.fromAHSV(1, _hue, _sat, 1).toColor(),
                Colors.white,
              ],
              onChanged: (v) => setState(() => _val = v),
              onChangeEnd: (_) => _apply(),
            ),
            const SizedBox(height: AppTheme.spaceXL),
            Row(
              children: [
                TextButton(
                  onPressed: _reset,
                  child: const Text('Reset to lime'),
                ),
                const SizedBox(width: AppTheme.spaceMD),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      _apply();
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Apply theme'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sliderLabel(HitPalette pal, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          letterSpacing: 1.4,
          fontWeight: FontWeight.w700,
          color: pal.textMuted,
        ),
      ),
    );
  }
}

class _PresetDot extends StatelessWidget {
  const _PresetDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? pal.text : pal.hairline,
            width: selected ? 2.5 : 1,
          ),
        ),
      ),
    );
  }
}

class _GradientSlider extends StatelessWidget {
  const _GradientSlider({
    required this.value,
    required this.max,
    required this.colors,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double value;
  final double max;
  final List<Color> colors;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  double _from(double dx, double w) => (dx / w * max).clamp(0.0, max);

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            final v = _from(d.localPosition.dx, w);
            onChanged(v);
            onChangeEnd(v);
          },
          onHorizontalDragUpdate: (d) =>
              onChanged(_from(d.localPosition.dx, w)),
          onHorizontalDragEnd: (_) => onChangeEnd(value),
          child: Container(
            height: 32,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: LinearGradient(colors: colors),
              border: Border.all(color: pal.hairline),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Positioned(
                  left: (w - 24) * (max == 0 ? 0 : (value / max).clamp(0.0, 1.0)),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      border: Border.all(
                        color: Colors.black.withValues(alpha: 0.3),
                        width: 2.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

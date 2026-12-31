import 'dart:async';

import 'package:flutter/material.dart';
import 'package:restart_app/restart_app.dart';

import '../services/backup_service.dart';
import '../services/hit_settings.dart';
import '../theme/app_theme.dart';
import '../theme/aurora_background.dart';
import '../theme/glass_card.dart';
import '../widgets/hit_widgets.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  DateTime? _lastBackup;
  bool _busyDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _loadLastBackup();
  }

  Future<void> _loadLastBackup() async {
    final at = await BackupService.lastBackupAt();
    if (mounted) setState(() => _lastBackup = at);
  }

  Future<void> _createBackup() async {
    HitHaptics.mediumImpact();
    late EnvelopeBackupResult result;
    final ok = await _runBusy('Packing your data…', () async {
      result = await BackupService.createDatabaseBackup();
    });
    if (!ok || !mounted) return;

    setState(() => _lastBackup = result.createdAt);
    await BackupService.shareBackup(result.file);
    if (!mounted) return;
    _toast(
      'Backup ready — ${result.fileName} (${_fmtBytes(result.sizeBytes)}).',
    );
  }

  Future<void> _restoreFlow() async {
    HitHaptics.selectionClick();
    final picked = await BackupService.pickBackupFile();
    if (picked == null || !mounted) return;

    late ValidatedBackup validated;
    final ok = await _runBusy('Checking backup…', () async {
      validated = await BackupService.inspect(picked);
    });
    if (!ok || !mounted) return;

    final confirmed = await _confirmRestore(validated.preview);
    if (confirmed != true || !mounted) return;

    final restored = await _runBusy('Restoring…', () async {
      await BackupService.restore(validated.payload);
    });
    if (!restored || !mounted) return;

    await _showRestoredDialog();
  }

  Future<bool> _runBusy(String label, Future<void> Function() action) async {
    _busyDialogOpen = true;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PopScope(
          canPop: false,
          child: _BusyDialog(label: label),
        ),
      ),
    );

    Object? error;
    try {
      await action();
    } catch (e) {
      error = e;
    }

    _closeBusyDialog();

    if (error != null) {
      debugPrint('[BackupScreen] action failed: $error');
      if (mounted) _toast(_friendly(error));
      return false;
    }
    return true;
  }

  void _closeBusyDialog() {
    if (_busyDialogOpen && mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }
    _busyDialogOpen = false;
  }

  Future<bool> _confirmRestore(BackupPreview p) async {
    final pal = AppTheme.paletteOf(context);
    final missing = p.missingTables;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore this backup?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'From ${_fmtDate(p.createdAt)}',
              style: TextStyle(fontWeight: FontWeight.w700, color: pal.text),
            ),
            const SizedBox(height: 4),
            Text(
              'Hitfinity v${p.appVersion} · ${p.tableCount} tables · '
              '${_fmtBytes(p.dbSizeBytes)}',
              style: TextStyle(fontSize: 12.5, color: pal.textMuted),
            ),
            if (missing.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Older backup — these tables will start empty: '
                '${missing.join(', ')}',
                style: TextStyle(fontSize: 12, color: pal.textMuted),
              ),
            ],
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: pal.coral.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: pal.coral,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Everything currently in the app will be replaced. '
                      'This cannot be undone.',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: pal.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.restore_rounded, size: 18),
            label: const Text('Restore'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _showRestoredDialog() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Backup restored'),
          content: const Text(
            'Your data is back on this device. Restart Hitfinity to load it.',
          ),
          actions: [
            FilledButton.icon(
              onPressed: _restart,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Restart now'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _restart() async {
    try {
      await Restart.restartApp();
    } catch (e) {
      debugPrint('[BackupScreen] restart failed: $e');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Almost done'),
          content: const Text(
            'Close Hitfinity from the recent-apps screen and reopen it '
            'to load your restored data.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _friendly(Object e) {
    final s = e.toString();
    return s
        .replaceFirst(RegExp(r'^FormatException:\s*'), '')
        .replaceFirst(RegExp(r'^Bad state:\s*'), '');
  }

  static String _fmtDate(DateTime t) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    String two(int n) => n.toString().padLeft(2, '0');
    final local = t.toLocal();
    return '${local.day} ${months[local.month - 1]} ${local.year}, '
        '${two(local.hour)}:${two(local.minute)}';
  }

  static String _fmtBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1048576) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / 1048576).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);
    final last = _lastBackup;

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
                    AppTheme.spaceMD,
                    AppTheme.spaceLG,
                    48 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    _IntroCard(),
                    const SizedBox(height: AppTheme.spaceMD),
                    _StatusTile(
                      lastBackup: last == null ? null : _fmtDate(last),
                    ),
                    const SectionHeader('ACTIONS'),
                    GlassCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _ActionRow(
                            icon: Icons.save_alt_rounded,
                            title: 'Export backup',
                            subtitle: 'Create a portable .hfbackup file',
                            onTap: _createBackup,
                          ),
                          Divider(height: 1, color: pal.hairline, indent: 52),
                          _ActionRow(
                            icon: Icons.restore_rounded,
                            title: 'Restore from backup',
                            subtitle: 'Load a saved .hfbackup file',
                            onTap: _restoreFlow,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTheme.spaceMD),
                    const _NoteCard(),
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
                  'Backup & restore',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: pal.text,
                  ),
                ),
                Text(
                  'Portable local archive',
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
}

class _IntroCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);
    return GlassCard(
      glow: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, size: 20, color: pal.accentText),
              const SizedBox(width: AppTheme.spaceSM),
              Expanded(
                child: Text(
                  'Offline & portable',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: pal.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spaceSM),
          Text(
            'Everything you log stays on this device. Export a single .hfbackup file to back up or move your history to another phone.',
            style: theme.textTheme.bodySmall?.copyWith(
              height: 1.45,
              color: pal.textMuted,
            ),
          ),
          const SizedBox(height: AppTheme.spaceMD),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: const [
              _Tag('Workouts'),
              _Tag('Walks'),
              _Tag('Steps'),
              _Tag('Weight'),
              _Tag('Nutrition'),
              _Tag('Settings'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: pal.surfaceAlt,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: pal.hairline),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: pal.textMuted,
        ),
      ),
    );
  }
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({required this.lastBackup});

  final String? lastBackup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);
    return GlassCard(
      child: Row(
        children: [
          Icon(Icons.history_rounded, size: 20, color: pal.accentText),
          const SizedBox(width: AppTheme.spaceMD),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Last backup',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: pal.text,
                  ),
                ),
                Text(
                  'Recorded after each export',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: pal.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Text(
            lastBackup ?? 'None yet',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: lastBackup == null ? pal.textMuted : pal.accentText,
            ),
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
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);
    return InkWell(
      onTap: () {
        HitHaptics.selectionClick();
        onTap();
      },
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

class _NoteCard extends StatelessWidget {
  const _NoteCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = AppTheme.paletteOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceXS),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 15, color: pal.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Restoring replaces all current app data. Export a fresh backup first if needed.',
              style: theme.textTheme.bodySmall?.copyWith(
                height: 1.45,
                color: pal.textMuted,
              ),
            ),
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
          child: Icon(Icons.arrow_back_rounded, size: 19, color: pal.text),
        ),
      ),
    );
  }
}

class _BusyDialog extends StatelessWidget {
  const _BusyDialog({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      content: Row(
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(width: AppTheme.spaceMD),
          Expanded(child: Text(label)),
        ],
      ),
    );
  }
}

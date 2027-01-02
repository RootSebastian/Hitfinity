import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/hit_settings.dart';
import '../theme/app_theme.dart';
import '../theme/aurora_background.dart';
import '../theme/glass_card.dart';

/// One-time Terms of Service & Privacy Policy consent screen shown to both
/// new users and currently logged-in users who have not accepted the current
/// policy version.
class TermsConsentScreen extends StatefulWidget {
  const TermsConsentScreen({super.key});

  @override
  State<TermsConsentScreen> createState() => _TermsConsentScreenState();
}

class _TermsConsentScreenState extends State<TermsConsentScreen> {
  bool _agreed = false;
  bool _saving = false;

  Future<void> _accept() async {
    if (!_agreed || _saving) return;
    setState(() => _saving = true);
    await HitSettings.I.acceptCurrentTerms();
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final theme = Theme.of(context);
    final isSignedIn = AuthService.instance.isSignedIn;

    return Scaffold(
      backgroundColor: pal.bg,
      body: AuroraBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppTheme.spaceLG),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: GlassCard(
                  accentBarColor: pal.accent,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'TERMS & PRIVACY',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                          color: pal.accentText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Before you continue',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: AppTheme.spaceSM),
                      Text(
                        'Please review and accept the Hitfinity Terms of Service and Privacy Policy.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: pal.textMuted,
                        ),
                      ),
                      const SizedBox(height: AppTheme.spaceMD),
                      Container(
                        padding: const EdgeInsets.all(AppTheme.spaceMD),
                        decoration: BoxDecoration(
                          color: pal.surface,
                          borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                          border: Border.all(color: pal.hairline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _bullet(
                              pal,
                              'Local-first workouts',
                              'Your workouts, sets, diet logs, and body metrics stay on your device in SQLite.',
                            ),
                            const SizedBox(height: AppTheme.spaceSM),
                            _bullet(
                              pal,
                              'Cloud Arena & privacy',
                              'When signed in, your display name, @handle, Arena stats, friendships, duels, and workout posts sync to Supabase. Your email is private and never shared with other users.',
                            ),
                            const SizedBox(height: AppTheme.spaceSM),
                            _bullet(
                              pal,
                              'Device permissions',
                              'Camera is used only to scan friend invite QR codes. Location and motion sensors are used only for GPS walks and step counting.',
                            ),
                            const SizedBox(height: AppTheme.spaceSM),
                            _bullet(
                              pal,
                              'Full data control',
                              'You can export local backups or permanently delete all cloud & Arena data anytime from Settings.',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppTheme.spaceMD),
                      CheckboxListTile(
                        value: _agreed,
                        onChanged: (v) => setState(() => _agreed = v ?? false),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          'I agree to the Hitfinity Terms of Service and Privacy Policy.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: pal.text,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppTheme.spaceMD),
                      FilledButton(
                        onPressed: (_agreed && !_saving) ? _accept : null,
                        child: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Accept & Continue'),
                      ),
                      if (isSignedIn) ...[
                        const SizedBox(height: AppTheme.spaceXS),
                        TextButton(
                          onPressed: _saving
                              ? null
                              : () => AuthService.instance.signOut(),
                          child: const Text('Sign out'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bullet(HitPalette pal, String title, String body) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: pal.text,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          body,
          style: TextStyle(
            fontSize: 11.5,
            height: 1.35,
            color: pal.textMuted,
          ),
        ),
      ],
    );
  }
}

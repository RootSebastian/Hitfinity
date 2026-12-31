import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_service.dart';
import '../services/hit_settings.dart';
import '../services/rate_limiter.dart';
import '../theme/app_theme.dart';
import '../theme/aurora_background.dart';
import '../theme/glass_card.dart';
import '../widgets/hit_widgets.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  int _mode = 0; // 0: Sign In, 1: Create Account
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  bool _loading = false;
  bool _obscure = true;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitEmail() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    if (!InputSanitizer.isValidEmail(email)) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    final passErr = InputSanitizer.validatePassword(
      pass,
      isSignUp: _mode == 1,
    );
    if (passErr != null) {
      setState(() => _error = passErr);
      return;
    }

    HitHaptics.selectionClick();
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    try {
      if (_mode == 0) {
        await AuthService.instance.signInWithEmail(
          email: email,
          password: pass,
        );
      } else {
        final needsConfirm = await AuthService.instance.signUpWithEmail(
          email: email,
          password: pass,
          name: _nameCtrl.text,
        );
        if (needsConfirm && mounted) {
          setState(() {
            _info = 'Check your email inbox to confirm your account, then sign in.';
            _mode = 0;
          });
        }
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signInGoogle() async {
    HitHaptics.selectionClick();
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      await AuthService.instance.signInWithGoogle();
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);

    return Scaffold(
      body: AuroraBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppTheme.spaceLG),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'HITFINITY ARENA',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.0,
                        color: pal.accentText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _mode == 0 ? 'Welcome back' : 'Create your athlete card',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                        color: pal.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Sync workouts, streaks, and 1v1 duels with your squad.',
                      style: TextStyle(fontSize: 13, color: pal.textMuted),
                    ),
                    const SizedBox(height: AppTheme.spaceLG),
                    SegmentSwitch(
                      options: const ['Sign In', 'Create Account'],
                      index: _mode,
                      onChanged: (i) => setState(() {
                        _mode = i;
                        _error = null;
                        _info = null;
                      }),
                    ),
                    const SizedBox(height: AppTheme.spaceMD),
                    GlassCard(
                      accentBarColor: pal.accent,
                      padding: const EdgeInsets.all(AppTheme.spaceLG),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_mode == 1) ...[
                            TextField(
                              controller: _nameCtrl,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Display name',
                                prefixIcon: Icon(Icons.person_outline_rounded),
                              ),
                            ),
                            const SizedBox(height: AppTheme.spaceMD),
                          ],
                          TextField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              prefixIcon: Icon(Icons.mail_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: AppTheme.spaceMD),
                          TextField(
                            controller: _passCtrl,
                            obscureText: _obscure,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _submitEmail(),
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: AppTheme.spaceMD),
                            Text(
                              _error!,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: pal.coral,
                              ),
                            ),
                          ],
                          if (_info != null) ...[
                            const SizedBox(height: AppTheme.spaceMD),
                            Text(
                              _info!,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: pal.mint,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppTheme.spaceLG),
                          FilledButton(
                            onPressed: _loading ? null : _submitEmail,
                            child: _loading
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: pal.onAccent,
                                    ),
                                  )
                                : Text(_mode == 0 ? 'Sign In' : 'Create Account'),
                          ),
                          const SizedBox(height: AppTheme.spaceMD),
                          Row(
                            children: [
                              Expanded(child: Divider(color: pal.hairline)),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                child: Text(
                                  'OR',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                    color: pal.textMuted,
                                  ),
                                ),
                              ),
                              Expanded(child: Divider(color: pal.hairline)),
                            ],
                          ),
                          const SizedBox(height: AppTheme.spaceMD),
                          OutlinedButton.icon(
                            onPressed: _loading ? null : _signInGoogle,
                            icon: const Icon(Icons.g_mobiledata_rounded, size: 24),
                            label: const Text('Continue with Google'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTheme.spaceMD),
                    TextButton(
                      onPressed: _loading
                          ? null
                          : () {
                              HitHaptics.selectionClick();
                              AuthService.instance.enterGuestMode();
                            },
                      child: Text(
                        'Continue offline without account',
                        style: TextStyle(color: pal.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

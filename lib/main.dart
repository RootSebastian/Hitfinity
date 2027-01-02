import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'database/database_provider.dart';
import 'screens/auth_screen.dart';
import 'screens/shell_screen.dart';
import 'screens/terms_screen.dart';
import 'services/auth_service.dart';
import 'services/deep_link_service.dart';
import 'services/hit_settings.dart';
import 'services/supabase_config.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = true;
  runApp(const FitnessApp());
}

class FitnessApp extends StatefulWidget {
  const FitnessApp({super.key});

  @override
  State<FitnessApp> createState() => _FitnessAppState();
}

class _FitnessAppState extends State<FitnessApp> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    await Future.wait([
      () async {
        await SupabaseConfig.init();
        AuthService.instance.init();
        DeepLinkService.instance.init();
        await HitSettings.I.load();
        await DatabaseProvider.instance.customSelect('SELECT 1').get();
      }(),
      Future<void>.delayed(const Duration(milliseconds: 650)),
    ]);
    if (mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        HitSettings.I.listenable,
        AuthService.instance,
      ]),
      builder: (context, _) {
        final s = HitSettings.I;
        final Widget screen;
        if (!_ready) {
          screen = const _StartupLoaderScreen(key: ValueKey('loader'));
        } else if (AuthService.instance.shouldShowAuthGate) {
          screen = const AuthScreen(key: ValueKey('auth'));
        } else if (!s.hasAcceptedCurrentTerms) {
          screen = const TermsConsentScreen(key: ValueKey('terms'));
        } else {
          screen = const ShellScreen(key: ValueKey('shell'));
        }

        return MaterialApp(
          title: 'Hitfinity',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(amoled: s.amoled.value),
          themeMode: _ready ? s.mode.value : ThemeMode.dark,
          home: screen,
        );
      },
    );
  }
}

class _StartupLoaderScreen extends StatelessWidget {
  const _StartupLoaderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return Scaffold(
      backgroundColor: pal.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: pal.accentText,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'HITFINITY',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 3.2,
                color: pal.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Loads `.env` and initializes Supabase when valid credentials are present.
///
/// If `.env` has empty/placeholder values, the app continues in local-only
/// mode without throwing so offline development and tests work out of the box.
class SupabaseConfig {
  const SupabaseConfig._();

  static bool _initialized = false;

  static bool get isInitialized => _initialized;

  static String get url {
    const defineUrl = String.fromEnvironment('SUPABASE_URL');
    if (defineUrl.isNotEmpty) return defineUrl;
    return dotenv.maybeGet('SUPABASE_URL')?.trim() ?? '';
  }

  static String get anonKey {
    const definePub = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    if (definePub.isNotEmpty) return definePub;
    const defineKey = String.fromEnvironment('SUPABASE_ANON_KEY');
    if (defineKey.isNotEmpty) return defineKey;
    return (dotenv.maybeGet('SUPABASE_PUBLISHABLE_KEY') ??
                dotenv.maybeGet('SUPABASE_ANON_KEY'))
            ?.trim() ??
        '';
  }

  static bool get isConfigured {
    final u = url;
    final k = anonKey;
    return u.isNotEmpty &&
        k.isNotEmpty &&
        !u.contains('your-project-ref') &&
        !k.contains('your-anon-public-key') &&
        u.startsWith('https://');
  }

  static Future<void> init() async {
    try {
      await dotenv.load(fileName: '.env');
    } catch (e) {
      debugPrint('SupabaseConfig: .env not loaded ($e)');
    }

    if (!isConfigured || _initialized) return;

    try {
      await Supabase.initialize(
        url: url,
        publishableKey: anonKey,
      );
      _initialized = true;
    } catch (e) {
      debugPrint('SupabaseConfig: init failed ($e)');
    }
  }

  static SupabaseClient? get client =>
      _initialized ? Supabase.instance.client : null;
}

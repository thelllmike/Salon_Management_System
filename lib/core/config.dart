/// App-wide settings.
///
/// Supabase keys: pass them when building, so no keys live in the source:
///   flutter run -d macos --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...
/// or put them in `app/supabase.json` and use `--dart-define-from-file=supabase.json`.
class AppConfig {
  AppConfig._();

  static const appName = 'Clever Project POS';
  static const appVersion = '1.0.0';
  static const poweredBy = 'Powered by Clever Project';
  static const website = 'cleverproject.lk';
  static const supportPhone = String.fromEnvironment('SUPPORT_PHONE', defaultValue: '');

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get isConfigured => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Bump this to wipe saved logins and preferences on every machine once,
  /// the next time the app starts ("clear storage first").
  static const storageVersion = 1;
}

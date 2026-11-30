import 'package:fluent_ui/fluent_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config.dart';
import 'core/offline/sync.dart';
import 'core/theme.dart';
import 'screens/gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await clearStorageOnce();
  await AppTheme.loadSaved();
  if (AppConfig.isConfigured) {
    final sync = Sync.instance;
    await sync.init(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey);
    await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseAnonKey, httpClient: sync.client);
    sync.tokenOf = () => Supabase.instance.client.auth.currentSession?.accessToken;
    sync.refreshToken = () async {
      try {
        await Supabase.instance.client.auth.refreshSession();
      } catch (_) {}
    };
  }
  runApp(const CleverPosApp());
}

/// First start of this version: wipe saved logins and settings from any
/// earlier install, so the app starts clean.
Future<void> clearStorageOnce() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getInt('cp_storage_version') != AppConfig.storageVersion) {
      await prefs.clear();
      await prefs.setInt('cp_storage_version', AppConfig.storageVersion);
    }
  } catch (_) {/* storage not available: nothing to clear */}
}

class CleverPosApp extends StatelessWidget {
  const CleverPosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppTheme.themeName,
      builder: (context, _, _) => FluentApp(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.data(),
        home: AppConfig.isConfigured ? const Gate() : const SetupMissing(),
      ),
    );
  }
}

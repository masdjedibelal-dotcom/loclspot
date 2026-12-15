import 'app/data/analytics.dart';
import 'app/data/jank_monitor.dart';
import 'app/data/cached_http.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app/locl_app.dart';
import 'design/locl_theme.dart';
import 'config/app_config.dart';
import 'services/supabase_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fehlerberichte und Nutzungsstatistik (PostHog EU), siehe lib/app/data/analytics.dart.
  await Analytics.init();
  // Ruckel-Messer: langsame Bilder je Seite, gesammelt an PostHog (Paket 1).
  JankMonitor.start();

  final supabaseUrl = AppConfig.supabaseUrl;
  final supabaseAnonKey = AppConfig.supabaseAnonKey;

  if (supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseAnonKey,
      // Kurz merken + doppelte Anfragen bündeln (lib/app/data/cached_http.dart).
      httpClient: CachedClient(),
    );
    SupabaseGate.enabled = true;
    // Nutzungsstatistik an das Konto hängen (nur Konto-ID, keine Werbe-ID).
    final auth = Supabase.instance.client.auth;
    Analytics.identify(auth.currentUser?.id);
    auth.onAuthStateChange.listen((s) => Analytics.identify(s.session?.user.id), onError: (_) {});
  } else {
    SupabaseGate.enabled = false;
    debugPrint('⚠️ Supabase nicht konfiguriert – läuft im Demo-Modus');
  }
  Analytics.capture('app_opened');

  try {
    final prefs = await SharedPreferences.getInstance();
    LoclTheme.dark.value = prefs.getBool(LoclTheme.prefKey) ?? false;
  } catch (_) {}

  runApp(const LoclApp());
}

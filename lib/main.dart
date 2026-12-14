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
  } else {
    SupabaseGate.enabled = false;
    debugPrint('⚠️ Supabase nicht konfiguriert – läuft im Demo-Modus');
  }

  try {
    final prefs = await SharedPreferences.getInstance();
    LoclTheme.dark.value = prefs.getBool(LoclTheme.prefKey) ?? false;
  } catch (_) {}

  runApp(const LoclApp());
}

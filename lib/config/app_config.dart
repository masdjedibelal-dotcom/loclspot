class AppConfig {
  AppConfig._();

  static const String _oauthRedirectScheme = 'com.masdjedi.loclspots';
  static const String _oauthRedirectHost = 'login-callback';
  static const String _defaultSupabaseUrl = 'https://gsdkquzddlpzxgwxigmf.supabase.co';
  static const String _defaultSupabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImdzZGtxdXpkZGxwenhnd3hpZ21mIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjgyNDUwMzUsImV4cCI6MjA4MzgyMTAzNX0.rlAoxRf-Zv-OINSjJOHhNsx2ndmhnMERldvTeMwAHJA';
  static const String _defaultGoogleWebClientId = '';
  static const String _defaultGoogleIosClientId = '';

  static String get supabaseUrl {
    const defined = String.fromEnvironment('SUPABASE_URL');
    if (defined.isNotEmpty) {
      return defined;
    }
    return _defaultSupabaseUrl;
  }

  static String get supabaseAnonKey {
    const defined = String.fromEnvironment('SUPABASE_ANON_KEY');
    if (defined.isNotEmpty) {
      return defined;
    }
    return _defaultSupabaseAnonKey;
  }

  static String get googleWebClientId {
    const defined = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
    if (defined.isNotEmpty) {
      return defined;
    }
    return _defaultGoogleWebClientId;
  }

  static String get googleIosClientId {
    const defined = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');
    if (defined.isNotEmpty) {
      return defined;
    }
    return _defaultGoogleIosClientId;
  }

  /// Google Maps / Places / Geocoding key.
  /// Kommt nur noch per `--dart-define=GOOGLE_MAPS_API_KEY=...`
  /// (oder `--dart-define-from-file=dart_defines.json`), nie aus dem Code.
  static String get googleMapsApiKey =>
      const String.fromEnvironment('GOOGLE_MAPS_API_KEY');

  static String get oauthRedirectUri =>
      '$_oauthRedirectScheme://$_oauthRedirectHost';

  static String get oauthRedirectHost => _oauthRedirectHost;
}


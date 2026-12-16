class AppConfig {
  AppConfig._();

  /// E-Mail-Code-Login braucht eigenen Mail-Versand (SMTP mit eigener Domain).
  /// Seit 15.12. läuft der über Resend (login@daleapp.de), darum an. Auch der
  /// Prüf-Zugang für die App-Store-Prüfung nutzt diesen Weg (Belal 16.12.).
  static const bool emailCodeLogin = bool.fromEnvironment('EMAIL_CODE_LOGIN', defaultValue: true);

  /// Website mit Datenschutz, Impressum, Nutzungsbedingungen und Community-Regeln.
  /// Eigene Domain daleapp.de (15.12., Netlify-Projekt dale-muenchen). CI setzt
  /// LEGAL_BASE_URL aus der Repo-Variable APP_LINK_DOMAIN, das hier ist der Standard.
  static const String legalBaseUrl = String.fromEnvironment('LEGAL_BASE_URL', defaultValue: 'https://daleapp.de');
  /// Eingehende Mails landen über Resend im Admin-Dashboard (Postfach).
  static const String supportEmail = String.fromEnvironment('SUPPORT_EMAIL', defaultValue: 'hallo@daleapp.de');

  static const String _oauthRedirectScheme = 'com.masdjedi.loclspots';
  static const String _oauthRedirectHost = 'login-callback';
  static const String _defaultSupabaseUrl = 'https://udawplxnzxhichyrjtii.supabase.co';
  static const String _defaultSupabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVkYXdwbHhuenhoaWNoeXJqdGlpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY5NzgyNDcsImV4cCI6MjExMjU1NDI0N30.1HLPtE_8c6SWqAKal_KZPCBZup3Ktr4DeE9PlziuFZY';
  static const String _defaultGoogleWebClientId = '603256969367-4nfkb8ccpgcfrdsdblrkgfi19h5evhdt.apps.googleusercontent.com';
  static const String _defaultGoogleIosClientId = '603256969367-3ma639i6dmb3ljhk2nlohr2p0q5hoo0v.apps.googleusercontent.com';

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


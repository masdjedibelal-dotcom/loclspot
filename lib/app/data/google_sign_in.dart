import 'dart:io' show Platform;
import 'package:google_sign_in/google_sign_in.dart';
import '../../config/app_config.dart';
import 'locl_store.dart';

/// Google-Login ist nur da, wenn die OAuth-Client-IDs gesetzt sind.
bool get googleSignInAvailable {
  if (AppConfig.googleWebClientId.isEmpty) return false;
  try {
    if (Platform.isIOS) return AppConfig.googleIosClientId.isNotEmpty;
    return Platform.isAndroid;
  } catch (_) {
    return false;
  }
}

bool _googleReady = false;

/// Native Anmeldung mit Google, danach Supabase-Sitzung per ID-Token.
/// Gibt false zurück, wenn abgebrochen wurde.
///
/// google_sign_in 7 (Google-SDK 9): Die alte Fassung brachte eine Bibliothek
/// mit, deren Einträge Apple beim Einreichen als "Ungültige Binärdatei"
/// ablehnte (Klasse ohne Namen in der fertigen App, 16.12.).
Future<bool> signInWithGoogle(LoclStore store) async {
  const scopes = ['email', 'profile'];
  final google = GoogleSignIn.instance;
  if (!_googleReady) {
    await google.initialize(
      serverClientId: AppConfig.googleWebClientId,
      clientId: Platform.isIOS ? AppConfig.googleIosClientId : null,
    );
    _googleReady = true;
  }
  final GoogleSignInAccount account;
  try {
    account = await google.authenticate(scopeHint: scopes);
  } on GoogleSignInException catch (e) {
    if (e.code == GoogleSignInExceptionCode.canceled) return false;
    rethrow;
  }
  final token = account.authentication.idToken;
  if (token == null) throw Exception('Kein Token von Google');
  // Supabase prüft das ID-Token gegen das Zugriffstoken, wenn Google eines
  // mitliefert; ohne Rückfrage holen, nur zur Not nachfragen.
  String? access;
  try {
    final client = account.authorizationClient;
    access = (await client.authorizationForScopes(scopes))?.accessToken ?? (await client.authorizeScopes(scopes)).accessToken;
  } catch (_) {}
  await store.api.signInWithGoogleIdToken(token, access, fullName: account.displayName);
  await store.signedInChanged();
  return true;
}

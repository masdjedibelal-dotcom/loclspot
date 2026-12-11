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

/// Native Anmeldung mit Google, danach Supabase-Sitzung per ID-Token.
/// Gibt false zurück, wenn abgebrochen wurde.
Future<bool> signInWithGoogle(LoclStore store) async {
  final google = GoogleSignIn(
    scopes: const ['email', 'profile'],
    serverClientId: AppConfig.googleWebClientId,
    clientId: Platform.isIOS ? AppConfig.googleIosClientId : null,
  );
  final account = await google.signIn();
  if (account == null) return false;
  final auth = await account.authentication;
  final token = auth.idToken;
  if (token == null) throw Exception('Kein Token von Google');
  await store.api.signInWithGoogleIdToken(token, auth.accessToken, fullName: account.displayName);
  await store.signedInChanged();
  return true;
}

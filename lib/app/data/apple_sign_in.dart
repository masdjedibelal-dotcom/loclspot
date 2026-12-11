import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'locl_store.dart';

/// Native Anmeldung mit Apple, danach Supabase-Sitzung per ID-Token.
Future<void> signInWithApple(LoclStore store) async {
  final rand = Random.secure();
  final rawNonce = base64Url.encode(List<int>.generate(32, (_) => rand.nextInt(256)));
  final hashed = sha256.convert(utf8.encode(rawNonce)).toString();
  final cred = await SignInWithApple.getAppleIDCredential(
    scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
    nonce: hashed,
  );
  final token = cred.identityToken;
  if (token == null) throw Exception('Kein Token von Apple');
  final name = [cred.givenName, cred.familyName].whereType<String>().join(' ');
  await store.api.signInWithAppleIdToken(token, rawNonce, fullName: name);
  await store.signedInChanged();
}

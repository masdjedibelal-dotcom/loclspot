import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/screens/home_screen.dart';
import 'package:mingalive/app/screens/list_screen.dart';
import 'package:mingalive/app/screens/login_screen.dart';

/// Lädt die echten App-Schriften, damit Layout-Tests realistische
/// Textbreiten messen (statt der Standard-Testschrift).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = File('assets/fonts/$f').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    }
    await loader.load();
  }
  await load('DaleIcons', ['DaleIcons.ttf']);
  await load('BricolageGrotesque', ['BricolageGrotesque-Bold.ttf', 'BricolageGrotesque-ExtraBold.ttf']);
  await load('PlusJakartaSans', [
    'PlusJakartaSans-Regular.ttf', 'PlusJakartaSans-SemiBold.ttf',
    'PlusJakartaSans-Bold.ttf', 'PlusJakartaSans-ExtraBold.ttf',
  ]);
  HomeScreen.askHere = false;
  HomeScreen.autoplay = false;
  LoginScreen.animate = false;
  ListScreen.animate = false;
  await testMain();
}

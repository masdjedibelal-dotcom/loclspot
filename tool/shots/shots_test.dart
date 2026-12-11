// Erzeugt Screenshots (nur lokal): flutter test tool/shots --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:mingalive/design/locl_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../test/fake_api.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('Home ${dark ? 'dunkel' : 'hell'}', (tester) async {
      SharedPreferences.setMockInitialValues({});
      LoclTheme.dark.value = dark;
      final store = LoclStore(api: FakeLoclApi(uid: 'me'), locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
      for (var i = 0; i < 12; i++) { await tester.pump(const Duration(milliseconds: 100)); }
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('home_${dark ? 'dark' : 'light'}.png'));
      LoclTheme.dark.value = false;
    });
  }
}

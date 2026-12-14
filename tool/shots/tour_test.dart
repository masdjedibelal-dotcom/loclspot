// Screenshots der Einführungs-Tour (nur lokal): flutter test tool/shots/tour_test.dart --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:mingalive/app/widgets/coach.dart';
import 'package:mingalive/design/locl_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../test/fake_api.dart';

void main() {
  for (final dark in [true, false]) {
    testWidgets('Tour ${dark ? 'dunkel' : 'hell'}', (tester) async {
      SharedPreferences.setMockInitialValues({});
      Tour.showInTests = true;
      LoclTheme.dark.value = dark;
      final store = LoclStore(api: FakeLoclApi(uid: 'me'), locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (find.text('Überspringen').evaluate().isNotEmpty) break;
      }
      await tester.pump(const Duration(seconds: 1));
      final name = dark ? 'dark' : 'light';
      for (var k = 0; k < 4; k++) {
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('tour_${name}_$k.png'));
        final btn = find.text(k == 3 ? "Los geht's" : 'Weiter');
        if (btn.evaluate().isEmpty) break;
        await tester.tap(btn);
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      LoclTheme.dark.value = false;
      Tour.showInTests = false;
    });
  }
}

// Story-Screenshots (nur lokal): flutter test tool/shots/story_shots_test.dart --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../test/fake_api.dart';

void main() {
  for (final (name, size) in [('gross', const Size(390, 844)), ('klein', const Size(375, 667))]) {
    testWidgets('Story $name', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = LoclStore(api: FakeLoclApi(), locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(LoclApp(store: store));
      Future<void> settle() async {
        for (var i = 0; i < 8; i++) { await tester.pump(const Duration(milliseconds: 100)); }
        await tester.runAsync(() async {
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await tester.pump();
      }
      await settle();
      for (var i = 0; i < 5; i++) {
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('story/${name}_$i.png'));
        if (i < 4) { await tester.tap(find.text('Tippen für weiter')); await settle(); }
      }
    });
  }
}

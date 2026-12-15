// Bilder von "Plan mir den Tag" (nur lokal): flutter test tool/shots/trip_test.dart --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/screens/trip_screen.dart';
import 'package:mingalive/app/widgets/common.dart';
import 'package:mingalive/design/locl_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../test/fake_api.dart';

void main() {
  testWidgets('Tag planen: Auswahl und Ergebnis', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final api = FakeLoclApi(uid: 'u1');
    for (var i = 4; i <= 20; i++) {
      api.spots.add(LoclSpot(id: 's$i', placeId: 'p$i', category: ['cafe', 'food', 'bar', 'culture'][i % 4], lat: 48.1340 + i / 1500, lng: 11.5700 + (i % 5) / 400));
      api.names['p$i'] = ['Café Lotti', 'Trattoria Gino', 'Bar Centrale', 'Lenbachhaus', 'Green Bowl'][i % 5];
    }
    final store = LoclStore(api: api, locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 15, 12));
    await store.load();
    await store.loadArea(5);
    tester.view.physicalSize = const Size(390, 1900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(StoreScope(store: store, child: MaterialApp(theme: LoclTheme.light(), home: const TripScreen())));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.bySemanticsLabel('Gut essen'));
    await tester.tap(find.bySemanticsLabel('Kaffee'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.bySemanticsLabel('Italienisch'));
    await tester.tap(find.bySemanticsLabel('Vegetarisch'));
    await tester.tap(find.bySemanticsLabel('Sushi'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.bySemanticsLabel('Sushi'));
    await tester.tap(find.bySemanticsLabel('Mit Kuchen'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('trip_auswahl.png'));
    await tester.tap(find.text('Tag planen').last);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    tester.view.physicalSize = const Size(390, 1100);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('trip_ergebnis.png'));
  });
}

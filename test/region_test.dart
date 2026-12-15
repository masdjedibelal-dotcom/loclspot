import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/data/regions.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_api.dart';

/// Zählt Abfragen, die bei Google landen können.
class _CountingApi extends FakeLoclApi {
  _CountingApi() : super(uid: 'u1');
  int nearby = 0;
  @override
  Future<List<LoclSpot>> spotsNearby(double lat, double lng, {int radius = 1500}) {
    nearby++;
    return super.spotsNearby(lat, lng, radius: radius);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'locl_intro_done_v2': true}));

  test('Gebiet: München drin, Freising-Rand drin, Augsburg und Hamburg draußen', () {
    expect(Regions.covers(48.1374, 11.5755), isTrue); // Marienplatz
    expect(Regions.covers(48.2490, 11.6510), isTrue); // Garching
    expect(Regions.covers(48.3705, 10.8978), isFalse); // Augsburg
    expect(Regions.covers(53.5511, 9.9937), isFalse); // Hamburg
    expect(Regions.nearestCity(53.56, 10.0), 'Hamburg');
    expect(Regions.nearestCity(40.7, -74.0), isNull);
  });

  test('Außerhalb: keine Abfragen, Vorschau zeigt München', () async {
    final api = _CountingApi();
    final store = LoclStore(api: api, locator: () async => (53.5511, 9.9937));
    await store.load();
    expect(store.outsideRegion, isTrue);
    expect(api.nearby, 0);
    expect(await store.spotsHere(), isEmpty);
    await store.exploreArea(53.55, 9.99);
    await store.loadBox(53.5, 9.9, 53.6, 10.1);
    expect(api.nearby, 0);

    await store.setPreview(true);
    expect(store.outsideRegion, isFalse);
    expect(store.inPreview, isTrue);
    expect((store.lat, store.lng), (Regions.munich.lat, Regions.munich.lng));
    expect(api.nearby, greaterThan(0));

    await store.setPreview(false);
    expect(store.outsideRegion, isTrue);
  });

  testWidgets('Außerhalb: Warteliste statt App, Eintrag und Vorschau', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _CountingApi();
    final store = LoclStore(api: api, locator: () async => (53.5511, 9.9937));
    await tester.pumpWidget(LoclApp(store: store));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('dale ist noch nicht bei dir.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(api.nearby, 0);
    // Stadt ist vorausgefüllt.
    expect(find.text('Hamburg'), findsOneWidget);
    await tester.tap(find.byType(Switch).first); // ohne Mitteilung (kein iOS im Test)
    await tester.pump();
    await tester.tap(find.text('Auf die Warteliste'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(api.waitlist, ['Hamburg']);
    expect(find.text('Du stehst auf der Liste.'), findsOneWidget);

    await tester.tap(find.text('München ansehen'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('Vorschau München'), findsOneWidget);
    expect(find.text('dale ist noch nicht bei dir.'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

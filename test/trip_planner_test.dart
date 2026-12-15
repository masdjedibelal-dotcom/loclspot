import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/data/trip_planner.dart';
import 'package:mingalive/app/widgets/trip_map.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_api.dart';

/// Tag planen (Belal 15.12.): weniger Wiederholungen, Tausch mit Wunsch,
/// Kartenausschnitt.
void main() {
  late FakeLoclApi api;
  late LoclStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    api = FakeLoclApi(uid: 'u1');
    for (var i = 4; i <= 30; i++) {
      api.spots.add(LoclSpot(id: 's$i', placeId: 'p$i', category: i.isEven ? 'cafe' : 'food', lat: 48.1370 + i / 4000, lng: 11.5750 + i / 4000));
      api.names['p$i'] = 'Ort Nummer $i';
    }
    store = LoclStore(api: api, locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
    await store.load();
    await store.cityTopRun;
    await store.loadArea(5);
    await store.ensureInfo(store.spotsWithin(99));
  });

  test('Tausch ohne Wunsch bringt einen anderen Ort, nie einen aus dem Plan', () async {
    expect(store.spotsWithin(2).length, greaterThan(10));
    final plan = await TripPlanner(store).plan('Kaffee und Essen');
    expect(plan.stops, isNotEmpty);
    final used = plan.stops.map((s) => s.spotId).toSet();
    for (var k = 0; k < 10; k++) {
      final r = await TripPlanner(store).swap(plan, 0);
      expect(r.stop, isNotNull);
      expect(used.contains(r.stop!.spotId), isFalse);
      expect(r.ai, isTrue);
    }
  });

  test('Tausch mit Wunsch fällt ohne KI auf einen lokalen Ort zurück und sagt das', () async {
    final plan = await TripPlanner(store).plan('Kaffee');
    final r = await TripPlanner(store).swap(plan, 0, wish: 'eher was Ruhiges');
    expect(r.stop, isNotNull);
    expect(r.ai, isFalse);
  });

  test('Neu planen zeigt nicht immer dieselben Orte', () async {
    final seen = <String>{};
    for (var k = 0; k < 6; k++) {
      final plan = await TripPlanner(store).plan('Kaffee und Essen');
      seen.addAll(plan.stops.map((s) => s.spotId!));
    }
    // Ein fester Regelplan hätte nur ~3 Orte; mit Merkliste und Zufall mehr.
    expect(seen.length, greaterThan(6));
  });

  testWidgets('Kartenausschnitt zeigt sich ohne Fehler', (tester) async {
    final spots = store.spotsWithin(2).take(3).toList();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: TripMapPreview(spots: spots))));
    await tester.pump();
    expect(find.text('Karte'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

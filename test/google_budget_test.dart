import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/data/models.dart';

import 'fake_api.dart';

/// Zählt, wie viele Orte bei "Google" (place-details) angefragt werden.
class _CountingApi extends FakeLoclApi {
  _CountingApi() : super(uid: 'u1');
  int asked = 0;

  @override
  Future<Map<String, PlaceInfo>> placeCards(List<String> placeIds) async {
    asked += placeIds.length;
    return {for (final p in placeIds) p: PlaceInfo(name: 'Ort $p', typeLabel: 'Café', shortAddress: 'München')};
  }
}

List<LoclSpot> _spots(int n, [int from = 0]) => [
      for (var i = from; i < from + n; i++) LoclSpot(id: 's$i', placeId: 'place_$i', category: 'cafe', lat: 48.1, lng: 11.5),
    ];

void main() {
  test('Google-Kosten: höchstens max Orte pro Aufruf, jeder Ort nur einmal', () async {
    final api = _CountingApi();
    final store = LoclStore(api: api);
    final spots = _spots(100);
    await store.ensureInfo(spots);
    expect(api.asked, 30);
    await store.ensureInfo(spots.take(30).toList());
    expect(api.asked, 30, reason: 'schon bekannte Orte nicht nochmal fragen');
  });

  test('Google-Kosten: Vorab-Ladungen haben ein Sitzungs-Kontingent, Sichtbares nicht', () async {
    final api = _CountingApi();
    final store = LoclStore(api: api);
    for (var i = 0; i < 20; i++) {
      await store.ensureInfo(_spots(20, i * 20), prefetch: true);
    }
    expect(api.asked, LoclStore.infoPrefetchBudget);
    // Was auf dem Schirm steht, lädt trotzdem.
    await store.ensureInfo(_spots(5, 1000));
    expect(api.asked, LoclStore.infoPrefetchBudget + 5);
  });
}

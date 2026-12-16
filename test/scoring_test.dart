import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/data/scoring.dart';

LoclSpot spot(String id, String type, {String? label, String area = 'Haidhausen'}) => LoclSpot(
      id: id,
      placeId: 'p_$id',
      category: categoryForType(type) ?? 'other',
      lat: 48.1,
      lng: 11.5,
      distanceKm: 0.8,
      info: PlaceInfo(name: 'Ort $id', type: type, typeLabel: label, shortAddress: 'Straße 1, $area', rating: 4.5, ratingCount: 800),
    );

Map<String, dynamic> profile({List<Map<String, dynamic>> spots = const [], List<String> want = const [], List<Map<String, dynamic>> events = const []}) => {
      'n': spots.length,
      'spots': spots,
      'want': want,
      'been': <String>[],
      'dismissed': <String>[],
      'events': events,
    };

void main() {
  test('Ohne Profil ist alles neutral', () {
    final t = Taste.fromJson(null);
    expect(t.isEmpty, isTrue);
    expect(t.fitSpot(spot('a', 'italian_restaurant')), 0);
    expect(t.reason(spot('a', 'italian_restaurant')), isNull);
  });

  test('Ausgeschaltet ist neutral, auch mit Interessen', () {
    final t = Taste.fromJson({'off': true}, interests: {'Kaffee'});
    expect(t.isEmpty, isTrue);
    expect(t.fitSpot(spot('c', 'cafe')), 0);
  });

  test('Wer oft italienisch isst, bekommt Italiener vor Asiaten', () {
    final t = Taste.fromJson(profile(spots: [
      for (var i = 0; i < 4; i++) {'id': 'x$i', 'c': 'food', 'k': 'italian_restaurant', 'l': 'Italienisches Restaurant', 'w': 3},
    ]));
    final ita = spot('i', 'restaurant', label: 'Restaurant · Pizzeria');
    final asia = spot('v', 'vietnamese_restaurant', label: 'Vietnamesisches Restaurant');
    expect(t.fitSpot(ita), greaterThan(t.fitSpot(asia)));
    expect(t.reason(ita), 'Weil du Italienisch magst');
    expect(t.fitSpot(ita), lessThanOrEqualTo(10));
  });

  test('Will ich hin zählt stark und steht als Grund', () {
    final t = Taste.fromJson(profile(want: ['w']));
    final w = spot('w', 'park');
    expect(t.fitSpot(w), greaterThanOrEqualTo(4));
    expect(t.reason(w), 'Will ich hin');
  });

  test('Nicht mein Ding: raus und kein Grund', () {
    final t = Taste.fromJson(profile(want: ['d']), dismissed: {'d'});
    expect(t.fitSpot(spot('d', 'bar')), 0);
    expect(t.reason(spot('d', 'bar')), isNull);
  });

  test('Gewählte Küche aus dem Onboarding', () {
    final t = Taste.fromJson({'n': 0, 'taste': {'cuisines': ['indisch']}});
    final s = spot('in', 'indian_restaurant', label: 'Indisches Restaurant');
    expect(t.fitSpot(s), greaterThan(2));
    expect(t.reason(s), 'Weil du indisches Essen magst');
  });

  test('Event-Art aus Zusagen und abgewählte Arten', () {
    final start = DateTime(2026, 12, 18, 20);
    final t = Taste.fromJson({
      ...profile(events: [
        {'t': 'Jazz im Keller', 'c': 'konzert', 'w': 3},
        {'t': 'Indie-Abend', 'c': 'konzert', 'w': 3},
      ]),
      'taste': {'hidden_event_kinds': ['weihnachten']},
    });
    final konzert = LoclEvent(id: 'k', spotId: 's', title: 'Live-Musik', start: start, category: 'konzert');
    final comedy = LoclEvent(id: 'c', spotId: 's', title: 'Stand-up', start: start, category: 'comedy');
    final xmas = LoclEvent(id: 'x', spotId: 's', title: 'Christkindlmarkt', start: start, category: 'markt');
    expect(t.fitEvent(konzert, null), greaterThan(t.fitEvent(comedy, null)));
    expect(t.hidesEvent(xmas), isTrue);
    expect(t.hidesEvent(konzert), isFalse);
  });

  test('Unterarten fassen Küchen zusammen', () {
    expect(tasteSub('restaurant', 'Bayerisches Restaurant'), 'bayerisch');
    expect(tasteSub('sushi_restaurant', 'Restaurant · Sushi'), 'asiatisch');
    expect(tasteSub('restaurant', 'Libanesisches Restaurant'), 'orientalisch');
    expect(tasteSub('beer_garden', 'Biergarten'), 'biergarten');
    expect(tasteSub('museum', 'Museum'), 'museum');
    expect(tasteSub('park', 'Park'), 'park');
    expect(tasteSub(null, null), isNull);
  });

  test('Vielfalt: höchstens 2 gleiche hintereinander', () {
    final l = diversify(['ita1', 'ita2', 'ita3', 'bar1', 'ita4'], (s) => s.substring(0, 3));
    expect(l, ['ita1', 'ita2', 'bar1', 'ita3', 'ita4']);
    expect(diversify(['a', 'a', 'a'], (s) => s), ['a', 'a', 'a']);
  });

  test('Ähnlichkeit zweier Profile', () {
    Taste of(String k, String l) => Taste.fromJson(profile(spots: [
          {'id': '1', 'c': 'food', 'k': k, 'l': l, 'w': 4},
        ]));
    final a = of('italian_restaurant', 'Italienisches Restaurant');
    final b = of('pizza_restaurant', 'Restaurant · Pizzeria');
    final c = of('museum', 'Museum');
    expect(a.similarity(b), closeTo(1, 0.001));
    expect(a.similarity(c), 0);
  });

  test('Gruppe passt über Interessen und Kategorien', () {
    final t = Taste.fromJson(profile(spots: [
      for (var i = 0; i < 3; i++) {'id': 'b$i', 'c': 'sport', 'k': 'climbing_gym', 'l': 'Kletterhalle', 'w': 3},
    ]), interests: {'Bouldern'});
    const boulder = LoclGroup(id: 'g1', name: 'Bouldern in München', ownerId: 'o');
    const wine = LoclGroup(id: 'g2', name: 'Weinabende', ownerId: 'o', about: 'Wein und Bar');
    expect(t.fitGroup(boulder), greaterThan(t.fitGroup(wine)));
  });
}

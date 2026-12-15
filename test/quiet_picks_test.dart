import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/data/quiet_picks.dart';

LoclSpot spot(String id, String type, {double rating = 4.6, int count = 2000, DateTime? closes, DateTime? opens, bool? openNow}) => LoclSpot(
      id: id,
      placeId: 'p_$id',
      category: categoryForType(type) ?? 'other',
      lat: 48.1,
      lng: 11.5,
      distanceKm: 0.8,
      info: PlaceInfo(
        name: 'Ort $id',
        type: type,
        rating: rating,
        ratingCount: count,
        closesAt: closes,
        opensAt: opens,
        openNow: openNow ?? (closes != null ? true : null),
        hoursKnown: closes != null || openNow != null,
        fetchedAt: DateTime(2026, 12, 14, 21, 50),
      ),
    );

LoclList list(String title) => LoclList(id: title, title: title, owner: const LoclPerson(id: 'd', name: 'dale', username: 'dale'), spotIds: const ['a', 'b', 'c']);

void main() {
  final tenPm = DateTime(2026, 12, 14, 22, 0); // Montag

  test('Um 22 Uhr kein Museum, aber Bars, die noch offen haben', () {
    final museum = spot('m', 'museum', closes: DateTime(2026, 12, 15, 18), opens: DateTime(2026, 12, 15, 10));
    final bar = spot('b', 'cocktail_bar', closes: DateTime(2026, 12, 15, 2));
    final wine = spot('w', 'wine_bar', closes: DateTime(2026, 12, 15, 0, 30));
    final soon = spot('s', 'bar', closes: DateTime(2026, 12, 14, 22, 40)); // unter 1 Std.
    final picks = quietTopSpots([museum, bar, wine, soon], tenPm);
    expect(picks.map((s) => s.id), containsAll(['b', 'w']));
    expect(picks.map((s) => s.id), isNot(contains('m')));
    expect(picks.map((s) => s.id), isNot(contains('s')));
  });

  test('Ohne Google-Zeiten gilt die Faustregel', () {
    final museum = spot('m', 'museum');
    final cafe = spot('c', 'cafe');
    expect(openFor(museum, tenPm), isFalse);
    expect(openFor(museum, DateTime(2026, 12, 14, 14)), isTrue);
    expect(openFor(cafe, DateTime(2026, 12, 14, 9)), isTrue);
    expect(openFor(cafe, DateTime(2026, 12, 14, 17, 30)), isFalse); // schließt in 30 Min.
  });

  test('Mix: aus jeder passenden Kategorie, die besten zuerst', () {
    final noon = DateTime(2026, 12, 14, 12);
    final late = DateTime(2026, 12, 15, 1);
    final spots = [
      spot('f1', 'italian_restaurant', closes: late),
      spot('f2', 'ramen_restaurant', closes: late),
      spot('f3', 'restaurant', closes: late),
      spot('c1', 'cafe', closes: DateTime(2026, 12, 14, 18)),
      spot('k1', 'art_gallery', closes: DateTime(2026, 12, 14, 18)),
      spot('o1', 'beer_garden', closes: DateTime(2026, 12, 14, 22)),
    ];
    final picks = quietTopSpots(spots, noon, max: 5).map((s) => s.id).toList();
    expect(picks.where((id) => id.startsWith('f')).length, lessThanOrEqualTo(2));
    expect(picks, containsAll(['c1', 'k1', 'o1']));
    expect(picks.first, startsWith('f')); // mittags Essen vorne
  });

  test('Geschlossen laut Google (nächste Öffnung vor der Schließung)', () {
    final s = spot('x', 'bar', opens: DateTime(2026, 12, 15, 17), closes: DateTime(2026, 12, 16, 1), openNow: false);
    expect(openMinutesLeft(s, tenPm), isNull);
  });

  test('Listen passen zur Uhrzeit, mindestens eine ist da', () {
    final all = [
      list('Brunch, für den sich Anstehen lohnt'),
      list('Weinbars zum Hängenbleiben'),
      list('Bars, über die München gerade redet'),
      list('Seen mit der S-Bahn'),
      list('Richtig guter Kaffee'),
      list('Winter in München'),
    ];
    final evening = quietLists(all, tenPm).map((l) => l.title).toList();
    expect(evening.length, inInclusiveRange(1, 3));
    expect(evening, isNot(contains('Brunch, für den sich Anstehen lohnt')));
    expect(evening, isNot(contains('Seen mit der S-Bahn')));
    expect(evening.any((t) => t.contains('Bar') || t.contains('Weinbar')), isTrue);
    final sundayMorning = quietLists(all, DateTime(2026, 12, 13, 10)).map((l) => l.title).toList();
    expect(sundayMorning.first, anyOf(contains('Brunch'), contains('Winter'), contains('Kaffee')));
    expect(quietLists([list('Seen mit der S-Bahn')], tenPm), hasLength(1));
  });

  test('Ideen: jede Art nur einmal, höchstens ein Event', () {
    final a = spot('a', 'cocktail_bar', closes: DateTime(2026, 12, 15, 2));
    final b = spot('b', 'bar', closes: DateTime(2026, 12, 15, 2));
    final c = spot('c', 'wine_bar', closes: DateTime(2026, 12, 15, 1));
    final ideas = activityIdeas([a, b, c], const []);
    expect(ideas.map((i) => i.title.split(' · ').first).toSet().length, ideas.length);
    expect(ideas.length, 2);
  });

  test('Regen: kein Biergarten/Park, Drinnen-Listen vorne', () {
    final noon = DateTime(2026, 7, 4, 13); // Samstag im Sommer
    final late = DateTime(2026, 7, 4, 23);
    final garden = spot('g', 'beer_garden', closes: late);
    final park = spot('p', 'park', closes: late);
    final museum = spot('m', 'museum', closes: DateTime(2026, 7, 4, 18));
    final rain = const Weather(temp: 14, rain: true);
    final sun = const Weather(temp: 26, sunny: true);
    expect(quietTopSpots([garden, museum], noon, weather: rain).map((s) => s.id), isNot(contains('g')));
    expect(quietTopSpots([garden, museum], noon, weather: sun).first.id, 'g');
    expect(park.needsLife, isTrue); // Parks nie als leerer Füller
    final lists = [list('Regentag ohne Langeweile'), list('Biergärten, die nicht jeder kennt'), list('Seen mit der S-Bahn')];
    expect(quietLists(lists, noon, weather: rain).first.title, 'Regentag ohne Langeweile');
    expect(quietLists(lists, noon, weather: rain).map((l) => l.title), isNot(contains('Seen mit der S-Bahn')));
    expect(quietLists(lists, noon, weather: sun).map((l) => l.title), isNot(contains('Regentag ohne Langeweile')));
  });

  test('Neue dale-Listen: Wetter und Tageszeit', () {
    final all = [
      list('Kaffee und Kuchen'),
      list('Frühstück vor der Arbeit'),
      list('Tapas & kleine Teller'),
      list('Döner & Essen auf die Hand'),
      list("Pho, Ramen & Co., wenn's kalt ist"),
      list('Kneipen, in denen man hängen bleibt'),
      list('Sonne tanken'),
      list('Bars, über die München gerade redet'),
    ];
    List<String> at(DateTime t, Weather? w) => quietLists(all, t, weather: w).map((l) => l.title).toList();
    const sunCold = Weather(temp: 2, sunny: true, cold: true);
    const greyCold = Weather(temp: 3, cold: true);
    // Dienstag 7:30: Frühstück vor der Arbeit
    expect(at(DateTime(2026, 12, 15, 7, 30), greyCold).first, 'Frühstück vor der Arbeit');
    // Samstag 7:30: nicht
    expect(at(DateTime(2026, 12, 19, 7, 30), greyCold), isNot(contains('Frühstück vor der Arbeit')));
    // Nachmittag grau: Kaffee und Kuchen vorne, keine Sonne
    final greyAfternoon = at(DateTime(2026, 12, 15, 15), greyCold);
    expect(greyAfternoon.first, 'Kaffee und Kuchen');
    expect(greyAfternoon, isNot(contains('Sonne tanken')));
    // Nachmittag Sonne (auch kalt): Sonne tanken dabei
    expect(at(DateTime(2026, 12, 15, 14), sunCold), contains('Sonne tanken'));
    // Spät nachts: Döner und Kneipen
    expect(at(DateTime(2026, 12, 16, 1), greyCold), containsAll(['Döner & Essen auf die Hand', 'Kneipen, in denen man hängen bleibt']));
    // Abends kalt: Tapas oder Pho dabei, kein Frühstück
    final ev = at(DateTime(2026, 12, 15, 19), greyCold);
    expect(ev.any((t) => t.startsWith('Tapas') || t.startsWith('Pho') || t.startsWith('Kneipen')), isTrue);
    expect(ev, isNot(contains('Frühstück vor der Arbeit')));
  });

  test('Belal 15.12.: nur gut bewertete Orte, keine Unterkünfte', () {
    final noon = DateTime(2026, 12, 14, 12);
    final late = DateTime(2026, 12, 15, 1);
    final good = spot('g', 'italian_restaurant', rating: 4.6, count: 900, closes: late);
    final few = spot('few', 'restaurant', rating: 4.8, count: 40, closes: late);
    final meh = spot('meh', 'restaurant', rating: 4.1, count: 3000, closes: late);
    final picks = quietTopSpots([good, few, meh], noon).map((s) => s.id);
    expect(picks, ['g']);
    expect(isGoodPlace(spot('x', 'cafe', rating: 4.3, count: 100)), isFalse); // Bayes unter 4,2
    expect(isGoodPlace(spot('y', 'cafe', rating: 4.5, count: 500)), isTrue);
    final shelter = LoclSpot(
        id: 's', placeId: 'p_s', category: 'other', lat: 48.1, lng: 11.5,
        info: const PlaceInfo(name: 'Haus', typeLabel: 'Unterkunftsheim für Männer', rating: 4.7, ratingCount: 200));
    expect(shelter.isJunk, isTrue);
    final hotelBar = LoclSpot(
        id: 'h', placeId: 'p_h', category: 'bar', lat: 48.1, lng: 11.5,
        info: const PlaceInfo(name: 'Bar im Hotel', typeLabel: 'Hotelbar', rating: 4.7, ratingCount: 200));
    expect(hotelBar.isJunk, isFalse);
  });

  test('Belal 15.12.: vormittags Top-Café vor Kneipe, Rang aus den Top Spots', () {
    final am = DateTime(2026, 12, 15, 11, 15);
    final pub = spot('pub', 'pub', closes: DateTime(2026, 12, 16, 1));
    final cafe1 = spot('c1', 'cafe', closes: DateTime(2026, 12, 15, 18));
    final cafe2 = spot('c2', 'cafe', closes: DateTime(2026, 12, 15, 18));
    final rank = {'c1': 12.0, 'c2': 11.0, 'pub': 12.0};
    final picks = quietTopSpots([pub, cafe1, cafe2], am, base: (s) => rank[s.id] ?? 0).map((s) => s.id).toList();
    expect(picks.first, 'c1');
    expect(picks.indexOf('pub'), greaterThan(picks.indexOf('c1')));
  });
}

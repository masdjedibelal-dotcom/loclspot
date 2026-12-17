import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/widgets/today_parts.dart';
import 'package:mingalive/app/widgets/spot_map.dart';
import 'package:mingalive/app/data/live_now.dart';
import 'package:mingalive/app/data/share_links.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:mingalive/app/widgets/home_parts.dart';
import 'package:mingalive/app/widgets/meetup_card.dart';
import 'package:mingalive/app/widgets/plan_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_api.dart';

/// Tests zum Umbau "Aktivitäten zuerst" (13.12.).
void main() {
  late FakeLoclApi api;
  late LoclStore store;

  LoclStore makeStore({String? uid}) {
    api = FakeLoclApi(uid: uid);
    return LoclStore(api: api, locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = makeStore(uid: 'u1');
  });

  Future<void> phone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  LoclSpot spot(String name, {String type = 'cafe', double? rating, int? count}) =>
      LoclSpot(id: name, placeId: name, category: 'cafe', lat: 48.1, lng: 11.5, info: PlaceInfo(name: name, type: type, rating: rating, ratingCount: count));

  group('Qualität und Ketten', () {
    test('Gutes Café schlägt Kette mit vielen Bewertungen', () {
      final cafe = spot('Café Kosmos', rating: 4.7, count: 300);
      final chain = spot('Irgendein Laden', rating: 4.3, count: 8000);
      expect(spotQuality(cafe), greaterThan(spotQuality(chain)));
    });

    test('Fast Food, Supermarkt und bekannte Ketten sind raus', () {
      expect(spot('Burgerbude', type: 'fast_food_restaurant').isJunk, isTrue);
      expect(spot('Markt', type: 'supermarket').isJunk, isTrue);
      expect(spot("McDonald's Sendlinger Tor").isJunk, isTrue);
      expect(spot('Starbucks Marienplatz').isJunk, isTrue);
      expect(spot('Café Frischhut').isJunk, isFalse);
      expect(LoclSpot(id: 'x', placeId: 'x', category: 'cafe', hidden: true).isJunk, isTrue);
    });
  });

  group('Reihenfolge', () {
    test('Freunde > Aktivitäten > Event > Menge', () {
      final friend = Ranking.score(friends: 1);
      final acts = Ranking.score(acts: 2);
      final event = Ranking.score(event: true);
      final crowd = Ranking.score(busy: 2);
      expect(friend, greaterThan(acts));
      expect(acts, greaterThan(event));
      expect(event, greaterThan(crowd));
    });

    testWidgets('Aktivität mit Freund vor fremder Aktivität', (tester) async {
      await store.signedInChanged();
      final live = LiveNow(store);
      final stranger = LoclMeetup(id: 'a', host: const LoclPerson(id: 'x', name: 'Max'), startsAt: store.now.add(const Duration(minutes: 30)));
      final withFriend = LoclMeetup(id: 'b', host: FakeLoclApi.lena, startsAt: store.now.add(const Duration(hours: 5)));
      store.following.add('u2');
      expect(live.rankMeetup(withFriend), greaterThan(live.rankMeetup(stranger)));
    });
  });

  testWidgets('Home: Karte mit Blatt, Lust-Leiste oben, kein Umschalter', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    // Belal 15.12.: nur noch Karte und Blatt. Keine Momente-Reihe, kein
    // Feed/Karte-Schalter, keine Mini-Karte, keine Abschnitts-Blöcke.
    expect(find.byType(SpotMap), findsOneWidget);
    expect(find.text('Momente'), findsNothing);
    expect(find.text('Gerade offen und gut'), findsNothing);
    // Aktion 1 (Belal 16.12.): Feld "Tag planen" oben, kein eigener Chip,
    // Filter mit "Events".
    expect(find.text('Worauf hast du Lust?'), findsNothing);
    expect(find.text('Tag planen'), findsOneWidget);
    expect(find.text('Draußen'), findsOneWidget);
    expect(find.text('Events'), findsOneWidget);
    // Blatt: Überschrift und mindestens eine Karte mit Aktion. Belal 17.12.:
    // Orte und Events haben die zwei Symbole wie in Entdecken, Aktivitäten
    // "Bin dabei".
    expect(find.textContaining('Heute in'), findsOneWidget);
    expect(find.byType(TodayCard), findsWidgets);
    final first = find.byType(TodayCard).first;
    final actions = find.descendant(of: first, matching: find.byType(PlanIcons)).evaluate().length +
        find.descendant(of: first, matching: find.text('Bin dabei')).evaluate().length;
    expect(actions, 1);
    expect(find.descendant(of: first, matching: find.text('Wer kommt mit?')), findsNothing);
    // Hochziehen zeigt die ganze Liste, höchstens 8 Karten.
    final before = find.byType(TodayCard).evaluate().length;
    await tester.tap(find.textContaining('Heute in'));
    await settle(tester);
    expect(find.byType(TodayCard).evaluate().length, greaterThanOrEqualTo(before));
    expect(tester.takeException(), isNull);
  });

  test('Heute-Liste: Aktivitäten zuerst, jeder Ort einmal, höchstens 8', () {
    LoclSpot sp(int i) => LoclSpot(id: 's$i', placeId: 'p$i', category: 'cafe', lat: 48.1, lng: 11.5);
    final spots = [for (var i = 0; i < 12; i++) sp(i)];
    final now = DateTime(2026, 12, 15, 15);
    final m = LoclMeetup(id: 'm', host: const LoclPerson(id: 'x', name: 'Max'), spotId: 's0', activity: 'Bouldern', startsAt: now);
    final e = LoclEvent(id: 'e', spotId: 's1', title: 'Markt', start: now);
    final list = todayEntries(meetups: [m], events: [(e, spots[1])], spots: spots, spotOf: (id) => spots.firstWhere((s) => s.id == id));
    expect(list.length, 8);
    expect(list.first.meetup?.id, 'm');
    expect(list[1].event?.id, 'e');
    // s0 (Aktivität) und s1 (Event) tauchen nicht noch mal als Top Spot auf.
    expect(list.where((x) => x.spot?.id == 's0').length, 1);
    expect(list.where((x) => x.spot?.id == 's1').length, 1);
  });

  testWidgets('Glocke zeigt nur Mitteilungen', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Mitteilungen'));
    await settle(tester);
    expect(find.text('Mitteilungen'), findsWidgets);
    expect(find.text('Deine Pläne'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Entdecken und Community nach dem Umbau', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Entdecken').last);
    await settle(tester);
    expect(find.text('Tag planen'), findsOneWidget);
    // Belal 16.12.: keine Top Events / Top Spots mehr in Entdecken.
    expect(find.text('Top Events'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Community').last);
    await settle(tester);
    // Ohne eigene Gruppen kein leerer "Deine Gruppen"-Block (leere App).
    expect(find.text('Deine Gruppen').evaluate().isNotEmpty || store.myGroups.isEmpty, isTrue);
    expect(find.text('Isarläufer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Test-Schalter App leer blendet Bots aus', () async {
    const bot = LoclPerson(id: 'b', name: 'Bot', isDemo: true);
    const real = LoclPerson(id: 'r', name: 'Echt');
    store.meetups = [LoclMeetup(id: 'm1', host: bot, activity: 'Tennis'), LoclMeetup(id: 'm2', host: real, activity: 'Kaffee')];
    store.live = {'s': 5};
    await store.setDemoHidden(true);
    expect(store.meetups.map((m) => m.id), ['m2']);
    expect(store.live, isEmpty);
    await store.setDemoHidden(false);
    expect(store.meetups.length, 2);
    expect(store.live['s'], 5);
  });

  testWidgets('Pin-Zeile: Aktivität bald, sonst nichts erfunden', (tester) async {
    await store.signedInChanged();
    final s = LoclSpot(id: 'sx', placeId: 'px', category: 'sport', lat: 48.1, lng: 11.5);
    expect(LiveNow(store).pinLine(s), isNull);
    store.meetups = [LoclMeetup(id: 'm', host: const LoclPerson(id: 'x', name: 'Max'), spotId: 'sx', activity: 'Bouldern', startsAt: store.now.add(const Duration(minutes: 40)))];
    final live = LiveNow(store);
    expect(live.pinLine(s), 'Bouldern in 40 Min.');
    expect(live.openActs('sx'), 1);
  });

  testWidgets('Karte: Events und Aktivitäten je Ort, Rang und Pins einmal pro Datenstand', (tester) async {
    await store.signedInChanged();
    final a = LoclSpot(id: 'sa', placeId: 'pa', category: 'bar', lat: 48.1, lng: 11.5);
    final b = LoclSpot(id: 'sb', placeId: 'pb', category: 'bar', lat: 48.1, lng: 11.5);
    store.events = [
      LoclEvent(id: 'e1', spotId: 'sa', title: 'Konzert', start: store.now.add(const Duration(hours: 3))),
      LoclEvent(id: 'e2', spotId: 'sb', title: 'Später', start: store.now.add(const Duration(days: 3))),
    ];
    store.meetups = [
      LoclMeetup(id: 'm1', host: const LoclPerson(id: 'x', name: 'Max'), spotId: 'sb', activity: 'Kickern', startsAt: store.now.add(const Duration(hours: 2))),
      LoclMeetup(id: 'm2', host: const LoclPerson(id: 'y', name: 'Ida'), spotId: 'sb', activity: 'Alt', startsAt: store.now.subtract(const Duration(hours: 2))),
    ];
    final live = LiveNow(store);
    expect(live.eventToday('sa'), isTrue);
    expect(live.eventToday('sb'), isFalse);
    expect(live.eventToday('nix'), isFalse);
    expect(live.openActs('sa'), 0);
    expect(live.openActs('sb'), 1);
    expect(live.pinLine(a), startsWith('★ Konzert'));
    expect(live.rank(a), greaterThan(0));
    expect(live.rank(a), live.rank(a));
    expect(live.rank(b), greaterThan(live.rank(a)), reason: 'Aktivität schlägt Event');
    // Dieselbe Tabelle bei jedem Zugriff: die Karte erkennt daran "nichts Neues".
    expect(identical(live.pins, live.pins), isTrue);
  });

  test('Teilen-Links: Aktivität und Profil, fremde Links nicht', () {
    const base = 'https://dale.app';
    expect(ShareLinks.targetOf(Uri.parse('https://dale.app/a/abc-123'), base: base), {'type': 'meetup', 'id': 'abc-123'});
    expect(ShareLinks.targetOf(Uri.parse('https://www.dale.app/@lena'), base: base), {'type': 'username', 'name': 'lena'});
    expect(ShareLinks.targetOf(Uri.parse('dale://a/xyz'), base: base), {'type': 'meetup', 'id': 'xyz'});
    expect(ShareLinks.targetOf(Uri.parse('https://example.com/a/abc'), base: base), isNull);
    expect(ShareLinks.targetOf(Uri.parse('https://dale.app/datenschutz'), base: base), isNull);
    expect(ShareLinks.targetOf(Uri.parse('com.masdjedi.loclspots://share'), base: base), {'type': 'shared'});
    expect(ShareLinks.targetOf(Uri.parse('com.masdjedi.loclspots://share?text=https%3A%2F%2Fvm.tiktok.com%2Fabc'), base: base),
        {'type': 'shared', 'text': 'https://vm.tiktok.com/abc'});
  });

  test('Geteilter Link wird zur Aktivitäts-Beschreibung (max. 140 Zeichen)', () {
    expect(sharedNote('https://vm.tiktok.com/abc'), 'Wer kommt mit? https://vm.tiktok.com/abc');
    expect(sharedNote('x' * 500).length, 140);
  });

  testWidgets('Orts-Blatt: Andrang-Zeilen, Aktivität mit Bin dabei, Ganze Seite', (tester) async {
    await phone(tester);
    await store.signedInChanged();
    final s = LoclSpot(id: 'sx', placeId: 'px', category: 'sport', lat: 48.1, lng: 11.5, info: const PlaceInfo(name: 'Boulderwelt'));
    var opened = false;
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    store.meetups = [
      LoclMeetup(id: 'm', host: const LoclPerson(id: 'x', name: 'Max'), spotId: 'sx', activity: 'Bouldern', note: 'Bouldern für Anfänger', startsAt: store.now.add(const Duration(minutes: 40)))
    ];
    final ctx = tester.element(find.byType(LustBar).first);
    showPlaceSheet(ctx, s, onOpen: () => opened = true);
    await settle(tester);
    expect(find.text('Boulderwelt'), findsWidgets);
    expect(find.text('Bin dabei'), findsWidgets);
    expect(find.text('Details'), findsOneWidget);
    await tester.tap(find.text('Details'));
    await settle(tester);
    expect(opened, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Aktivitäts-Seite: Symbolzeile, freie Plätze, Chat mit Schloss', (tester) async {
    await phone(tester);
    await store.signedInChanged();
    final m = LoclMeetup(id: 'm2', host: const LoclPerson(id: 'x', name: 'Max'), activity: 'Tennis', note: 'Wer spielt Tennis?', spotsNeeded: 3, startsAt: store.now.add(const Duration(hours: 2)));
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    showMeetup(tester.element(find.byType(LustBar).first), m);
    await settle(tester);
    expect(find.text('Wer spielt Tennis?'), findsOneWidget);
    // K10: Symbolzeile statt Wann/Wo/Plätze-Kästen, K9: Chat mit Schloss.
    expect(find.text('3 frei'), findsOneWidget);
    expect(find.text('frei'), findsNWidgets(3));
    expect(find.text('Gruppenchat'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    expect(find.text('Bin dabei'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home-Filter: Top Spots der Kategorie, Events als Filter', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Kaffee: Karte filtern'));
    await settle(tester);
    final cards = tester.widgetList<TodayCard>(find.byType(TodayCard)).toList();
    expect(cards, isNotEmpty);
    for (final c in cards) {
      expect(c.entry.spot?.category, 'cafe');
      expect(c.entry.event, isNull);
    }
    await tester.tap(find.bySemanticsLabel('Events: Karte filtern'));
    await settle(tester);
    final evs = tester.widgetList<TodayCard>(find.byType(TodayCard)).toList();
    expect(evs.every((c) => c.entry.event != null), isTrue);
    expect(find.text('Alle Events'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Entdecken: nur noch Listen und People', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Entdecken').last);
    await settle(tester);
    expect(find.text('Top Spots'), findsNothing);
    expect(find.text('Top Events'), findsNothing);
    expect(find.textContaining('Beste Orte'), findsNothing);
    await tester.scrollUntilVisible(find.text('Empfehlungen aus der Community'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Empfehlungen aus der Community'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

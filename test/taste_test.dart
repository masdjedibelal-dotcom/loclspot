import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/screens/onboarding_spots.dart';
import 'package:mingalive/app/widgets/common.dart';
import 'package:mingalive/design/locl_theme.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/data/taste.dart';
import 'package:mingalive/app/widgets/event_kinds.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_api.dart';

LoclSpot spot(String id, String name, String? kind, {String cat = 'outdoor', String? label}) =>
    LoclSpot.fromJson({'id': id, 'name': name, 'kind': kind, 'kind_label': label, 'category': cat, 'lat': 48.1, 'lng': 11.5});

void main() {
  test('Lieblingsspots: feine Abschnitte statt grober Kategorien', () {
    expect(tasteSectionOf(spot('1', 'Feringasee', null)), 'seen');
    expect(tasteSectionOf(spot('2', 'Flaucher', 'park')), 'seen');
    expect(tasteSectionOf(spot('3', 'Westpark', 'park')), 'parks');
    expect(tasteSectionOf(spot('4', 'Gasthof Feringasee', 'restaurant', cat: 'food', label: 'Restaurant')), isNull);
    expect(tasteSectionOf(spot('5', 'Alte Pinakothek', 'art_gallery', cat: 'culture')), 'museen');
    expect(tasteSectionOf(spot('6', 'Hampel Fine Art Auctions', 'art_gallery', cat: 'culture')), isNull);
    expect(tasteSectionOf(spot('7', 'Augustiner Stammhaus', 'restaurant', cat: 'food', label: 'Bayerisches Restaurant')), 'kueche:bayerisch');
    expect(tasteSectionOf(spot('8', 'Forza Napoli', 'pizza_restaurant', cat: 'food')), 'kueche:italienisch');
    expect(tasteSectionOf(spot('9', 'Marienplatz', 'tourist_attraction', cat: 'culture')), isNull);
    expect(tasteSectionOf(spot('9', 'Marienplatz', 'tourist_attraction', cat: 'culture'), curatedSight: true), 'sehens');
    expect(tasteInterestsOf('seen'), contains('Baden & Sauna'));
    expect(tasteInterestsOf('kueche:asiatisch'), {'Essen gehen'});
  });

  test('Abgewählte Event-Arten verschwinden aus store.events', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LoclStore(api: FakeLoclApi(uid: 'u1'), locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
    store.eventKindOf = (e) => EventKind.of(e).id;
    store.events = [
      LoclEvent(id: 'a', spotId: 's', title: 'Christkindlmarkt am Marienplatz', start: DateTime(2026, 12, 10, 16)),
      LoclEvent(id: 'b', spotId: 's', title: 'Jazzkonzert', start: DateTime(2026, 12, 10, 20)),
    ];
    expect(store.events.length, 2);
    await store.setEventKindHidden('weihnachten', true);
    expect(store.events.map((e) => e.id), ['b']);
    await store.setEventKindHidden('weihnachten', false);
    expect(store.events.length, 2);
  });

  testWidgets('Onboarding: Abschnitte, Küche zuerst, Will ich hin, Event-Arten', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = FakeLoclApi(uid: 'u1');
    api.tastePool = [
      spot('m1', 'Alte Pinakothek', 'art_gallery', cat: 'culture'),
      spot('l1', 'Feringasee', null),
      spot('f1', 'Forza Napoli', 'pizza_restaurant', cat: 'food'),
    ];
    final store = LoclStore(api: api, locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
    await tester.pumpWidget(MaterialApp(theme: LoclTheme.light(), home: StoreScope(store: store, child: FavSpotsScreen(onDone: () {}))));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Museen & Galerien'), findsOneWidget);
    expect(find.text('Seen & Isar'), findsOneWidget);
    expect(find.text('Forza Napoli'), findsNothing);
    await tester.tap(find.text('Italienisch & Pizza'));
    await tester.pump();
    expect(find.text('Forza Napoli'), findsOneWidget);
    await tester.tap(find.text('Feringasee'));
    await tester.pump();
    await tester.tap(find.text('Feringasee'));
    await tester.pump();
    expect(api.favs['l1'], 'want');
    expect(find.text('★ Will ich hin'), findsWidgets);
    await tester.tap(find.text('Weihnachtsmarkt'));
    await tester.pump();
    expect(store.hiddenEventKinds, contains('weihnachten'));
    expect(store.tasteInterests, containsAll(['Baden & Sauna', 'Essen gehen']));
  });
}

import 'package:mingalive/design/locl_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/widgets/today_parts.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:mingalive/app/screens/person_screen.dart';
import 'package:mingalive/app/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dark_check.dart';
import 'fake_api.dart';

void main() {
  late FakeLoclApi api;
  late LoclStore store;

  LoclStore makeStore({String? uid}) {
    api = FakeLoclApi(uid: uid);
    return LoclStore(api: api, locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = makeStore();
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

  testWidgets('Einstieg: Login → Interessen → Start → Home', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store));
    await settle(tester);
    // Belal 17.12.: beim ersten Start zuerst die App-Story, dann der Login.
    expect(find.text('Sieh, was um dich los ist.'), findsOneWidget);
    for (final t in ['Mach bei Aktivitäten mit.', 'Triff Leute, die zu dir passen.', 'Finde deine Leute und Orte.']) {
      await tester.tap(find.text('Tippen für weiter'));
      await settle(tester);
      expect(find.text(t), findsOneWidget);
    }
    await tester.tap(find.text('Tippen für weiter'));
    await settle(tester);
    // Ohne Konto: nur Login, kein Umschauen als Gast.
    expect(find.bySemanticsLabel('Online finden. Offline erleben.'), findsOneWidget);
    expect(find.text('Erst mal umschauen'), findsNothing);

    // Angemeldet: weiter zu den Interessen.
    store = makeStore(uid: 'u1');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(LoclApp(store: store));
    await settle(tester);
    expect(find.text('Worauf hast du Lust?'), findsOneWidget);
    await tester.tap(find.text('Laufen'));
    await tester.pump();
    expect(find.text('Weiter · 4 gewählt'), findsOneWidget);

    await tester.tap(find.text('Weiter · 4 gewählt'));
    await settle(tester);
    // K17: keine Erlaubnis-Seite, gleich etwas zum Mitmachen.
    expect(find.text('Standort'), findsNothing);
    expect(find.text('Mach gleich mit'), findsOneWidget);
    await tester.tap(find.text('Los geht\'s'));
    await settle(tester);
    // K18: keine Tour; der Hinweis am Plus kommt erst auf der Aktivitäten-Seite.
    expect(find.text('Überspringen'), findsNothing);
    expect(find.text('Hier startest du was.'), findsNothing);
    expect(find.text('Café Frischhut'), findsWidgets);
    expect(store.interests.contains('Laufen'), isTrue);
  });

  testWidgets('Dunkelmodus und große Schrift: alle Tabs ohne Überlauf', (tester) async {
    await phone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    LoclTheme.dark.value = true;
    addTearDown(() => LoclTheme.dark.value = false);
    await tester.pumpWidget(LoclApp(store: makeStore(uid: 'u1'), skipIntro: true));
    await settle(tester);
    expect(tester.takeException(), isNull, reason: 'Start');
    expect(await _whiteSurfaces(tester), isEmpty, reason: 'Weiße Flächen im Dunkelmodus (Start)');
    for (final tab in ['Picks', 'Community', 'Profil', 'Home']) {
      await tester.tap(find.bySemanticsLabel(tab).last);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: tab);
      expect(await _whiteSurfaces(tester), isEmpty, reason: 'Weiße Flächen im Dunkelmodus ($tab)');
    }
  });

  testWidgets('Dunkelmodus: Home mit hochgezogenem Blatt ohne helle Fläche', (tester) async {
    await phone(tester);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    LoclTheme.dark.value = true;
    addTearDown(() => LoclTheme.dark.value = false);
    final s = makeStore(uid: 'u1');
    // Mehrere Orte, damit das Blatt eine Liste zeigt.
    for (var i = 4; i <= 10; i++) {
      api.spots.add(LoclSpot(id: 's$i', placeId: 'p$i', category: 'cafe', lat: 48.1370 + i / 2000, lng: 11.5750 + i / 2000));
      api.names['p$i'] = 'Café Nummer $i';
    }
    await tester.pumpWidget(LoclApp(store: s, skipIntro: true));
    await settle(tester);
    // Blatt hochziehen: die ganze Liste ist zu sehen.
    await tester.tap(find.textContaining('Heute in'));
    await settle(tester);
    expect(find.byType(TodayCard), findsWidgets);
    expect(await _whiteSurfaces(tester), isEmpty);
  });

  testWidgets('Alle Tabs öffnen ohne Layout-Fehler', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    for (final tab in ['Picks', 'Community', 'Profil', 'Home']) {
      await tester.tap(find.bySemanticsLabel(tab).last);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: tab);
    }
  });

  testWidgets('Moment steht als Foto auf der Karte im Blatt und öffnet sich', (tester) async {
    store = makeStore(uid: 'u1');
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    // Keine eigene Momente-Reihe mehr.
    expect(find.text('Dein Moment'), findsNothing);
    await tester.tap(find.textContaining('Heute in'));
    await settle(tester);
    // Das Foto mit dem Schild "Moment" öffnet den Moment.
    // Zugeklappt liegt die Karte im Karussell, die nächste lugt am Rand
    // hervor; die Liste darunter zeigt sie ein zweites Mal (dort antippen).
    expect(find.text('Moment'), findsWidgets);
    await tester.tap(find.text('Moment').last);
    await settle(tester);
    expect(find.text('Sonne!'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Kamera-Knopf öffnet die Kamera mit Foto und Video', (tester) async {
    store = makeStore(uid: 'u1');
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Kamera').last);
    await settle(tester);
    expect(find.bySemanticsLabel('Foto machen'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Video').last);
    await settle(tester);
    expect(find.bySemanticsLabel('Video aufnehmen'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Angemeldet: Event zusagen und Gruppe beitreten', (tester) async {
    store = makeStore(uid: 'u1');
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);

    // Belal 16.12.: Events stehen im Home unter dem Filter "Events".
    await tester.tap(find.bySemanticsLabel('Events: Karte filtern'));
    await settle(tester);
    expect(find.text('Alle Events'), findsWidgets);
    await tester.ensureVisible(find.text('Feierabend-Drinks').first);
    await settle(tester);
    await tester.tap(find.text('Feierabend-Drinks').first);
    await settle(tester);
    await tester.tap(find.text('Bin dabei').last);
    await settle(tester);
    expect(api.going.contains('e1'), isTrue);
    expect(find.text('Dabei ✓'), findsWidgets);
    await tester.tap(find.bySemanticsLabel('Zurück').last);
    await settle(tester);

    await tester.tap(find.bySemanticsLabel('Community').last);
    await settle(tester);
    // Community zeigt nur noch Gruppen, kein Umschalter mehr.
    expect(find.text('Aktivitäten'), findsNothing);
    // Belal 17.12.: Beitreten ist jetzt ein runder "+"-Knopf.
    final join = find.byWidgetPredicate((w) => w is RoundIconButton && w.label == 'Beitreten');
    await tester.ensureVisible(join.first);
    await settle(tester);
    await tester.tap(join.first);
    await settle(tester);
    expect(api.members.contains('g1'), isTrue);
    expect(store.isMember('g1'), isTrue);
  });

  testWidgets('Freunde finden per Nutzername', (tester) async {
    store = makeStore(uid: 'u1');
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Profil').last);
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Leute finden').last);
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'le');
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);
    expect(find.text('Lena'), findsOneWidget);
    await tester.tap(find.text('🙌 Connecten'));
    await settle(tester);
    // Beim ersten Connecten erklärt ein Blatt, wie man sich verbindet.
    expect(find.text('So connectet ihr euch'), findsOneWidget);
    await tester.tap(find.text('🙌 Mit Lena connecten'));
    await settle(tester);
    expect(api.follows.contains('u2'), isTrue);
  });

  testWidgets('Connections: Profil geschlossen, Gemeinsames sichtbar, Connecten', (tester) async {
    store = makeStore(uid: 'u1');
    api.common = PeopleCommon(
      people: [FakeLoclApi.me], peopleCount: 2, interests: ['Bouldern'],
      groups: [('g1', 'Bouldern Ost')], events: [('e1', 'Jazz im Park')], activities: 1, age: 29);
    await phone(tester);
    await tester.pumpWidget(MaterialApp(theme: LoclTheme.light(), home: StoreScope(store: store, child: PersonScreen(person: FakeLoclApi.lena))));
    await settle(tester);
    expect(find.text('Zusammen was erleben?'), findsOneWidget);
    expect(find.text('Lena, 29'), findsOneWidget);
    expect(find.text('Ihr kennt beide'), findsOneWidget);
    expect(find.text('Gemeinsame Gruppen'), findsOneWidget);
    expect(find.text('🎟 Jazz im Park'), findsOneWidget);
    expect(find.text('Nachricht'), findsNothing);
    expect(find.text('Noch nicht connected'), findsOneWidget);
    expect(find.textContaining('Drückt ihr beide auf Connecten'), findsOneWidget);
    expect(find.text('Sichtbar, sobald ihr connected seid'), findsOneWidget);
    await tester.tap(find.text('🙌 Connecten'));
    await settle(tester);
    await tester.tap(find.text('🙌 Mit Lena connecten'));
    await settle(tester);
    expect(api.follows.contains('u2'), isTrue);
  });

  testWidgets('Connections: dale-Team-Profile sind immer offen', (tester) async {
    store = makeStore(uid: 'u1');
    api.common = PeopleCommon(people: const [], peopleCount: 0, interests: ['Tanzen']);
    const team = LoclPerson(id: 'u9', name: 'Leon von dale', isDemo: true);
    await phone(tester);
    await tester.pumpWidget(MaterialApp(theme: LoclTheme.light(), home: StoreScope(store: store, child: const PersonScreen(person: team))));
    await settle(tester);
    expect(find.text('Nachricht'), findsOneWidget);
    expect(find.text('Sichtbar, sobald ihr connected seid'), findsNothing);
    expect(find.text('War hier'), findsOneWidget);
  });
}

/// Helle Flächen und unsichtbarer Text im Dunkelmodus (Belal 14.12.).
/// Wischt vorher die Karussells ans Ende, damit "Mehr sehen" mitgeprüft wird.
Future<List<String>> _whiteSurfaces(WidgetTester tester) async {
  final out = [...lightSurfaces(tester), ...invisibleTexts(tester)];
  await swipeCarouselsToEnd(tester);
  out.addAll([...lightSurfaces(tester), ...invisibleTexts(tester)]);
  return out;
}

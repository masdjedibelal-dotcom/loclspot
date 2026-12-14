import 'package:mingalive/design/locl_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
    // Ohne Konto: nur Login, kein Umschauen als Gast.
    expect(find.bySemanticsLabel('Einfach wieder was erleben.'), findsOneWidget);
    expect(find.text('Erst mal umschauen'), findsNothing);

    // Angemeldet: weiter zu den Interessen.
    store = makeStore(uid: 'u1');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(LoclApp(store: store));
    await settle(tester);
    expect(find.text('Worauf hast du Lust?'), findsOneWidget);
    await tester.tap(find.text('Laufen'));
    await tester.pump();
    expect(find.text('4 ausgewählt'), findsOneWidget);

    await tester.tap(find.text('Weiter'));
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
    expect(_whiteSurfaces(tester), isEmpty, reason: 'Weiße Flächen im Dunkelmodus (Start)');
    for (final tab in ['Entdecken', 'Community', 'Profil', 'Home']) {
      await tester.tap(find.bySemanticsLabel(tab).last);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: tab);
      expect(_whiteSurfaces(tester), isEmpty, reason: 'Weiße Flächen im Dunkelmodus ($tab)');
    }
  });

  testWidgets('Alle Tabs öffnen ohne Layout-Fehler', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    for (final tab in ['Entdecken', 'Community', 'Profil', 'Home']) {
      await tester.tap(find.bySemanticsLabel(tab).last);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: tab);
    }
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

    // Events stehen in Entdecken unter "Diese Woche" (heute).
    await tester.tap(find.bySemanticsLabel('Entdecken').last);
    await settle(tester);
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
    await tester.ensureVisible(find.text('Beitreten').first);
    await settle(tester);
    await tester.tap(find.text('Beitreten').first);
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
    await tester.tap(find.bySemanticsLabel('Freunde finden').last);
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'le');
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);
    expect(find.text('Lena'), findsOneWidget);
    await tester.tap(find.text('Folgen'));
    await settle(tester);
    expect(api.follows.contains('u2'), isTrue);
  });
}

/// Große weiße Flächen (Karten, Blätter) auf dem Bildschirm. Im Dunkelmodus
/// darf es keine geben (Belal 14.12.). Kleine Pillen auf Fotos zählen nicht.
List<String> _whiteSurfaces(WidgetTester tester) {
  const white = Color(0xFFFFFFFF);
  final out = <String>[];
  void check(Element e, Color? c) {
    if (c != white) return;
    final box = e.renderObject;
    if (box is! RenderBox || !box.hasSize || !box.attached) return;
    if (box.size.width < 120 || box.size.height < 60) return;
    out.add('${e.widget.runtimeType} ${box.size} ${e.debugGetCreatorChain(6)}');
  }
  for (final e in find.byType(Material).evaluate()) {
    check(e, (e.widget as Material).color);
  }
  for (final e in find.byType(DecoratedBox).evaluate()) {
    final d = (e.widget as DecoratedBox).decoration;
    if (d is BoxDecoration) check(e, d.color);
  }
  return out;
}

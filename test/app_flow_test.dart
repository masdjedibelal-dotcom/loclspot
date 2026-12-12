import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mingalive/design/locl_design.dart';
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

  testWidgets('Einstieg: Login → Interessen → Home', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store));
    await settle(tester);
    expect(find.text('Was gerade wirklich in deiner Nähe los ist.'), findsOneWidget);

    await tester.tap(find.text('Erst mal umschauen'));
    await settle(tester);
    expect(find.text('Worauf hast du Lust?'), findsOneWidget);
    await tester.tap(find.text('Drinks'));
    await tester.pump();
    expect(find.text('4 ausgewählt'), findsOneWidget);

    await tester.tap(find.text('Weiter'));
    await settle(tester);
    expect(find.byType(DaleWordmark), findsWidgets);
    expect(find.text('Café Frischhut'), findsWidgets);
    expect(store.interests.contains('Drinks'), isTrue);
  });

  testWidgets('Alle Tabs öffnen ohne Layout-Fehler', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    for (final tab in ['Karte', 'Community', 'Profil', 'Home']) {
      await tester.tap(find.bySemanticsLabel(tab).last);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: tab);
    }
  });

  testWidgets('Kamera-Knopf öffnet die Kamera mit Modi', (tester) async {
    store = makeStore(uid: 'u1');
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Kamera').last);
    await settle(tester);
    expect(find.text('Moment posten'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Treffen').last);
    await settle(tester);
    expect(find.text('Treffen starten'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Frage').last);
    await settle(tester);
    expect(find.text('Frag die Leute vor Ort'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Angemeldet: Event zusagen und Gruppe beitreten', (tester) async {
    store = makeStore(uid: 'u1');
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);

    // Events von heute stehen auf Home unter "Heute los".
    final vertical = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
    await tester.scrollUntilVisible(find.text('Feierabend-Drinks'), 300, scrollable: vertical);
    expect(find.text('Heute los'), findsOneWidget);
    await settle(tester);
    await tester.tap(find.text('Feierabend-Drinks').first);
    await settle(tester);
    await tester.tap(find.text('Ich bin dabei'));
    await settle(tester);
    expect(api.going.contains('e1'), isTrue);
    expect(find.text('Du bist dabei'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Zurück').last);
    await settle(tester);

    await tester.tap(find.bySemanticsLabel('Community').last);
    await settle(tester);
    await tester.tap(find.text('Gruppen').last);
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

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late LoclStore store;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = LoclStore(clock: () => DateTime(2026, 12, 10, 12));
  });

  Future<void> phone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('Einstieg: Login → Interessen → Für dich', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Raus aus dem Feed. Rein in deine Stadt.'), findsOneWidget);

    await tester.tap(find.text('Erst mal umschauen'));
    await tester.pumpAndSettle();
    expect(find.text('Worauf hast du Lust?'), findsOneWidget);
    expect(find.text('3 ausgewählt'), findsOneWidget);

    await tester.tap(find.text('Bars'));
    await tester.pump();
    expect(find.text('4 ausgewählt'), findsOneWidget);

    await tester.tap(find.text('Weiter'));
    await tester.pumpAndSettle();
    expect(find.text('Tag planen'), findsOneWidget);
    expect(find.text('Café Frischhut'), findsWidgets);
    expect(store.interests.contains('Bars'), isTrue);
  });

  testWidgets('Alle Tabs öffnen ohne Layout-Fehler', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await tester.pumpAndSettle();
    for (final tab in ['Karte', 'Listen', 'Community', 'Profil', 'Für dich']) {
      await tester.tap(find.bySemanticsLabel(tab).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab);
    }
  });

  testWidgets('Spot speichern über Liste und Treffen zusagen', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Spot ansehen').first);
    await tester.pumpAndSettle();
    expect(find.text('Deine Freunde'.toUpperCase()), findsOneWidget);

    await tester.ensureVisible(find.text('Zur Liste'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zur Liste'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Laptop-Cafés').last);
    await tester.pumpAndSettle();
    expect(store.isSaved('demo-frischhut'), isTrue);

    await tester.ensureVisible(find.text('Zum Treffen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zum Treffen'));
    await tester.pumpAndSettle();
    expect(find.text('Frühstücksrunde'), findsOneWidget);
    expect(find.text('9 sind dabei'), findsOneWidget);
    await tester.tap(find.text('Ich bin dabei'));
    await tester.pumpAndSettle();
    expect(find.text('Du bist dabei'), findsOneWidget);
    expect(find.text('10 sind dabei'), findsOneWidget);
  });

  testWidgets('Creator-Liste: folgen und Profil öffnen', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Listen').last);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('Rooftops im Sommer')));
    await tester.pumpAndSettle();
    expect(find.text('Folgen'), findsOneWidget);
    await tester.tap(find.text('Folgen'));
    await tester.pump();
    expect(store.isFollowing('jo'), isTrue);
    await tester.tap(find.text('Jo Weber'));
    await tester.pumpAndSettle();
    expect(find.text('@jo.oben'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('KI-Tripplan ohne Key erstellt Regelplan und speichert Liste', (tester) async {
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tag planen'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dein Tag in'), findsOneWidget);
    expect(find.text('FRÜHSTÜCK'), findsOneWidget);
    final before = store.myLists.length;
    await tester.tap(find.text('Als Liste speichern'));
    await tester.pumpAndSettle();
    expect(store.myLists.length, before + 1);
    expect(tester.takeException(), isNull);
  });
}

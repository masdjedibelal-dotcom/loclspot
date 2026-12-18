import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/data/taste.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:mingalive/app/screens/story_screen.dart';
import 'package:mingalive/design/locl_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_api.dart';

void main() {
  Future<void> phone(WidgetTester tester, {Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  LoclStore store() => LoclStore(api: FakeLoclApi(), locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));

  testWidgets('Story: alle Seiten ohne Überlauf (iPhone)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store()));
    await settle(tester);
    for (var i = 0; i < 4; i++) {
      expect(tester.takeException(), isNull);
      expect(find.text('Tippen für weiter'), findsOneWidget, reason: 'Seite $i');
      await tester.tap(find.text('Tippen für weiter'));
      await settle(tester);
    }
    expect(find.bySemanticsLabel('Online finden. Offline erleben.'), findsOneWidget);
    expect(find.text('Neue Leute. Neue Dinge. Gemeinsam erleben.'), findsOneWidget);
  });

  // Dunkel wird beim App-Start festgelegt, daher hier die Story allein.
  testWidgets('Story: alle Seiten ohne Überlauf (kleines iPhone dunkel)', (tester) async {
    LoclTheme.dark.value = true;
    addTearDown(() => LoclTheme.dark.value = false);
    await phone(tester, size: const Size(375, 667));
    var done = false;
    await tester.pumpWidget(MaterialApp(home: StoryScreen(onDone: () => done = true)));
    await settle(tester);
    for (var i = 0; i < 4; i++) {
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Tippen für weiter'));
      await settle(tester);
    }
    expect(done, isTrue);
  });

  testWidgets('Story: Tippen rechts weiter, links zurück', (tester) async {
    await phone(tester);
    var done = false;
    await tester.pumpWidget(MaterialApp(home: StoryScreen(onDone: () => done = true)));
    await settle(tester);
    expect(find.text('SEHEN'), findsOneWidget);
    await tester.tapAt(const Offset(330, 420));
    await settle(tester);
    expect(find.text('MITMACHEN'), findsOneWidget);
    await tester.tapAt(const Offset(30, 420));
    await settle(tester);
    expect(find.text('SEHEN'), findsOneWidget);
    expect(done, isFalse);
  });

  testWidgets('Story: Überspringen führt zum Login, beim nächsten Start keine Story', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await phone(tester);
    await tester.pumpWidget(LoclApp(store: store()));
    await settle(tester);
    await tester.tap(find.text('Überspringen'));
    await settle(tester);
    expect(find.bySemanticsLabel('Online finden. Offline erleben.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(LoclApp(store: store()));
    await settle(tester);
    expect(find.text('Sieh, was um dich los ist.'), findsNothing);
    expect(find.bySemanticsLabel('Online finden. Offline erleben.'), findsOneWidget);
  });

  test('Listen im Onboarding: passende Listen vor unpassenden', () {
    LoclList list(String id, String title, List<String> spots) =>
        LoclList(id: id, title: title, owner: const LoclPerson(id: 'dale', name: 'dale'), spotIds: spots);
    final kaffee = list('k', 'Richtig guter Kaffee', ['c1', 'c2', 'c3']);
    final doener = list('d', 'Die besten Döner der Stadt', ['f1', 'f2', 'f3']);
    final cats = {'c1': 'cafe', 'c2': 'cafe', 'c3': 'cafe', 'f1': 'food', 'f2': 'food', 'f3': 'food'};
    LoclSpot? spotOf(String id) => cats[id] == null ? null : LoclSpot(id: id, placeId: id, category: cats[id]!);
    final mine = {'Kaffee', 'Brunch'};
    expect(onboardingListFit(kaffee, mine, {}, spotOf), greaterThan(onboardingListFit(doener, mine, {}, spotOf)));
    // Eigene Lieblingsspots zählen mit.
    expect(onboardingListFit(doener, mine, {'f1', 'f2', 'f3'}, spotOf), greaterThan(onboardingListFit(doener, mine, {}, spotOf)));
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_api.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('18 Jahre: am Geburtstag erlaubt, am Tag davor nicht', () {
    final birth = DateTime(2008, 12, 12);
    expect(LoclStore.isAdultOn(birth, DateTime(2026, 12, 12)), isTrue);
    expect(LoclStore.isAdultOn(birth, DateTime(2026, 12, 11)), isFalse);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('Angemeldet ohne Geburtsdatum: Altersabfrage statt App', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = FakeLoclApi(uid: 'me')..storedBirthdate = null;
    final store = LoclStore(api: api, locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    await settle(tester);
    expect(find.text('Wann hast du Geburtstag?'), findsOneWidget);

    await store.setBirthdate(DateTime(2010, 1, 1));
    await settle(tester);
    expect(find.text('dale ist erst ab 18'), findsOneWidget);
  });
}

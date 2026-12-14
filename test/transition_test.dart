import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_api.dart';

/// Zählt, wie oft eine Seite wegen neuer Store-Daten neu baut.
class _Counter extends StatelessWidget {
  const _Counter(this.builds);
  final List<int> builds;
  @override
  Widget build(BuildContext context) {
    context.store;
    builds[0]++;
    return const SizedBox.expand();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // Ruckeln beim Seitenwechsel (Belal 14.12.): Neue Daten während eines
  // Übergangs bauen die Seiten nicht mitten in der Animation neu, sondern
  // genau einmal, wenn der Übergang fertig ist.
  testWidgets('Kein Neuaufbau während Seitenwechsel, einmal danach', (tester) async {
    final store = LoclStore(api: FakeLoclApi(uid: 'me'), locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
    final home = [0], page = [0];
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(StoreScope(
      store: store,
      child: MaterialApp(navigatorKey: nav, home: StoreGate(child: _Counter(home))),
    ));
    expect(home[0], 1);

    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => StoreGate(child: _Counter(page))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final homeBefore = home[0], pageBefore = page[0];
    store.notifyListeners();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(page[0], pageBefore, reason: 'neue Seite baut mitten im Hineinfahren neu');
    expect(home[0], homeBefore, reason: 'verdeckte Seite baut neu');
    await tester.pumpAndSettle();
    expect(page[0], pageBefore + 1, reason: 'nach dem Hineinfahren einmal nachzeichnen');

    // Zurück: Home bekommt die verpassten Daten erst, wenn die Seite weg ist.
    nav.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final homeMid = home[0];
    store.notifyListeners();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(home[0], homeMid, reason: 'Home baut mitten im Zurückfahren neu');
    await tester.pumpAndSettle();
    expect(home[0], homeMid + 1, reason: 'nach dem Zurück einmal nachzeichnen');

    // Ruhig oben: sofort neu.
    store.notifyListeners();
    await tester.pump();
    await tester.pump();
    expect(home[0], homeMid + 2);
  });
}

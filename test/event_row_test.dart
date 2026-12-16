import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/design/locl_theme.dart';
import 'package:mingalive/app/screens/lists_screen.dart' show EventTile, eventRowHeight;
import 'package:mingalive/app/widgets/common.dart' as sc show SoftCard;
import 'package:mingalive/app/widgets/common.dart' show StoreScope;
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_api.dart';

/// Belal 14.12.: Event-Karten in Karussells dürfen nicht gestreckt sein und
/// unten nicht an der Reihe abgeschnitten werden.
void main() {
  for (final scale in [1.0, 1.3]) {
    testWidgets('Top Events: Karte passt in die Reihe (Schrift $scale)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final store = LoclStore(api: FakeLoclApi(uid: 'u1'), locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
      // Belal 16.12.: Top Events sind aus Entdecken raus; die Reihe gibt es
      // noch im Start-Bildschirm. Darum hier eine Reihe wie dort.
      await tester.pumpWidget(MaterialApp(
          theme: LoclTheme.light(),
          home: StoreScope(
              store: store,
              child: Builder(
                  builder: (context) => Scaffold(
                        body: SizedBox(
                          height: eventRowHeight(context),
                          child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
                            for (final e in StoreScope.of(context).events.take(1)) EventTile(event: e, onAsk: () {}),
                          ]),
                        ),
                      )))));
      store.load();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final tile = find.byType(EventTile).first;
      expect(tile, findsOneWidget);
      final row = find.ancestor(of: tile, matching: find.byType(ListView)).first;
      final card = find.descendant(of: tile, matching: find.byType(sc.SoftCard)).first;
      final rowBox = tester.getRect(row);
      final cardBox = tester.getRect(card);
      // ignore: avoid_print
      print('Schrift $scale: Reihe ${rowBox.height}, Karte ${cardBox.height}');
      expect(cardBox.bottom, lessThanOrEqualTo(rowBox.bottom - 10), reason: 'Platz für den Schatten');
      expect(rowBox.bottom - cardBox.bottom, lessThan(30), reason: 'kein großer leerer Streifen');
      expect(tester.takeException(), isNull);
    });
  }
}

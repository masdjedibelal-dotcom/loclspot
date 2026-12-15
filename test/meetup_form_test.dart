import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/widgets/common.dart';
import 'package:mingalive/app/widgets/meetup_card.dart';
import 'package:mingalive/app/widgets/when_picker.dart';
import 'package:mingalive/design/locl_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_api.dart';

void main() {
  group('WhenValue', () {
    final now = DateTime(2026, 12, 15, 21, 35);
    test('Tag allein reicht nicht, erst mit Uhrzeit vollständig', () {
      final d = WhenValue.day(DateTime(2026, 12, 16));
      expect(d.needsTime, isTrue);
      expect(d.at(now), isNull);
      final t = d.withMinutes(19 * 60 + 30);
      expect(t.complete, isTrue);
      expect(t.at(now), DateTime(2026, 12, 16, 19, 30));
    });
    test('Am Anfang ist nichts gewählt, Offen ist bewusst', () {
      expect(WhenValue.unset.needsDay, isTrue);
      expect(WhenValue.open.complete, isTrue);
      expect(WhenValue.open.at(now), isNull);
      expect(WhenValue.now.at(now), now);
    });
  });

  testWidgets('Aktivität starten: Knopf sagt, was fehlt; keine Uhrzeit ohne Wahl', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = LoclStore(api: FakeLoclApi(uid: 'u1'), locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
    final shotKey = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: shotKey,
      child: MaterialApp(theme: LoclTheme.light(), home: StoreScope(store: store, child: meetupFormForTest())),
    ));
    await tester.pumpAndSettle();
    Future<void> shot(String name) async {
      final dir = Platform.environment['SHOT_DIR'];
      if (dir == null) return;
      await tester.runAsync(() async {
        final b = shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    expect(find.text('Wähl, was ihr macht'), findsOneWidget);
    expect(find.text('Was hast du vor?'), findsNothing);
    expect(find.text('0/140'), findsNothing);
    await shot('1-start');

    await tester.tap(find.text('Tennis'));
    await tester.pump();
    expect(find.text('Wähl, wann'), findsOneWidget);

    await tester.tap(find.text('Morgen'));
    await tester.pumpAndSettle();
    expect(find.text('Wähl eine Uhrzeit'), findsOneWidget);
    expect(find.text('Um wie viel Uhr?'), findsOneWidget);
    expect(find.textContaining('18:00 ·'), findsNothing);
    await tester.ensureVisible(find.text('Um wie viel Uhr?'));
    await tester.pumpAndSettle();
    await shot('2-morgen-ohne-uhrzeit');

    await tester.tap(find.text('18:30'));
    await tester.pumpAndSettle();
    expect(find.text('Wähl eine Uhrzeit'), findsNothing);
    expect(find.text('Aktivität starten'), findsNWidgets(2)); // Kopf + Knopf
    expect(find.text('Tennis · morgen 18:30 · Ort offen'), findsOneWidget);
    await shot('3-fertig');

    await tester.tap(find.text('Mehr'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    await shot('4-mehr-offen');
  });
}

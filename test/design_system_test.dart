import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/design/design_gallery.dart';
import 'package:mingalive/design/locl_design.dart';

Widget _app(Widget child) =>
    MaterialApp(theme: LoclTheme.light(), home: child);

void main() {
  testWidgets('Galerie rendert ohne Layout-Fehler', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const DesignGallery()));
    expect(find.text('Designsystem'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Button wechselt auf „Du bist dabei“', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const DesignGallery()));
    await tester.tap(find.text('Ich bin dabei'));
    await tester.pump();
    expect(find.text('Du bist dabei'), findsOneWidget);
  });

  testWidgets('Tab-Leiste zeigt nur den aktiven Tab mit Text', (tester) async {
    var current = 0;
    await tester.pumpWidget(_app(Scaffold(
      body: StatefulBuilder(
        builder: (context, setState) => Center(
          child: SizedBox(
            width: 362,
            child: LoclTabBar(
              items: LoclTabBar.defaultItems,
              currentIndex: current,
              onTap: (i) => setState(() => current = i),
            ),
          ),
        ),
      ),
    )));
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Entdecken'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Entdecken'));
    await tester.pumpAndSettle();
    expect(find.text('Entdecken'), findsOneWidget);
    expect(find.text('Home'), findsNothing);
  });

  testWidgets('Tab-Leiste mit Kamera-Knopf in der Mitte', (tester) async {
    var camera = 0;
    await tester.pumpWidget(_app(Scaffold(
      body: Center(
        child: SizedBox(
          width: 362,
          child: LoclTabBar(items: LoclTabBar.defaultItems, currentIndex: 0, onTap: (_) {}, onCenter: () => camera++),
        ),
      ),
    )));
    await tester.tap(find.bySemanticsLabel('Kamera'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(camera, 1);
    expect(tester.takeException(), isNull);
  });

  test('Textfarbe passt zur Fläche', () {
    expect(LoclColors.onColor(LoclColors.pink), LoclColors.white);
    expect(LoclColors.onColor(LoclColors.sun), LoclColors.ink);
  });
}

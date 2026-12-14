// Gemeinsame Dunkelmodus-Prüfung für Widget-Tests (test/app_flow_test.dart)
// und den Simulator-Rundgang (integration_test/tour_test.dart).
//
// Belal 14.12.: Im Dunkelmodus gibt es keine hellen Flächen. Die alte Prüfung
// suchte nur nach exakt #FFFFFF und übersah so die "Mehr sehen"-Kachel
// (LoclColors.ink = #F5F5F5 im Dunkelmodus) samt unsichtbarem weißen Text.
// Jetzt zählt die Helligkeit, und Text, der so hell/dunkel ist wie sein
// Hintergrund, fällt ebenfalls auf.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ab dieser Helligkeit (0..1) gilt eine Fläche als "weiß".
const lightLuminance = 0.6;

bool _opaque(Color? c) => c != null && c.a >= 0.85;

/// Große helle Flächen (Karten, Blätter, Kacheln). Kleine Pillen und runde
/// Knöpfe (unter 120 x 60) zählen nicht.
List<String> lightSurfaces(WidgetTester tester) {
  final out = <String>[];
  void check(Element e, Color? c) {
    if (!_opaque(c) || c!.computeLuminance() < lightLuminance) return;
    final box = e.renderObject;
    if (box is! RenderBox || !box.hasSize || !box.attached) return;
    if (box.size.width < 120 || box.size.height < 60) return;
    out.add('${e.widget.runtimeType} ${box.size.width.round()}x${box.size.height.round()} '
        '#${c.toARGB32().toRadixString(16)} ← ${e.debugGetCreatorChain(4)}');
  }

  for (final e in find.byType(Material).evaluate()) {
    final m = e.widget as Material;
    if (m.type != MaterialType.transparency) check(e, m.color);
  }
  for (final e in find.byType(DecoratedBox).evaluate()) {
    final d = (e.widget as DecoratedBox).decoration;
    if (d is BoxDecoration) check(e, d.color);
  }
  for (final e in find.byType(ColoredBox).evaluate()) {
    check(e, (e.widget as ColoredBox).color);
  }
  return out;
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

Color? _background(Element e) {
  Color? found;
  e.visitAncestorElements((a) {
    final w = a.widget;
    Color? c;
    if (w is DecoratedBox && w.decoration is BoxDecoration) c = (w.decoration as BoxDecoration).color;
    if (w is ColoredBox) c = w.color;
    if (w is Material && w.type != MaterialType.transparency) c = w.color;
    if (_opaque(c)) {
      found = c;
      return false;
    }
    return true;
  });
  return found;
}

/// Text, der auf seinem eigenen Hintergrund kaum zu sehen ist (z. B. weiß auf
/// fast weiß). Gilt in hell und dunkel.
List<String> invisibleTexts(WidgetTester tester) {
  final out = <String>[];
  for (final e in find.byType(RichText).evaluate()) {
    final rt = e.widget as RichText;
    final color = rt.text.style?.color;
    if (!_opaque(color)) continue;
    final box = e.renderObject;
    if (box is! RenderParagraph || !box.hasSize || !box.attached || box.size.isEmpty) continue;
    final bg = _background(e);
    if (bg == null) continue;
    if (_contrast(color!, bg) < 1.5) {
      out.add('"${rt.text.toPlainText().replaceAll('\n', ' ')}" '
          '#${color.toARGB32().toRadixString(16)} auf #${bg.toARGB32().toRadixString(16)}');
    }
  }
  return out;
}

/// Wischt alle waagrechten Reihen (PageView, ListView) bis ans Ende, damit
/// auch letzte Kacheln ("Mehr sehen", "Alle ansehen") gebaut und geprüft werden.
Future<void> swipeCarouselsToEnd(WidgetTester tester, {Future<void> Function()? settle}) async {
  final states = tester.stateList<ScrollableState>(find.byType(Scrollable)).toList();
  for (final st in states) {
    if (!st.mounted || axisDirectionToAxis(st.axisDirection) != Axis.horizontal) continue;
    final pos = st.position;
    if (!pos.hasContentDimensions || pos.maxScrollExtent <= 0) continue;
    pos.jumpTo(pos.maxScrollExtent);
  }
  if (settle != null) {
    await settle();
  } else {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

// Vorschau "Plan mir den Tag" (nur lokal): flutter test tool/shots/plan_strip_test.dart --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/widgets/quiet_parts.dart';
import 'package:mingalive/design/locl_design.dart';

void main() {
  testWidgets('Plan mir den Tag', (tester) async {
    tester.view.physicalSize = const Size(780, 360);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: LoclColors.cream,
        body: const Padding(padding: EdgeInsets.fromLTRB(14, 40, 14, 0), child: PlanDayStrip()),
      ),
    ));
    await tester.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('plan_strip.png'));
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/widgets/common.dart';

void main() {
  testWidgets('Toast verschwindet beim Seitenwechsel', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: loclMessengerKey,
      navigatorObservers: [SnackOnRouteChange()],
      home: Scaffold(body: Builder(builder: (c) {
        ctx = c;
        return const SizedBox();
      })),
    ));
    ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Profilbild gespeichert.')));
    await tester.pumpAndSettle();
    expect(find.text('Profilbild gespeichert.'), findsOneWidget);
    Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Neu'))));
    await tester.pumpAndSettle();
    expect(find.text('Profilbild gespeichert.'), findsNothing);
  });
}

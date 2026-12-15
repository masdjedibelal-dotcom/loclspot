import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/locl_store.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/locl_app.dart';
import 'package:mingalive/app/routes.dart';
import 'package:mingalive/app/screens/shell_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_api.dart';

class _Api extends FakeLoclApi {
  _Api() : super(uid: 'u1');
  final people = [for (var i = 0; i < 27; i++) LoclPerson(id: 'p$i', name: 'Person Nummer $i', username: 'p$i')];
  @override
  Future<List<LoclPerson>> groupMembers(String groupId, {int offset = 0, int limit = 50}) async => offset == 0 ? people : const [];
  @override
  Future<List<(String, int)>> groupSpots(String groupId) async => [for (final s in spots.take(3)) (s.id, 18)];
  @override
  Future<List<LoclMeetup>> meetups() async => [
        LoclMeetup(id: 'm1', host: people[1], groupId: 'g1', spotId: spots.first.id, note: 'Galerierunde Maxvorstadt, danach was trinken? Kamera mitbringen', activity: 'Sonstiges', startsAt: DateTime(2026, 12, 10, 17), joiners: people.take(1).toList()),
      ];
}

/// Senior-Check 14.12.: Gruppenseite lief beim Laden 12 px über (iPhone 16 Pro Max).
void main() {
  testWidgets('Gruppe ohne Überlauf', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _Api();
    final store = LoclStore(api: api, locator: () async => (48.1374, 11.5755), clock: () => DateTime(2026, 12, 10, 12));
    await tester.pumpWidget(LoclApp(store: store, skipIntro: true));
    for (var i = 0; i < 10; i++) { await tester.pump(const Duration(milliseconds: 100)); }
    final ctx = tester.element(find.byType(ShellScreen));
    LoclRoutes.group(ctx, const LoclGroup(id: 'g1', name: 'Kultur & Kino', ownerId: 'u2', memberCount: 27, about: 'Ausstellungen, Kino, Lesungen. Danach reden wir drüber.'));
    for (var i = 0; i < 20; i++) { await tester.pump(const Duration(milliseconds: 100)); }
    expect(tester.takeException(), isNull, reason: 'Laden');
    for (var k = 0; k < 4; k++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
      for (var i = 0; i < 5; i++) { await tester.pump(const Duration(milliseconds: 100)); }
      expect(tester.takeException(), isNull, reason: 'scroll $k');
    }
  });
}

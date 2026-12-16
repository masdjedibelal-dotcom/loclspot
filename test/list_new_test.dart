import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/models.dart';

void main() {
  test('NEU nur für Orte, die nach dem Anlegen der Liste dazukamen', () {
    final now = DateTime(2026, 12, 16, 12);
    final start = DateTime(2026, 12, 15, 10);
    LoclList l(Map<String, DateTime> at) =>
        LoclList(id: 'l', title: 'L', owner: const LoclPerson(id: 'd', name: 'dale'), spotIds: at.keys.toList(), addedAt: at);
    // Frisch angelegt: nichts ist neu.
    final fresh = l({'a': start, 'b': start.add(const Duration(minutes: 5))});
    expect(fresh.newSpots(now), 0);
    expect(fresh.isNewSpot('b', now), isFalse);
    // Ein Tag später dazugekommen: neu.
    final later = l({'a': start, 'c': start.add(const Duration(hours: 25))});
    expect(later.newSpots(now), 1);
    expect(later.isNewSpot('c', now), isTrue);
    // Nach 7 Tagen nicht mehr.
    expect(later.isNewSpot('c', now.add(const Duration(days: 8))), isFalse);
  });
}

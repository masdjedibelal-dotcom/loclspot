import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/live_now.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/screens/events_screen.dart';
import 'package:mingalive/app/widgets/event_kinds.dart';

LoclEvent ev(String title, DateTime start, {DateTime? end, String? category, String source = 'destination_one'}) =>
    LoclEvent(id: title, spotId: 's', title: title, start: start, end: end, source: source, category: category);

void main() {
  // Dienstag, 15.12.2026, 11:00
  final now = DateTime(2026, 12, 15, 11);

  test('Feine Arten aus echten Titeln', () {
    String k(String t, String? c, [DateTime? s]) => EventKind.of(ev(t, s ?? DateTime(2026, 12, 15, 10), category: c)).label;
    expect(k('Münchner Christkindlmarkt am Marienplatz', 'markt'), 'Weihnachtsmarkt');
    expect(k('Sternenflotte auf der Alten Utting', 'markt'), 'Weihnachtsmarkt');
    expect(k('Eiszauber am Karlsplatz-Stachus', 'markt'), 'Eislaufen');
    expect(k('Tollwood – das Winterfestival', 'markt'), 'Festival');
    expect(k('Tollwood Silvesterparty', 'party'), 'Party & Club');
    expect(k('Alice Cooper (Tollwood)', 'konzert'), 'Konzert');
    expect(k('Starkbierfest am Nockherberg', 'fest'), 'Volksfest & Bier');
    expect(k('Oktoberfest', 'fest'), 'Volksfest & Bier');
    expect(k('Straßenfasching „München narrisch“', 'fest'), 'Straßenfest');
    expect(k('Auer Maidult', 'markt', DateTime(2027, 4, 24)), 'Markt & Dult');
    expect(k('Die Münchner Altstadt - Geschichte und Geschichten', 'fuehrung'), 'Stadtführung');
    expect(k('Handball-WM: Deutschland – Serbien', 'sport'), 'Sport');
    expect(k('Isle of Summer Festival', 'party'), 'Festival');
  });

  test('Chronologisch nach Monaten, Laufende stehen heute', () {
    final events = [
      ev('Oasis', DateTime(2027, 7, 1, 20), category: 'konzert', source: 'dale'),
      ev('Silvester im P1', DateTime(2026, 12, 31, 22), category: 'party', source: 'dale'),
      // Läuft schon seit Tagen ("Täglich bis 24.12."): steht oben im Dezember.
      ev('Christkindlmarkt', DateTime(2026, 12, 1, 10), end: DateTime(2026, 12, 24, 20), category: 'markt'),
      ev('Fanta 4', DateTime(2027, 1, 16, 20), category: 'konzert', source: 'dale'),
    ];
    final m = eventsByMonth(events, now);
    expect(m.map((x) => x.$1).toList(), ['Dezember', 'Januar 2027', 'Juli 2027']);
    expect(m.first.$2.map((e) => e.title).toList(), ['Christkindlmarkt', 'Silvester im P1']);
  });

  test('Zeitfilter Morgen nimmt laufende Märkte mit', () {
    final markt = ev('Markt', DateTime(2026, 12, 15, 10), end: DateTime(2026, 12, 23, 20), category: 'markt');
    final heute = ev('Heute', DateTime(2026, 12, 15, 20));
    final morgen = ev('Morgen', DateTime(2026, 12, 16, 20));
    expect(eventInRange(markt, 'Morgen', now), isTrue);
    expect(eventInRange(heute, 'Morgen', now), isFalse);
    expect(eventInRange(morgen, 'Morgen', now), isTrue);
    expect(eventInRange(morgen, 'Jederzeit', now), isTrue);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/models.dart';

LoclEvent ev(DateTime start, DateTime? end, {List<({Set<int> days, int from, int to})> hours = const [], String source = 'destination_one'}) =>
    LoclEvent(id: 'e', spotId: 's', title: 'Markt', start: start, end: end, source: source, hours: hours);

void main() {
  // Montag, 14.12.2026, 17:15
  final now = DateTime(2026, 12, 14, 17, 15);

  test('Weihnachtsmarkt ohne Öffnungszeiten: täglich bis, kein Wochentag + Uhrzeit', () {
    final e = ev(DateTime(2026, 12, 14, 10), DateTime(2026, 12, 22, 13, 30));
    expect(e.badgeOn(now), 'Täglich bis 22.12.');
    expect(e.headlineOn(now), 'Täglich bis 22.12.');
    expect(e.timeTextOn(now), 'täglich bis 22.12.');
  });

  test('Ende um Mitternacht zählt zum Vortag', () {
    final e = ev(DateTime(2026, 12, 14, 10), DateTime(2026, 12, 22));
    expect(e.badgeOn(now), 'Täglich bis 21.12.');
  });

  test('Mit Öffnungszeiten: jetzt offen / heute ab', () {
    final h = [(days: {1, 2, 3, 4, 5, 6, 7}, from: 11 * 60, to: 21 * 60)];
    final e = ev(DateTime(2026, 12, 14, 11), DateTime(2026, 12, 23, 21), hours: h);
    expect(e.badgeOn(now), 'Jetzt offen');
    expect(e.badgeOn(DateTime(2026, 12, 14, 9)), 'Heute ab 11 Uhr');
    expect(e.badgeOn(DateTime(2026, 12, 14, 22)), 'Täglich bis 23.12.');
    expect(e.headlineOn(now), 'Täglich bis 23.12. · heute 11–21 Uhr');
  });

  test('Nicht jeden Tag offen: nur "bis"', () {
    final h = [(days: {4, 5, 6}, from: 18 * 60, to: 23 * 60)];
    final e = ev(DateTime(2026, 12, 17, 18), DateTime(2026, 12, 26, 23), hours: h);
    expect(e.badgeOn(now), 'Ab 17.12.');
    expect(e.badgeOn(DateTime(2026, 12, 19, 12)), 'Heute ab 18 Uhr');
    expect(e.badgeOn(DateTime(2026, 12, 21, 12)), 'Bis 26.12.');
  });

  test('Einzeltermin behält Wochentag und Uhrzeit', () {
    final e = ev(DateTime(2026, 12, 18, 20), DateTime(2026, 12, 18, 23), source: 'ticketmaster');
    expect(e.badgeOn(now), 'FR 20:00');
    expect(ev(DateTime(2027, 1, 15), null, source: 'ticketmaster').badgeOn(now), 'FR 15.1.');
    expect(ev(DateTime(2026, 12, 14, 17), DateTime(2026, 12, 14, 19), source: 'ticketmaster').badgeOn(now), 'JETZT');
  });
}

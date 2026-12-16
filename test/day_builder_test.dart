import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/day_builder.dart';
import 'package:mingalive/app/data/models.dart';

/// Belal 16.12.: "Warum ist Tag planen so schlecht und nur 3?" Ohne KI kam
/// ein starrer Plan mit 3 Stopps (Fitnessstudio als "Spaziergang", Park mit
/// OSM-Rohnamen, Club um 19:30). Der Plan ohne KI muss einen vollen Tag
/// bringen, der zur gewählten Lust und Tageszeit passt.
void main() {
  var n = 0;
  LoclSpot spot(String cat, String name, {String? type, String? label, double? rating, int votes = 0, double d = 0}) {
    n++;
    return LoclSpot(
      id: 's$n',
      placeId: 'p$n',
      category: cat,
      lat: 48.13 + d / 111,
      lng: 11.57,
      distanceKm: d,
      info: PlaceInfo(name: name, type: type, typeLabel: label, rating: rating, ratingCount: votes),
    );
  }

  List<LoclSpot> pool() => [
        spot('cafe', 'Café Frischhut', label: 'Café', rating: 4.6, votes: 3000, d: 0.5),
        spot('cafe', 'Brunchclub', label: 'Café', rating: 4.5, votes: 900, d: 0.8),
        spot('cafe', 'Man vs Machine', label: 'Café', rating: 4.7, votes: 1500, d: 1.0),
        spot('food', 'Trattoria Bella', type: 'italian_restaurant', label: 'Italienisch', rating: 4.6, votes: 1200, d: 1.2),
        spot('food', 'Wirtshaus Ayingers', label: 'Bayerisch', rating: 4.4, votes: 5000, d: 0.7),
        spot('outdoor', 'Englischer Garten', type: 'park', label: 'Park', rating: 4.8, votes: 40000, d: 2.0),
        spot('outdoor', 'Kronepark, Am Nockherberg / Schmedererstraße', type: 'park', label: 'Park', d: 1.5),
        spot('culture', 'Pinakothek der Moderne', type: 'museum', label: 'Museum', rating: 4.6, votes: 9000, d: 1.6),
        spot('culture', 'Kammerspiele', type: 'theater', label: 'Theater', rating: 4.6, votes: 2000, d: 0.9),
        spot('sport', 'all inclusive Fitness', type: 'gym', label: 'Fitnessstudio', rating: 4.0, votes: 300, d: 2.3),
        spot('bar', 'Schumann\'s', label: 'Cocktailbar', rating: 4.5, votes: 2500, d: 0.6),
        spot('nightlife', 'Blitz Club', type: 'night_club', label: 'Club', rating: 4.3, votes: 1800, d: 1.4),
        spot('nightlife', 'P1', type: 'night_club', label: 'Club', rating: 3.6, votes: 2500, d: 0.4),
      ];

  test('11 Uhr bis open end mit sechs Wünschen: voller Tag, jede Lust dabei', () {
    final picks = DayBuilder(
      spots: pool(),
      from: 11,
      to: 26,
      likes: ['Brunch', 'Kaffee', 'Kultur', 'Gut essen', 'Feiern', 'Draußen'],
      mode: 'Rad',
      day: DateTime(2026, 12, 19),
      random: Random(1),
    ).build();
    final steps = picks.map((p) => p.step).toList();
    expect(picks.length, inInclusiveRange(6, 7));
    for (final s in [DayStep.brunch, DayStep.kaffee, DayStep.kultur, DayStep.abendessen, DayStep.feiern, DayStep.draussen]) {
      expect(steps, contains(s));
    }
    // Reihenfolge nach Uhrzeit, Brunch zuerst, Feiern zuletzt und spät.
    expect(picks.first.step, DayStep.brunch);
    expect(picks.last.step, DayStep.feiern);
    expect(picks.last.hours, greaterThanOrEqualTo(23));
    for (var i = 1; i < picks.length; i++) {
      expect(picks[i].hours, greaterThan(picks[i - 1].hours));
    }
    final names = picks.map((p) => p.spot.name).toList();
    expect(names, isNot(contains('all inclusive Fitness')));
    expect(names.where((x) => x.contains('Kronepark')), isEmpty);
    expect(picks.firstWhere((p) => p.step == DayStep.draussen).spot.name, 'Englischer Garten');
    expect(picks.firstWhere((p) => p.step == DayStep.feiern).spot.name, 'Blitz Club');
  });

  test('Ohne Lust: sinnvoller Tag nach Uhrzeit', () {
    final picks = DayBuilder(spots: pool(), from: 10, to: 18, random: Random(2)).build();
    expect(picks.length, greaterThanOrEqualTo(4));
    expect(picks.first.hours, 10);
  });

  test('Was genau: "lieber nicht" fliegt raus, "gern" gewinnt', () {
    final picks = DayBuilder(
      spots: pool(),
      from: 18,
      to: 22,
      likes: ['Gut essen'],
      fine: {'Gut essen/Italienisch': 1, 'Gut essen/Bayerisch': -1},
      random: Random(3),
    ).build();
    expect(picks.firstWhere((p) => p.step == DayStep.abendessen).spot.name, 'Trattoria Bella');
  });

  test('Rohnamen erkennen', () {
    expect(looksLikeRawName('Kronepark, Am Nockherberg / Schmedererstraße'), isTrue);
    expect(looksLikeRawName('Café Frischhut'), isFalse);
  });
}

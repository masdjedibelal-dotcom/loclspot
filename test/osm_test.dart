import 'package:flutter_test/flutter_test.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/data/osm_hours.dart';

void main() {
  // 15.12.2026 ist ein Dienstag.
  DateTime t(int day, int h) => DateTime(2026, 12, day, h);

  test('OSM-Öffnungszeiten: übliche Formen', () {
    final a = OsmHours.parse('Mo-Fr 08:00-18:00; Sa 09:00-14:00')!;
    expect(a.at(t(15, 12)).open, true);
    expect(a.at(t(15, 12)).closesAt, t(15, 18));
    expect(a.at(t(15, 19)).open, false);
    expect(a.at(t(15, 19)).opensAt, t(16, 8));
    expect(a.at(t(19, 15)).opensAt, t(21, 8), reason: 'Sa nach 14 Uhr: erst Montag wieder');

    final night = OsmHours.parse('Tu-Sa 18:00-02:00')!;
    expect(night.at(t(16, 1)).open, true, reason: 'Mi 1 Uhr gehört zu Di abend');
    expect(night.at(t(14, 1)).open, false);

    expect(OsmHours.parse('24/7')!.at(t(15, 3)).open, true);
    expect(OsmHours.parse('Mo-Fr 11:30-14:30,17:30-23:00; Sa,Su 12:00-23:00; PH off')!.at(t(15, 15)).opensAt, DateTime(2026, 12, 15, 17, 30));
    expect(OsmHours.parse('Mo-Fr 10:00-18:00, Sa 10:00-14:00')!.at(t(19, 11)).open, true);
    expect(OsmHours.parse('Mo-Fr 09:00-17:00; We off')!.at(t(16, 11)).open, false);
  });

  test('OSM-Öffnungszeiten: Unbekanntes gilt als unbekannt', () {
    expect(OsmHours.parse('Jan-Mar Mo 10:00-12:00'), isNull);
    expect(OsmHours.parse('sunrise-sunset'), isNull);
    expect(OsmHours.parse(''), isNull);
    expect(OsmHours.parse(null), isNull);
  });

  test('Spot aus der Datenbank mit OSM-Daten hat sofort einen Namen', () {
    final s = LoclSpot.fromJson({
      'id': 'abc', 'google_place_id': null, 'category': 'cafe', 'lat': 48.1, 'lng': 11.5,
      'name': 'Café Frischhut', 'kind': 'cafe', 'kind_label': 'Café', 'address': 'Prälat-Zistl-Straße 8',
      'district': 'Altstadt', 'opening_hours': 'Mo-Su 07:00-18:00', 'fame': 3,
    });
    expect(s.hasName, true);
    expect(s.name, 'Café Frischhut');
    expect(s.placeId, 'spot:abc', reason: 'ohne Google-ID: Server sucht sie beim Öffnen nach');
    expect(s.info!.fromOsm, true);
    expect(s.info!.hoursKnown, true);
    expect(s.info!.area, 'Altstadt');
    expect(s.categoryLabel, 'Café');

    final g = LoclSpot.fromJson({'id': 'x', 'google_place_id': 'ChIJabcdefghij', 'category': 'bar'});
    expect(g.hasName, false, reason: 'reiner Google-Spot: Name kommt weiter live');
    expect(g.placeId, 'ChIJabcdefghij');
  });
}

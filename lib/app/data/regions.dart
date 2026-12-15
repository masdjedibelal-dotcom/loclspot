import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

/// Ein Gebiet, in dem dale läuft (Belal 15.12.: Start nur in München).
/// Neue Städte kommen über die Tabelle `regions` in Supabase dazu, ohne Build.
class DaleRegion {
  const DaleRegion({required this.id, required this.name, required this.lat, required this.lng, required this.radiusKm});
  final String id;
  final String name;
  final double lat;
  final double lng;
  final double radiusKm;

  bool covers(double la, double ln) => _km(lat, lng, la, ln) <= radiusKm;

  factory DaleRegion.fromJson(Map<String, dynamic> j) => DaleRegion(
        id: j['id'] as String,
        name: j['name'] as String,
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        radiusKm: (j['radius_km'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'lat': lat, 'lng': lng, 'radius_km': radiusKm};
}

double _km(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLng = (lng2 - lng1) * math.pi / 180;
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1 * math.pi / 180) * math.cos(lat2 * math.pi / 180) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

class Regions {
  Regions._();

  /// München: 25 km um den Marienplatz (Stadt plus nahes Umland). Gilt,
  /// solange die Tabelle nicht erreichbar ist. Gleicher Wert wie im Backend
  /// (supabase/functions/_shared/region.ts).
  static const munich = DaleRegion(id: 'muenchen', name: 'München', lat: 48.1374, lng: 11.5755, radiusKm: 25);

  static List<DaleRegion> live = const [munich];

  /// Wo die Vorschau hinzeigt (erste Stadt, also München).
  static DaleRegion get preview => live.isEmpty ? munich : live.first;

  static DaleRegion? at(double lat, double lng) {
    for (final r in live) {
      if (r.covers(lat, lng)) return r;
    }
    return null;
  }

  static bool covers(double lat, double lng) => at(lat, lng) != null;

  static const _prefsKey = 'dale_regions_v1';

  /// Gemerkte Liste vom letzten Start (sofort da, ohne Netz).
  static Future<void> restore() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_prefsKey);
      if (raw == null) return;
      final list = [for (final j in jsonDecode(raw) as List) DaleRegion.fromJson(Map<String, dynamic>.from(j as Map))];
      if (list.isNotEmpty) live = list;
    } catch (_) {}
  }

  /// Neue Liste vom Server übernehmen. true, wenn sich etwas geändert hat.
  static Future<bool> apply(List<DaleRegion> fresh) async {
    if (fresh.isEmpty) return false;
    final before = jsonEncode([for (final r in live) r.toJson()]);
    final after = jsonEncode([for (final r in fresh) r.toJson()]);
    if (before == after) return false;
    live = fresh;
    try {
      (await SharedPreferences.getInstance()).setString(_prefsKey, after);
    } catch (_) {}
    return true;
  }

  /// Nächste größere Stadt (für die Warteliste vorausgefüllt), ohne Google.
  /// Null, wenn keine im Umkreis von 40 km liegt.
  static String? nearestCity(double lat, double lng) {
    String? best;
    var d = 40.0;
    for (final c in cities) {
      final k = _km(lat, lng, c.$2, c.$3);
      if (k < d) {
        d = k;
        best = c.$1;
      }
    }
    return best;
  }

  /// Größere Städte in DE, AT und CH (Name, Breite, Länge).
  static const cities = <(String, double, double)>[
    ('Berlin', 52.520, 13.405),
    ('Hamburg', 53.551, 9.994),
    ('Köln', 50.938, 6.960),
    ('Frankfurt', 50.110, 8.682),
    ('Stuttgart', 48.776, 9.183),
    ('Düsseldorf', 51.227, 6.774),
    ('Leipzig', 51.340, 12.375),
    ('Dortmund', 51.514, 7.466),
    ('Essen', 51.456, 7.012),
    ('Bremen', 53.079, 8.802),
    ('Dresden', 51.050, 13.738),
    ('Hannover', 52.375, 9.732),
    ('Nürnberg', 49.452, 11.077),
    ('Duisburg', 51.435, 6.763),
    ('Bochum', 51.482, 7.216),
    ('Wuppertal', 51.256, 7.150),
    ('Bielefeld', 52.030, 8.532),
    ('Bonn', 50.737, 7.098),
    ('Münster', 51.960, 7.626),
    ('Mannheim', 49.488, 8.466),
    ('Karlsruhe', 49.007, 8.404),
    ('Augsburg', 48.371, 10.898),
    ('Wiesbaden', 50.078, 8.240),
    ('Mainz', 49.993, 8.247),
    ('Aachen', 50.776, 6.084),
    ('Kiel', 54.323, 10.123),
    ('Freiburg', 47.999, 7.842),
    ('Heidelberg', 49.399, 8.672),
    ('Regensburg', 49.013, 12.101),
    ('Ingolstadt', 48.766, 11.426),
    ('Würzburg', 49.791, 9.953),
    ('Ulm', 48.401, 9.988),
    ('Rosenheim', 47.856, 12.128),
    ('Landshut', 48.537, 12.152),
    ('Erlangen', 49.590, 11.004),
    ('Passau', 48.575, 13.461),
    ('Kempten', 47.726, 10.314),
    ('Rostock', 54.092, 12.099),
    ('Magdeburg', 52.120, 11.628),
    ('Erfurt', 50.978, 11.029),
    ('Halle', 51.483, 11.970),
    ('Potsdam', 52.391, 13.064),
    ('Kassel', 51.312, 9.480),
    ('Saarbrücken', 49.240, 6.997),
    ('Wien', 48.208, 16.373),
    ('Graz', 47.071, 15.439),
    ('Linz', 48.306, 14.286),
    ('Salzburg', 47.809, 13.055),
    ('Innsbruck', 47.269, 11.404),
    ('Zürich', 47.377, 8.541),
    ('Basel', 47.560, 7.589),
    ('Bern', 46.948, 7.447),
  ];
}

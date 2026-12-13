import 'locl_store.dart' show distanceKm;

/// Start-Viertel für den Launch in München: hier bündeln wir Aktivitäten,
/// Listen und Vorschläge, damit die App an wenigen Orten dicht und lebendig
/// wirkt (statt dünn über die ganze Stadt).
class StartArea {
  const StartArea(this.name, this.lat, this.lng, this.radiusKm);
  final String name;
  final double lat, lng, radiusKm;
}

const startAreas = <StartArea>[
  StartArea('Maxvorstadt & Schwabing', 48.1530, 11.5760, 1.8),
  StartArea('Glockenbach & Isarvorstadt', 48.1300, 11.5700, 1.3),
  StartArea('Haidhausen', 48.1290, 11.5950, 1.3),
];

/// Liegt der Punkt in einem Start-Viertel?
StartArea? startAreaAt(double? lat, double? lng) {
  if (lat == null || lng == null) return null;
  for (final a in startAreas) {
    if (distanceKm(lat, lng, a.lat, a.lng) <= a.radiusKm) return a;
  }
  return null;
}

/// Grobe Viertel für den Feed-Kopf ("Jetzt bei dir in Maxvorstadt"):
/// Münchner Stadtbezirke mit kurzen, geläufigen Namen, Mittelpunkt ungefähr.
const _districts = <StartArea>[
  StartArea('Altstadt-Lehel', 48.1374, 11.5823, 0),
  StartArea('Isarvorstadt', 48.1290, 11.5640, 0),
  StartArea('Maxvorstadt', 48.1500, 11.5670, 0),
  StartArea('Schwabing', 48.1620, 11.5800, 0),
  StartArea('Haidhausen', 48.1290, 11.5960, 0),
  StartArea('Sendling', 48.1180, 11.5450, 0),
  StartArea('Westpark', 48.1180, 11.5180, 0),
  StartArea('Westend', 48.1360, 11.5370, 0),
  StartArea('Neuhausen', 48.1560, 11.5280, 0),
  StartArea('Nymphenburg', 48.1580, 11.5000, 0),
  StartArea('Moosach', 48.1800, 11.5100, 0),
  StartArea('Milbertshofen', 48.1880, 11.5650, 0),
  StartArea('Freimann', 48.1950, 11.6100, 0),
  StartArea('Bogenhausen', 48.1530, 11.6150, 0),
  StartArea('Berg am Laim', 48.1270, 11.6300, 0),
  StartArea('Trudering', 48.1200, 11.6700, 0),
  StartArea('Riem', 48.1330, 11.6950, 0),
  StartArea('Ramersdorf', 48.1120, 11.6180, 0),
  StartArea('Perlach', 48.0920, 11.6400, 0),
  StartArea('Giesing', 48.1080, 11.5850, 0),
  StartArea('Harlaching', 48.0900, 11.5700, 0),
  StartArea('Thalkirchen', 48.1000, 11.5450, 0),
  StartArea('Solln', 48.0750, 11.5200, 0),
  StartArea('Hadern', 48.1150, 11.4800, 0),
  StartArea('Laim', 48.1370, 11.5000, 0),
  StartArea('Pasing', 48.1480, 11.4600, 0),
  StartArea('Aubing', 48.1550, 11.4150, 0),
  StartArea('Allach', 48.1900, 11.4600, 0),
  StartArea('Feldmoching', 48.2150, 11.5400, 0),
];

/// Viertel, in dem der Nutzer gerade ist: nächster Bezirks-Mittelpunkt in
/// München, sonst die Stadt aus den Adressen der Spots ringsum.
String? districtAt(double? lat, double? lng, {Iterable<String> nearbyCities = const []}) {
  if (lat == null || lng == null) return null;
  if (distanceKm(lat, lng, 48.1374, 11.5755) < 14) {
    StartArea? best;
    var bestD = 99.0;
    for (final d in _districts) {
      final x = distanceKm(lat, lng, d.lat, d.lng);
      if (x < bestD) {
        bestD = x;
        best = d;
      }
    }
    if (best != null && bestD < 3) return best.name;
    return 'München';
  }
  final counts = <String, int>{};
  for (final c in nearbyCities) {
    // "80538 München" → "München"
    final name = c.replaceFirst(RegExp(r'^\d{4,5}\s+'), '').trim();
    if (name.isNotEmpty) counts[name] = (counts[name] ?? 0) + 1;
  }
  if (counts.isEmpty) return null;
  return (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
}

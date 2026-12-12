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

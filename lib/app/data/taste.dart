import 'models.dart';

/// Geschmack (Belal 16.12.): Lieblingsspots im Onboarding nach feinen Arten
/// statt grober Kategorien ("Museen" statt "Kultur", "Seen & Isar" statt
/// "Parks & Natur"), Essen erst nach Küche. Daraus folgen auch die Interessen,
/// nach denen Gruppen vorgeschlagen werden.
class TasteSection {
  const TasteSection(this.key, this.label, this.interests);
  final String key;
  final String label;
  final Set<String> interests;
}

const tasteSections = <TasteSection>[
  TasteSection('cafes', 'Cafés', {'Kaffee', 'Brunch'}),
  TasteSection('bars', 'Bars & Kneipen', {'Wein & Drinks'}),
  TasteSection('biergarten', 'Biergärten', {'Biergarten'}),
  TasteSection('clubs', 'Clubs & Live-Musik', {'Clubbing', 'Konzerte'}),
  TasteSection('museen', 'Museen & Galerien', {'Ausstellungen'}),
  TasteSection('theater', 'Theater & Konzerthäuser', {'Comedy & Open Mic', 'Konzerte'}),
  TasteSection('kino', 'Kinos', {'Kino'}),
  TasteSection('sehens', 'Sehenswürdigkeiten', {}),
  TasteSection('parks', 'Parks & Gärten', {'Picknick & Park'}),
  TasteSection('seen', 'Seen & Isar', {'Baden & Sauna'}),
  TasteSection('baeder', 'Schwimmbäder', {'Baden & Sauna'}),
  TasteSection('klettern', 'Klettern & Bouldern', {'Bouldern'}),
];

/// Küchen für den Abschnitt Essen: (Schlüssel, Name, Spot-Arten).
const cuisines = <(String, String, Set<String>)>[
  ('bayerisch', 'Bayerisch', {'german_restaurant', 'bavarian_restaurant'}),
  ('italienisch', 'Italienisch & Pizza', {'italian_restaurant', 'pizza_restaurant'}),
  ('asiatisch', 'Asiatisch', {'vietnamese_restaurant', 'japanese_restaurant', 'sushi_restaurant', 'thai_restaurant', 'chinese_restaurant', 'korean_restaurant', 'ramen_restaurant', 'asian_restaurant'}),
  ('indisch', 'Indisch', {'indian_restaurant'}),
  ('orientalisch', 'Griechisch & Orientalisch', {'greek_restaurant', 'turkish_restaurant', 'lebanese_restaurant', 'middle_eastern_restaurant'}),
  ('veggie', 'Vegetarisch & Vegan', {'vegetarian_restaurant', 'vegan_restaurant'}),
  ('burger', 'Burger & Mexikanisch', {'burger_restaurant', 'mexican_restaurant'}),
  ('franzoesisch', 'Französisch', {'french_restaurant'}),
];

/// Alle Spot-Arten, die das Onboarding abfragt.
final tasteKinds = <String>{
  'cafe', 'coffee_shop', 'bar', 'pub', 'cocktail_bar', 'wine_bar', 'beer_garden', 'night_club', 'jazz_club', 'live_music_venue',
  'museum', 'art_gallery', 'performing_arts_theater', 'concert_hall', 'opera_house', 'movie_theater', 'park', 'garden',
  'swimming_pool', 'climbing_gym',
  for (final c in cuisines) ...c.$3,
};

final _lake = RegExp(r'(see|weiher)$|^(flaucher|eisbachwelle)$', caseSensitive: false);
final _bavarian = RegExp(r'bayer|regional|deutsch', caseSensitive: false);
final _notMuseum = RegExp(r'auktion|auction', caseSensitive: false);

/// Abschnitt eines Spots: Schlüssel aus [tasteSections] oder "kueche:<Küche>".
/// [curatedSight] = kuratierte Sehenswürdigkeit (top_spots, Kultur).
String? tasteSectionOf(LoclSpot s, {bool curatedSight = false}) {
  final name = s.info?.name ?? '';
  final kind = s.info?.type;
  final label = s.info?.typeLabel ?? '';
  if (_lake.hasMatch(name.trim()) && (kind == null || kind == 'park')) return 'seen';
  switch (kind) {
    case 'cafe' || 'coffee_shop':
      return s.category == 'cafe' ? 'cafes' : null;
    case 'bar' || 'pub' || 'cocktail_bar' || 'wine_bar':
      return 'bars';
    case 'beer_garden':
      return 'biergarten';
    case 'night_club' || 'jazz_club' || 'live_music_venue':
      return 'clubs';
    case 'museum' || 'art_gallery':
      return _notMuseum.hasMatch(name) ? null : 'museen';
    case 'performing_arts_theater' || 'concert_hall' || 'opera_house':
      return 'theater';
    case 'movie_theater':
      return 'kino';
    case 'park' || 'garden':
      return 'parks';
    case 'swimming_pool':
      return 'baeder';
    case 'climbing_gym':
      return 'klettern';
    case 'tourist_attraction':
      return curatedSight ? 'sehens' : null;
    case 'restaurant':
      return _bavarian.hasMatch(label) ? 'kueche:bayerisch' : null;
  }
  for (final c in cuisines) {
    if (c.$3.contains(kind)) return 'kueche:${c.$1}';
  }
  return null;
}

/// Interessen hinter einem Abschnitt (für Gruppen-Vorschläge).
Set<String> tasteInterestsOf(String section) {
  if (section.startsWith('kueche:')) return const {'Essen gehen'};
  for (final t in tasteSections) {
    if (t.key == section) return t.interests;
  }
  return const {};
}

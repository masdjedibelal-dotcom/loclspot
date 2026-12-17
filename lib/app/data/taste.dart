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

/// Was zu einem Interesse aus dem Onboarding passt: Spot-Kategorien und
/// Wörter in Titel oder Beschreibung einer Liste (Belal 17.12.: die Listen
/// in "Mach gleich mit" sollen besser zu dem passen, was man gewählt hat).
const interestListHints = <String, (Set<String>, List<String>)>{
  'Laufen': ({'outdoor'}, ['lauf']),
  'Padel & Tennis': ({'sport'}, ['padel', 'tennis']),
  'Bouldern': ({'sport'}, ['boulder', 'kletter']),
  'Fitness': ({'sport'}, ['sport', 'fitness']),
  'Yoga': ({'sport'}, ['yoga']),
  'Ballsport': ({'sport'}, ['sport', 'fußball', 'volleyball']),
  'Radfahren': ({'outdoor'}, ['rad']),
  'Tanzen': ({'nightlife'}, ['tanz', 'salsa']),
  'Wandern': ({'outdoor'}, ['wander', 'berg']),
  'Baden & Sauna': ({'outdoor'}, ['see', 'baden', 'sauna', 'schwimm']),
  'Biergarten': ({'outdoor'}, ['biergarten']),
  'Picknick & Park': ({'outdoor'}, ['park', 'sonne', 'wiese', 'isar']),
  'Kaffee': ({'cafe'}, ['kaffee', 'café', 'kuchen']),
  'Brunch': ({'cafe'}, ['brunch', 'frühstück']),
  'Essen gehen': ({'food'}, ['essen', 'pizza', 'ramen', 'tapas', 'döner', 'vegan', 'teller']),
  'Wein & Drinks': ({'bar'}, ['wein', 'bars', 'drinks', 'rooftop']),
  'Clubbing': ({'nightlife'}, ['club', 'techno', 'party']),
  'Konzerte': ({'nightlife'}, ['konzert', 'musik', 'live']),
  'Pub-Quiz & Spieleabend': ({'bar'}, ['quiz', 'spiele', 'kneipe']),
  'Ausstellungen': ({'culture'}, ['museum', 'ausstellung', 'galerie', 'kunst']),
  'Kino': ({'culture'}, ['kino', 'film']),
  'Comedy & Open Mic': ({'culture'}, ['comedy', 'open mic']),
  'Töpfern & Workshops': ({'culture'}, ['kurs', 'workshop', 'töpfer']),
  'Flohmarkt & Vintage': ({'shopping'}, ['flohmarkt', 'vintage', 'markt']),
};

/// Wie gut eine Liste zu den gewählten [interests] und Lieblingsspots
/// [favs] passt. Eigene Lieblingsspots in der Liste zählen am meisten,
/// dann ein passendes Stichwort im Titel, dann der Anteil passender Orte.
double onboardingListFit(LoclList l, Set<String> interests, Set<String> favs, LoclSpot? Function(String id) spotOf) {
  final text = '${l.title} ${l.description ?? ''}'.toLowerCase();
  final cats = <String>{};
  var words = 0;
  for (final i in interests) {
    final h = interestListHints[i];
    if (h == null) continue;
    cats.addAll(h.$1);
    if (h.$2.any(text.contains)) words++;
  }
  final hits = l.spotIds.where(favs.contains).length;
  var known = 0, fit = 0;
  for (final id in l.spotIds) {
    final c = spotOf(id)?.category;
    if (c == null) continue;
    known++;
    if (cats.contains(c)) fit++;
  }
  final share = known == 0 ? 0.0 : fit / known;
  return hits * 3.0 + (words > 0 ? 4.0 + words : 0.0) + share * 3.0;
}

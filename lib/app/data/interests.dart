import 'models.dart';

/// Gemeinsame Interessen sind das Bindeglied zwischen Profil, Community,
/// Gesuch, Spot und Liste. Namen = Interessen-Auswahl im Profil.
const interestKeywords = <String, List<String>>{
  'Laufen': ['lauf', 'läuf', 'run', 'jogg'],
  'Padel & Tennis': ['tennis', 'padel', 'pickleball', 'squash', 'badminton'],
  'Bouldern': ['boulder', 'kletter'],
  'Fitness': ['fitness', 'gym', 'workout', 'crossfit', 'bootcamp'],
  'Yoga': ['yoga', 'pilates'],
  'Ballsport': ['fußball', 'fussball', 'kicken', 'volley', 'basketball', 'beachvolley', 'sport'],
  'Radfahren': ['rad', 'bike', 'fahrrad', 'gravel'],
  'Tanzen': ['tanz', 'salsa', 'bachata', 'swing'],
  'Wandern': ['wander', 'berg', 'hike', 'gipfel', 'natur'],
  'Baden & Sauna': ['bade', 'baden', 'see', 'schwimm', 'sauna', 'eisbad', 'isar'],
  'Biergarten': ['biergarten', 'bier'],
  'Picknick & Park': ['park', 'picknick', 'spazier', 'draußen'],
  'Kaffee': ['kaffee', 'coffee', 'café', 'cafe', 'espresso'],
  'Brunch': ['brunch', 'frühstück'],
  'Essen gehen': ['essen', 'food', 'dinner', 'restaurant', 'koch'],
  'Wein & Drinks': ['bar', 'wein', 'drinks', 'afterwork', 'cocktail', 'rooftop', 'ausgehen'],
  'Clubbing': ['club', 'techno', 'party', 'feiern', 'rave'],
  'Konzerte': ['konzert', 'gig', 'festival', 'musik', 'jazz', 'jam'],
  'Pub-Quiz & Spieleabend': ['quiz', 'brett', 'spieleabend', 'board', 'schach', 'karaoke'],
  'Ausstellungen': ['kunst', 'museum', 'ausstellung', 'galerie', 'foto'],
  'Kino': ['kino', 'film'],
  'Comedy & Open Mic': ['comedy', 'open mic', 'impro', 'kabarett', 'theater', 'lesung'],
  'Töpfern & Workshops': ['töpfer', 'workshop', 'keramik', 'malen', 'kurs', 'diy'],
  'Flohmarkt & Vintage': ['flohmarkt', 'vintage', 'markt'],
};

/// Alte Interessen-Namen (bis 14.12.) → neue. Leer = fällt weg.
const legacyInterests = <String, List<String>>{
  'Natur': ['Wandern', 'Picknick & Park'],
  'Drinks': ['Wein & Drinks'],
  'Rooftops': ['Wein & Drinks'],
  'Kultur': ['Ausstellungen'],
  'Fotografie': ['Ausstellungen'],
  'Sport': ['Ballsport'],
  'Tennis': ['Padel & Tennis'],
  'Musik': ['Konzerte'],
  'Flohmarkt': ['Flohmarkt & Vintage'],
  'Brettspiele': ['Pub-Quiz & Spieleabend'],
  'Neue Leute': [],
};

/// Übersetzt alte Namen, lässt neue stehen.
Set<String> normalizeInterests(Iterable<String> v) => {
      for (final i in v) ...(legacyInterests[i] ?? [i]),
    };

/// Gesuch-Aktivität → Interesse.
const _activityInterest = {
  'Tennis': 'Padel & Tennis', 'Padel': 'Padel & Tennis', 'Laufen': 'Laufen', 'Fitness': 'Fitness', 'Bouldern': 'Bouldern',
  'Fußball': 'Ballsport', 'Tanzen': 'Tanzen', 'Yoga': 'Yoga', 'Brettspiele': 'Pub-Quiz & Spieleabend', 'Ausgehen': 'Wein & Drinks', 'Kaffee': 'Kaffee',
};

/// Spot-Kategorie → Interessen.
const _categoryInterests = {
  'cafe': {'Kaffee', 'Brunch'},
  'bar': {'Wein & Drinks', 'Pub-Quiz & Spieleabend'},
  'nightlife': {'Clubbing', 'Tanzen', 'Konzerte'},
  'food': {'Essen gehen', 'Brunch'},
  'bakery': {'Kaffee', 'Brunch'},
  'outdoor': {'Picknick & Park', 'Wandern', 'Laufen', 'Baden & Sauna', 'Biergarten'},
  'culture': {'Ausstellungen', 'Kino', 'Comedy & Open Mic', 'Konzerte'},
  'sport': {'Bouldern', 'Fitness', 'Ballsport', 'Padel & Tennis', 'Yoga'},
};

Set<String> interestsInText(String text) {
  final t = text.toLowerCase();
  return {for (final e in interestKeywords.entries) if (e.value.any(t.contains)) e.key};
}

Set<String> groupInterests(LoclGroup g) => interestsInText('${g.name} ${g.about ?? ''}');

Set<String> meetupInterests(LoclMeetup m) => {
      if (_activityInterest[m.activity] case final i?) i,
      ...interestsInText('${m.activity ?? ''} ${m.note ?? ''}'),
    };

Set<String> spotInterests(LoclSpot s) => _categoryInterests[s.category] ?? const {};

Set<String> listInterests(LoclList l) => interestsInText('${l.title} ${l.description ?? ''}');

/// Passt ein Gesuch zu einer Community?
bool meetupFitsGroup(LoclMeetup m, LoclGroup g) => m.groupId == g.id || meetupInterests(m).intersection(groupInterests(g)).isNotEmpty;

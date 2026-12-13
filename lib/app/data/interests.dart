import 'models.dart';

/// Gemeinsame Interessen sind das Bindeglied zwischen Profil, Community,
/// Gesuch, Spot und Liste. Namen = Interessen-Auswahl im Profil.
const interestKeywords = <String, List<String>>{
  'Tennis': ['tennis', 'padel'],
  'Laufen': ['lauf', 'läuf', 'run', 'jogg'],
  'Fitness': ['fitness', 'gym', 'workout', 'crossfit'],
  'Yoga': ['yoga'],
  'Bouldern': ['boulder', 'kletter'],
  'Sport': ['sport', 'fußball', 'fussball', 'volley', 'basketball', 'schwimm', 'rad', 'bike'],
  'Tanzen': ['tanz', 'salsa', 'bachata', 'swing'],
  'Brettspiele': ['brett', 'spieleabend', 'board', 'schach', 'quiz'],
  'Kaffee': ['kaffee', 'coffee', 'café', 'cafe', 'espresso'],
  'Brunch': ['brunch', 'frühstück'],
  'Drinks': ['bar', 'bier', 'wein', 'drinks', 'afterwork', 'cocktail', 'party', 'club', 'techno', 'ausgehen'],
  'Essen gehen': ['essen', 'food', 'dinner', 'koch', 'restaurant'],
  'Kultur': ['kunst', 'museum', 'kino', 'film', 'theater', 'lesen', 'buch', 'kultur'],
  'Musik': ['musik', 'jazz', 'jam'],
  'Konzerte': ['konzert', 'gig', 'festival'],
  'Fotografie': ['foto'],
  'Natur': ['park', 'see', 'isar', 'wandern', 'natur', 'picknick', 'berg', 'draußen'],
  'Flohmarkt': ['flohmarkt', 'vintage'],
  'Neue Leute': ['neu in', 'kennenlernen', 'neue leute', 'expats'],
};

/// Gesuch-Aktivität → Interesse.
const _activityInterest = {
  'Tennis': 'Tennis', 'Padel': 'Tennis', 'Laufen': 'Laufen', 'Fitness': 'Fitness', 'Bouldern': 'Bouldern',
  'Fußball': 'Sport', 'Tanzen': 'Tanzen', 'Yoga': 'Yoga', 'Brettspiele': 'Brettspiele', 'Ausgehen': 'Drinks', 'Kaffee': 'Kaffee',
};

/// Spot-Kategorie → Interessen.
const _categoryInterests = {
  'cafe': {'Kaffee', 'Brunch'},
  'bar': {'Drinks'},
  'nightlife': {'Drinks', 'Tanzen', 'Musik'},
  'food': {'Essen gehen', 'Brunch'},
  'bakery': {'Kaffee', 'Brunch'},
  'outdoor': {'Natur', 'Laufen', 'Sport'},
  'culture': {'Kultur', 'Konzerte', 'Fotografie'},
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

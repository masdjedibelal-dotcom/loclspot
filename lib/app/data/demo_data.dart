import '../../design/locl_colors.dart';
import 'models.dart';

/// Beispieldaten für Freunde, Creators, Gruppen und Treffen.
/// Sie füllen die App, bis die Tabellen aus
/// `supabase/migrations/20261211_social.sql` eingespielt sind,
/// und dienen ohne Backend als Demo-Modus.
class DemoData {
  DemoData._();

  static const me = LoclPerson(id: 'me', name: 'Du', handle: 'du', color: LoclColors.butter);

  static const mia = LoclPerson(
      id: 'mia', name: 'Mia Kraus', handle: 'miaisst', color: LoclColors.blush,
      bio: 'Frühstück, Bäckereien und Kaffee in München. Jeden Samstag Frühstücksrunde.',
      followers: 1400, isCreator: true);
  static const jo = LoclPerson(
      id: 'jo', name: 'Jo Weber', handle: 'jo.oben', color: LoclColors.lavender,
      bio: 'Rooftops, Sonnenuntergänge und Bars mit Aussicht.', followers: 860, isCreator: true);
  static const lena = LoclPerson(id: 'lena', name: 'Lena', color: LoclColors.blush);
  static const tom = LoclPerson(id: 'tom', name: 'Tom', color: LoclColors.ice);
  static const sara = LoclPerson(id: 'sara', name: 'Sara', color: LoclColors.mintLight);
  static const jonas = LoclPerson(id: 'jonas', name: 'Jonas', color: LoclColors.mintLight);
  static const aylin = LoclPerson(id: 'aylin', name: 'Aylin', color: LoclColors.lavender);

  static const friends = [lena, tom, sara, jonas, aylin];
  static const creators = [mia, jo];

  static const spots = [
    LoclSpot(
      id: 'demo-frischhut', name: 'Café Frischhut', category: 'Café', area: 'Schwabing',
      mood: LoclMood.coffee, moodWord: 'Kaffee', distanceKm: 0.35, rating: 4.7,
      ratingCount: 1284, openText: 'Offen bis 18 Uhr', lat: 48.1590, lng: 11.5820, likes: 128,
      friendNotes: [
        FriendNote(friend: lena, quote: 'Bester Flat White im Viertel, morgens schön ruhig.', visits: 3),
        FriendNote(friend: tom),
      ],
    ),
    LoclSpot(
      id: 'demo-zephyr', name: 'Zephyr Bar', category: 'Bar', area: 'Glockenbach',
      mood: LoclMood.evening, moodWord: 'Drinks', distanceKm: 1.2, rating: 4.6,
      ratingCount: 912, openText: 'Ab 19 Uhr', lat: 48.1310, lng: 11.5740, likes: 96,
      friendNotes: [FriendNote(friend: sara, quote: 'Nimm den Drink mit Rosmarin.')],
    ),
    LoclSpot(
      id: 'demo-flohmarkt', name: 'Flohmarkt Theresienwiese', category: 'Markt', area: 'Ludwigsvorstadt',
      mood: LoclMood.nature, moodWord: 'Flohmarkt', distanceKm: 2.0, rating: 4.4,
      ratingCount: 3120, openText: 'Sa 6–16 Uhr', lat: 48.1351, lng: 11.5498, likes: 240,
      friendNotes: [FriendNote(friend: tom), FriendNote(friend: jonas), FriendNote(friend: aylin)],
    ),
    LoclSpot(
      id: 'demo-elisabeth', name: 'Brotzeit am Elisabethmarkt', category: 'Markt', area: 'Schwabing',
      mood: LoclMood.nature, moodWord: 'Markt', distanceKm: 0.8, rating: 4.5, ratingCount: 640,
      openText: 'Samstags vor 10 kommen', lat: 48.1580, lng: 11.5730, likes: 54,
    ),
    LoclSpot(
      id: 'demo-kueche-nord', name: 'Kleine Küche Nord', category: 'Restaurant', area: 'Schwabing',
      mood: LoclMood.food, moodWord: 'Brunch', distanceKm: 0.6, rating: 4.6, ratingCount: 455,
      openText: 'Offen bis 15 Uhr', lat: 48.1620, lng: 11.5860, likes: 77,
    ),
    LoclSpot(
      id: 'demo-monopteros', name: 'Englischer Garten, Monopteros', category: 'Park', area: 'Altstadt-Lehel',
      mood: LoclMood.nature, moodWord: 'Natur', distanceKm: 1.1, rating: 4.8, ratingCount: 21000,
      openText: 'Immer offen', lat: 48.1500, lng: 11.5920, likes: 310,
      friendNotes: [FriendNote(friend: aylin, quote: 'Zum Sonnenuntergang hoch!')],
    ),
    LoclSpot(
      id: 'demo-isar', name: 'Isar-Ufer Reichenbachbrücke', category: 'Laufstrecke', area: 'Au',
      mood: LoclMood.sport, moodWord: 'Laufen', distanceKm: 2.4, rating: 4.7, ratingCount: 2300,
      openText: 'Immer offen', lat: 48.1290, lng: 11.5790, likes: 88,
    ),
  ];

  static const lists = [
    LoclList(
      id: 'demo-fruehstueck', title: 'Frühstück in Schwabing', owner: mia, color: LoclColors.sun,
      spotIds: ['demo-frischhut', 'demo-elisabeth', 'demo-kueche-nord'],
      notes: {
        'demo-frischhut': 'Flat White und Croissant',
        'demo-elisabeth': 'Samstags vor 10 kommen',
        'demo-kueche-nord': 'Shakshuka probieren',
      },
      groupId: 'g-fruehstueck',
    ),
    LoclList(
      id: 'demo-rooftops', title: 'Rooftops im Sommer', owner: jo, color: LoclColors.hotPink,
      spotIds: ['demo-zephyr', 'demo-monopteros'],
    ),
    LoclList(
      id: 'demo-laptop', title: 'Laptop-Cafés', owner: me, color: LoclColors.mint,
      spotIds: ['demo-frischhut'], mine: true,
    ),
    LoclList(
      id: 'demo-isar', title: 'Laufen an der Isar', owner: me, color: LoclColors.sky,
      spotIds: ['demo-isar', 'demo-monopteros'], mine: true, groupId: 'g-isar',
    ),
  ];

  static const groups = [
    LoclGroup(id: 'g-fruehstueck', name: 'Frühstück in Schwabing', color: LoclColors.sun,
        memberCount: 214, about: 'Jeden Samstag Frühstücksrunde mit Mia', listId: 'demo-fruehstueck'),
    LoclGroup(id: 'g-isar', name: 'Isar-Lauf', color: LoclColors.sky,
        memberCount: 88, about: 'Do, 19 Uhr gemeinsamer Lauf', listId: 'demo-isar'),
    LoclGroup(id: 'g-neu', name: 'Neu in München 30+', color: LoclColors.hotPink,
        memberCount: 1100, about: 'Stammtisch jeden Mittwoch'),
    LoclGroup(id: 'g-kaffee', name: 'Kaffee-Nerds', color: LoclColors.sun,
        memberCount: 340, about: 'Röstereien testen'),
    LoclGroup(id: 'g-brettspiele', name: 'Brettspiele', color: LoclColors.mint,
        memberCount: 156, about: 'Spieleabend alle zwei Wochen'),
  ];

  static const myGroupIds = ['g-fruehstueck', 'g-isar', 'g-brettspiele'];

  static List<LoclMeetup> meetups(DateTime now) {
    final saturday = DateTime(now.year, now.month, now.day)
        .add(Duration(days: (DateTime.saturday - now.weekday) % 7 == 0 ? 7 : (DateTime.saturday - now.weekday) % 7))
        .add(const Duration(hours: 10));
    final thursday = DateTime(now.year, now.month, now.day)
        .add(Duration(days: (DateTime.thursday - now.weekday) % 7 == 0 ? 7 : (DateTime.thursday - now.weekday) % 7))
        .add(const Duration(hours: 19));
    return [
      LoclMeetup(
        id: 'm-fruehstueck', title: 'Frühstücksrunde', groupId: 'g-fruehstueck', start: saturday,
        spotId: 'demo-frischhut', note: 'Großer Tisch reserviert',
        attendees: const [mia, lena, tom, jonas, aylin, sara, jo, LoclPerson(id: 'x1', name: 'Kim', color: LoclColors.ice), LoclPerson(id: 'x2', name: 'Ben', color: LoclColors.butter)],
        messages: const [
          ChatMessage(author: mia, text: 'Ich reserviere den großen Tisch hinten.'),
          ChatMessage(author: lena, text: 'Ich bring meinen Kollegen mit, ok?'),
          ChatMessage(author: mia, text: 'Klar, je mehr desto besser!'),
        ],
      ),
      LoclMeetup(
        id: 'm-isar', title: 'Abendlauf 7 km', groupId: 'g-isar', start: thursday,
        spotId: 'demo-isar', note: 'Treffpunkt an der Brücke',
        attendees: const [tom, aylin, jonas],
        messages: const [ChatMessage(author: tom, text: 'Gemütliches Tempo, alle willkommen.')],
      ),
    ];
  }

  static const interests = [
    ('Kaffee', LoclColors.sun), ('Brunch', LoclColors.hotPink), ('Bars', LoclColors.violet),
    ('Natur', LoclColors.mint), ('Sport', LoclColors.sky), ('Kunst', LoclColors.sun),
    ('Märkte', LoclColors.mint), ('Live-Musik', LoclColors.violet),
    ('Essen gehen', LoclColors.hotPink), ('Neue Leute', LoclColors.sky),
  ];
}

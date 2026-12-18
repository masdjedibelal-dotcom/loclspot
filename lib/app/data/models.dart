import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import '../../design/locl_colors.dart';
import 'interests.dart' show normalizeInterests;
import 'osm_hours.dart';

/// Farben für Avatare ohne Bild, fest pro Person.
List<Color> get _avatarColors => [
  LoclColors.blush, LoclColors.butter, LoclColors.ice, LoclColors.mintLight, LoclColors.lavender,
];
Color avatarColorFor(String id) => _avatarColors[id.hashCode.abs() % _avatarColors.length];

const _coverColors = [
  LoclColors.sun, LoclColors.violet, LoclColors.mint, LoclColors.sky, LoclColors.hotPink,
];
Color coverColorFor(String id) => _coverColors[id.hashCode.abs() % _coverColors.length];

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
double? _d(dynamic v) => v == null ? null : (v as num).toDouble();

/// Ein Nutzerprofil.
class LoclPerson {
  const LoclPerson({
    required this.id,
    required this.name,
    this.username,
    this.avatarUrl,
    this.bio,
    this.isCreator = false,
    this.isDemo = false,
    this.followers = 0,
    this.interests = const [],
    this.figure = 0,
  });

  /// Figur auf der Karte (Farbe des Shirts, 0–7), Kopf = Profilbild.
  final int figure;

  /// Interessen (Onboarding/Profil), z. B. "Tennis", "Kaffee".
  final List<String> interests;

  final String id;
  final String name;
  final String? username;
  final String? avatarUrl;
  final String? bio;
  final bool isCreator;
  /// Test-Profil (Demo-Bot), in der App mit "Demo" gekennzeichnet.
  /// dale-Redaktionsteam (früher Demo-Bots): Profile der dale-Redaktion, keine Privatpersonen.
  final bool isDemo;
  final int followers;

  Color get color => avatarColorFor(id);
  String get displayName => name.trim().isNotEmpty ? name.trim() : (username ?? 'Jemand');
  /// dale-Team-Profile (is_demo) immer mit vollem Namen "Lena von dale", damit sie überall erkennbar sind.
  String get firstName => isDemo ? displayName : displayName.split(' ').first;
  String get initials => displayName.characters.first.toUpperCase();
  String get handle => username == null ? '' : '@$username';
  /// Häkchen "Echtes Profil" (Go-live-Liste Punkt 6): Foto, Nutzername und
  /// mind. 3 Interessen. Ehrlich benannt, keine Ausweis-Prüfung.
  bool get complete => (avatarUrl?.isNotEmpty ?? false) && (username?.isNotEmpty ?? false) && interests.length >= 3;

  factory LoclPerson.fromJson(Map<String, dynamic> j) => LoclPerson(
        id: '${j['id']}',
        name: '${j['display_name'] ?? ''}',
        username: j['username'] as String?,
        avatarUrl: j['avatar_url'] as String?,
        bio: j['bio'] as String?,
        isCreator: j['is_creator'] == true,
        isDemo: j['is_demo'] == true,
        interests: normalizeInterests([for (final i in (j['interests'] as List? ?? const [])) '$i']).toList(),
        figure: (j['figure'] as num?)?.toInt() ?? 0,
      );
}

/// Live-Daten von Google zu einem Ort. Werden nie gespeichert.
class PlaceInfo {
  const PlaceInfo({
    required this.name,
    this.type,
    this.typeLabel,
    this.shortAddress,
    this.address,
    this.rating,
    this.ratingCount,
    this.hours = const [],
    this.mapsUri,
    this.website,
    this.phone,
    this.phoneLabel,
    this.reservable,
    this.summary,
    this.photos = const [],
    this.lat,
    this.lng,
    this.closed = false,
    DateTime? closesAt,
    DateTime? opensAt,
    bool hoursKnown = false,
    this.fetchedAt,
    bool? openNow,
    this.osmHours,
    this.fromOsm = false,
  })  : _closesAt = closesAt,
        _opensAt = opensAt,
        _hoursKnown = hoursKnown,
        _openNow = openNow;

  final String name;

  /// Aus OpenStreetMap (spots.name usw.), nicht von Google (seit 15.12.).
  final bool fromOsm;

  /// Öffnungszeiten aus OSM: offen/zu wird bei jedem Abruf neu berechnet.
  final OsmHours? osmHours;

  /// Nächste Schließ- und Öffnungszeit laut Google oder OSM (Belal 14.12.:
  /// um 22 Uhr kein Museum). Absolut, bleiben also auch bei längerer Sitzung richtig.
  DateTime? get closesAt => osmHours != null ? osmHours!.at(DateTime.now()).closesAt : _closesAt;
  DateTime? get opensAt => osmHours != null ? osmHours!.at(DateTime.now()).opensAt : _opensAt;
  bool? get openNow => osmHours != null ? osmHours!.at(DateTime.now()).open : _openNow;
  final DateTime? _closesAt;
  final DateTime? _opensAt;
  final bool? _openNow;

  /// Öffnungszeiten bekannt (sonst gilt eine Faustregel).
  bool get hoursKnown => osmHours != null || _hoursKnown;
  final bool _hoursKnown;

  /// Wann die Antwort kam (für openNow ohne Zeiten).
  final DateTime? fetchedAt;

  /// Laut Google dauerhaft geschlossen: nie anzeigen (Belal 13.12.).
  final bool closed;
  /// Googles Haupttyp (z. B. "night_club", "sports_club").
  final String? type;
  final String? typeLabel;
  final String? shortAddress;
  final String? address;
  /// Bei Google-Orten die Google-Bewertung, bei OSM-Orten eine eigene
  /// Schätzung aus "fame" (beides nur fürs Ranking, nie angezeigt).
  final double? rating;
  final int? ratingCount;
  final List<String> hours;
  final String? mapsUri;
  final String? website;
  final String? phone;
  final String? phoneLabel;
  final bool? reservable;
  final String? summary;
  final List<PlacePhoto> photos;
  final double? lat;
  final double? lng;

  bool get isFull => address != null || rating != null || photos.isNotEmpty || hours.isNotEmpty;

  /// Stadtteil oder Stadt aus der Kurzadresse ("Wilhelmstraße 43, München" → "München").
  String get area {
    final parts = (shortAddress ?? '').split(',');
    return parts.length > 1 ? parts.last.trim() : '';
  }

  factory PlaceInfo.fromJson(Map<String, dynamic> j) => PlaceInfo(
        name: '${j['name'] ?? 'Unbekannter Ort'}',
        type: j['type'] as String?,
        typeLabel: germanTypeLabel(j['typeLabel'] as String?),
        shortAddress: j['shortAddress'] as String?,
        address: j['address'] as String?,
        rating: _d(j['rating']),
        ratingCount: (j['ratingCount'] as num?)?.toInt(),
        openNow: j['openNow'] as bool?,
        hours: [for (final h in (j['hours'] as List? ?? const [])) '$h'],
        mapsUri: j['mapsUri'] as String?,
        website: j['website'] as String?,
        phone: j['phone'] as String?,
        phoneLabel: j['phoneLabel'] as String?,
        reservable: j['reservable'] as bool?,
        summary: j['summary'] as String?,
        photos: [
          for (final p in (j['photos'] as List? ?? const []))
            if (p is Map && p['url'] != null)
              PlacePhoto(url: '${p['url']}', by: p['by'] as String?, byUri: p['byUri'] as String?),
        ],
        lat: _d(j['lat']),
        lng: _d(j['lng']),
        closed: j['closed'] == true,
        closesAt: DateTime.tryParse('${j['closesAt'] ?? ''}'),
        opensAt: DateTime.tryParse('${j['opensAt'] ?? ''}'),
        hoursKnown: j['openNow'] != null && j.containsKey('closesAt'),
        fetchedAt: DateTime.now(),
      );
}

/// Spot-Infos aus unserer Datenbank (OpenStreetMap-Daten, Belal 15.12.).
/// [fame] 0-3 ist unsere eigene Schätzung, wie bekannt ein Ort ist
/// (Wikipedia-Eintrag, Website, Öffnungszeiten); sie ersetzt die
/// Google-Sterne im Ranking. Ketten bekommen die niedrigste Stufe.
PlaceInfo? osmPlaceInfo(Map<String, dynamic> j) {
  final name = j['name'] as String?;
  if (name == null || name.isEmpty) return null;
  final fame = (j['fame'] as num?)?.toInt() ?? 0;
  final chain = j['chain'] == true;
  final (r, v) = chain
      ? (3.9, 100)
      : switch (fame) {
          3 => (4.6, 5000),
          2 => (4.5, 800),
          1 => (4.4, 300),
          _ => (4.2, 120),
        };
  final street = j['address'] as String?;
  final district = j['district'] as String?;
  final area = (district != null && district.isNotEmpty) ? district : 'München';
  final raw = j['opening_hours'] as String?;
  return PlaceInfo(
    name: name,
    type: j['kind'] as String?,
    typeLabel: j['kind_label'] as String?,
    shortAddress: street == null ? area : '$street, $area',
    address: street == null ? null : '$street, München',
    website: j['website'] as String?,
    rating: r,
    ratingCount: v,
    lat: _d(j['lat']),
    lng: _d(j['lng']),
    osmHours: OsmHours.parse(raw),
    fetchedAt: DateTime.now(),
    fromOsm: true,
  );
}

class PlacePhoto {
  const PlacePhoto({required this.url, this.by, this.byUri});
  final String url;
  final String? by;
  final String? byUri;
}

/// Ein echter Ort. Wir speichern nur die Google-ID und Koordinaten,
/// Name und Details kommen live als [info].
/// Googles Haupttyp → dale-Kategorie. null: passt in keine Kategorie
/// (z. B. Sportverein, Supermarkt), dann erscheint der Ort in keinem Filter.
String? categoryForType(String t) {
  const map = {
    'cafe': 'cafe', 'coffee_shop': 'cafe', 'bakery': 'cafe', 'brunch_restaurant': 'cafe', 'breakfast_restaurant': 'cafe',
    'tea_house': 'cafe', 'cafeteria': 'cafe', 'dessert_shop': 'cafe', 'ice_cream_shop': 'cafe', 'confectionery': 'cafe',
    'bar': 'bar', 'wine_bar': 'bar', 'pub': 'bar', 'cocktail_bar': 'bar', 'lounge_bar': 'bar', 'irish_pub': 'bar',
    'sports_bar': 'bar', 'hookah_bar': 'bar', 'brewpub': 'bar', 'bar_and_grill': 'bar',
    'beer_garden': 'outdoor', 'park': 'outdoor', 'beach': 'outdoor', 'hiking_area': 'outdoor', 'garden': 'outdoor',
    'botanical_garden': 'outdoor', 'national_park': 'outdoor', 'state_park': 'outdoor', 'lake': 'outdoor',
    'dog_park': 'outdoor', 'picnic_ground': 'outdoor', 'plaza': 'outdoor', 'observation_deck': 'outdoor',
    'museum': 'culture', 'art_gallery': 'culture', 'art_museum': 'culture', 'history_museum': 'culture',
    'movie_theater': 'culture', 'performing_arts_theater': 'culture', 'opera_house': 'culture', 'cultural_center': 'culture',
    'comedy_club': 'culture', 'concert_hall': 'culture', 'philharmonic_hall': 'culture', 'amphitheatre': 'culture',
    'auditorium': 'culture', 'planetarium': 'culture', 'aquarium': 'culture', 'art_studio': 'culture',
    'night_club': 'nightlife', 'live_music_venue': 'nightlife', 'dance_hall': 'nightlife',
    'karaoke': 'nightlife', 'jazz_club': 'nightlife',
    // Erlebnisse zum Selbermachen (Belal 13.12.: "coole Sachen, die man machen kann").
    'escape_room': 'sport', 'amusement_center': 'sport', 'video_arcade': 'sport', 'miniature_golf_course': 'sport',
    'adventure_sports_center': 'sport', 'go_karting_venue': 'sport', 'paintball_center': 'sport', 'trampoline_park': 'sport',
    'spa': 'outdoor', 'sauna': 'outdoor', 'public_bath': 'outdoor', 'wellness_center': 'outdoor',
    // Sehenswürdigkeiten zählen zu Kultur.
    'tourist_attraction': 'culture', 'historical_landmark': 'culture', 'historical_place': 'culture', 'monument': 'culture',
    'church': 'culture', 'castle': 'culture', 'sculpture': 'culture', 'library': 'culture',
    // Sport: selbst aktiv werden.
    'gym': 'sport', 'fitness_center': 'sport', 'sports_complex': 'sport', 'sports_club': 'sport', 'sports_activity_location': 'sport',
    'tennis_court': 'sport', 'swimming_pool': 'sport', 'bowling_alley': 'sport', 'ice_skating_rink': 'sport', 'golf_course': 'sport',
    'yoga_studio': 'sport', 'climbing_gym': 'sport', 'athletic_field': 'sport', 'playground': 'outdoor', 'skateboard_park': 'sport',
    'marina': 'outdoor', 'zoo': 'outdoor', 'amusement_park': 'outdoor',
  };
  final c = map[t];
  if (c != null) return c;
  if (t.contains('restaurant') || t == 'food_court' || t == 'diner' || t == 'meal_takeaway' || t == 'pizza_delivery') return 'food';
  return null;
}

/// Qualität 0–10 aus Google-Bewertung und Anzahl der Stimmen (nur intern,
/// nie angezeigt). Umbau 13.12.: Bekanntheit zählt nur noch wenig (max. 2
/// Punkte, voll ab 2.000 Stimmen), damit Ketten mit 8.000 Bewertungen nicht
/// vor dem guten Café mit 300 landen. Bayes-Vorlauf 500 Stimmen.
double spotQuality(LoclSpot s) {
  final r = s.info?.rating;
  final v = s.info?.ratingCount ?? 0;
  if (r == null || v == 0) return 1.5;
  const m = 500.0, c = 4.2;
  final bayes = (v * r + m * c) / (v + m);
  final stars = ((bayes - 3.9) / 0.9).clamp(0.0, 1.0) * 6;
  final fame = (math.log(v + 1) / math.log(2001)).clamp(0.0, 1.0) * 2;
  return stars + fame;
}

/// Rang für Top-Listen (Belal 13.12.): Anzahl der Bewertungen zuerst
/// (voll ab 5.000), dann Sterne; unter 4,2 Sternen deutlich abgewertet.
/// Ketten und Fast Food sind vorher schon raus.
double topScore(LoclSpot s) {
  final r = s.info?.rating;
  final v = s.info?.ratingCount ?? 0;
  if (r == null || v == 0) return 0;
  final count = (math.log(v + 1) / math.log(5001)).clamp(0.0, 1.0) * 6;
  final stars = ((r - 4.0) / 0.9).clamp(0.0, 1.0) * 4;
  return count + stars - (r < 4.2 ? 3 : 0);
}

/// Wie lohnend ein Ort als Ziel ist, wenn gerade wenig los ist (Belal
/// 14.12.: dann die besten Spots der Gegend, nicht irgendwelche).
/// Sterne mal Bewertungsanzahl: Bayes-Sterne (wenige Stimmen zählen wenig)
/// mal log10(Stimmen). 4,7 bei 3.000 Stimmen ≈ 7, 4,7 bei 30 ≈ 1,
/// 4,1 bei 3.000 ≈ 2. Dazu: Ziel-Arten (Bar, Café, Biergarten, Bühne,
/// Museum …) vorne, normale Restaurants etwas hinten; unter 4,0 deutlich ab.
double destinationScore(LoclSpot s) {
  final r = s.info?.rating;
  final v = s.info?.ratingCount ?? 0;
  if (r == null || v < 10) return 0;
  const m = 150.0, c = 4.0;
  final bayes = (v * r + m * c) / (v + m);
  final stars = ((bayes - 3.9) / 0.9).clamp(0.0, 1.0);
  final reviews = math.log(v + 1) / math.ln10; // 100 → 2, 1.000 → 3, 10.000 → 4
  final t = s.info?.type ?? '';
  final kind = LoclSpot._doTypes.contains(t) || LoclSpot._goTypes.contains(t)
      ? 2.0
      : switch (s.category) {
          'bar' || 'cafe' || 'culture' || 'nightlife' || 'sport' => 1.0,
          'food' => -1.0,
          _ => 0.0,
        };
  return stars * reviews * 2.5 + kind - (r < 4.0 ? 4 : 0);
}

/// Google-Typen, die nie in Feed, Karte oder Listen stehen (Belal 13.12.:
/// "kein 0815"). Über die Suche bleiben sie auffindbar.
const junkTypes = {
  'fast_food_restaurant', 'meal_takeaway', 'meal_delivery', 'hamburger_restaurant_chain', 'gas_station', 'supermarket',
  'grocery_store', 'convenience_store', 'discount_store', 'department_store', 'shopping_mall', 'drugstore', 'pharmacy',
  'liquor_store', 'food_store', 'kiosk', 'atm', 'bank', 'parking', 'car_wash',
  // Belal 15.12.: keine Unterkünfte, Heime, Praxen, Ämter.
  'lodging', 'hotel', 'hostel', 'motel', 'guest_house', 'bed_and_breakfast', 'extended_stay_hotel', 'inn', 'resort_hotel',
  'apartment_building', 'apartment_complex', 'condominium_complex', 'housing_complex', 'dormitory', 'homeless_shelter',
  'social_services_organization', 'hospital', 'doctor', 'dentist', 'medical_clinic', 'medical_center', 'physiotherapist',
  'police', 'local_government_office', 'city_hall', 'courthouse', 'post_office', 'insurance_agency', 'real_estate_agency',
  'lawyer', 'storage', 'funeral_home', 'cemetery',
};

/// Google-Typbezeichnungen (deutsch), die nie auftauchen sollen, auch wenn
/// der Typ selbst unbekannt ist (z. B. "Unterkunftsheim für Männer").
final junkLabels = RegExp(
    r'unterkunft|obdach|wohnheim|\bheim\b|heim für|pflege|senioren|\bhotel\b|\bhostel\b|pension\b|ferienwohnung|apartment|wohnanlage|'
    r'sozial|beratung|praxis|arzt|ärzt|klinik|krankenhaus|behörde|\bamt\b|polizei|versicherung|immobilien|anwalt|bestattung|friedhof',
    caseSensitive: false);

/// Bekannte Ketten (Name beginnt damit oder enthält es als Wort).
final chainNames = RegExp(
    r"\b(mc ?donald'?s|burger king|kfc|subway|starbucks|vapiano|l'?osteria|hans im gl(ü|ue)ck|dean ?(&|and|und) ?david|backwerk|ditsch|"
    r"le crobag|kamps|wienerwald|nordsee|pizza hut|domino'?s|five guys|tim hortons|coffee fellows|espresso house|balzac coffee|"
    r"san francisco coffee|bagel brothers|yormas|caf(é|e) del sol|block house|maredo|peter pane|vapiano|losteria|cinnabon|dunkin|"
    r"burgerme|smash ?burger|immergr(ü|ue)n|frittenwerk|poke house|sushi circle|sausalitos|enchilada|alex brasserie|"
    r"m(ü|ue)ller brot|hofpfisterei|z(ö|oe)ttl|aldi|lidl|rewe|edeka|penny|netto|denns|alnatura|dm-drogerie|rossmann)\b",
    caseSensitive: false);

class LoclSpot {
  LoclSpot({
    required this.id,
    required this.placeId,
    required String category,
    this.lat,
    this.lng,
    this.info,
    this.distanceKm,
    this.hidden = false,
    this.photo,
  }) : storedCategory = category;

  /// Eigenes Titelbild (frei lizenziert, bei uns gespeichert). Hat ein Ort
  /// eines, fragt die App für ihn kein Google-Foto mehr ab.
  SpotPhoto? photo;

  /// In der Datenbank ausgeblendet (spots.hidden).
  final bool hidden;

  /// Von Hand gewählter Münchner Top Spot (Tabelle top_spots, Belal 15.12.):
  /// Rang innerhalb seiner Kategorie (1 = bester) und die Kategorie, unter der
  /// er läuft. Nur Übergang, bis dale aus Leuten und Aktivitäten selbst rankt.
  int? topRank;
  String? topCategory;
  bool get isTop => topRank != null;

  /// Kette, Fast Food, Supermarkt & Co.: nie in Feed, Karte, Listen.
  bool get isJunk {
    if (hidden || info?.closed == true) return true;
    final t = info?.type ?? '';
    if (junkTypes.contains(t)) return true;
    // Belal 15.12.: "Unterkunftsheim für Männer" stand in "Gerade offen und
    // gut". Unterkünfte, Heime, Soziales, Praxen, Ämter nie zeigen.
    if (junkLabels.hasMatch(info?.typeLabel ?? '')) return true;
    return chainNames.hasMatch(info?.name ?? '');
  }

  final String id;
  final String placeId;
  /// Kategorie aus der Datenbank. Beim Import kam sie teils aus dem
  /// Suchbegriff ("Club München" fand auch Sportvereine), daher gilt
  /// Googles Haupttyp, sobald er bekannt ist.
  final String storedCategory;
  /// Erotik/Rotlicht (Strip-Club, Bordell, Sexshop …): wird in der App nie gezeigt.
  bool get isBlocked {
    final t = info?.type ?? '';
    if (t.startsWith('adult_') || t == 'sex_shop' || t == 'brothel') return true;
    final text = '${info?.name ?? ''} ${info?.typeLabel ?? ''}';
    return _blockedWords.hasMatch(text);
  }

  static final _stageWords = RegExp(r'comedy|kabarett|cabaret|theater|theatre|kleinkunst|improtheater|varieté|variete|lach', caseSensitive: false);

  static final _blockedWords = RegExp(
      r'strip\s*(club|bar|tease)|stripclub|table\s*dance|tabledance|bordell|laufhaus|eros\s*center|erotik|erotic|sexshop|sex\s*shop|sex\s*kino|'
      r'swinger|peep\s*show|rotlicht|escort|gentlemen.?s\s*club|nachtclub\s+&?\s*bar\s+girls|\bfkk\b|massage\s*salon\s*thai\s*erotik|\bbdsm\b|go[- ]?go',
      caseSensitive: false);

  String get category {
    if (isBlocked) return 'blocked';
    if (topCategory != null) return topCategory!;
    // Comedy, Kabarett, Theater sind Kultur, auch wenn Google "Club" sagt (Belal 13.12.).
    if (info != null && _stageWords.hasMatch(info!.name)) return 'culture';
    final t = info?.type;
    if (t == null || t.isEmpty) return storedCategory;
    return categoryForType(t) ?? 'other';
  }
  final double? lat;
  final double? lng;
  PlaceInfo? info;
  double? distanceKm;

  String get name => info == null ? '…' : niceSpotName(info!.name);
  bool get hasName => info != null;

  LoclMood get mood => switch (category) {
        'cafe' => LoclMood.coffee,
        'bar' || 'nightlife' => LoclMood.evening,
        'outdoor' => LoclMood.nature,
        'culture' => LoclMood.sport,
        'sport' => LoclMood.nature,
        _ => LoclMood.food,
      };

  String get moodWord => switch (category) {
        'cafe' => 'Kaffee',
        'bar' => 'Drinks',
        'nightlife' => 'Nacht',
        'outdoor' => 'Natur',
        'culture' => 'Kunst',
        'food' => 'Essen',
        'sport' => 'Sport',
        _ => 'Spot',
      };

  /// Große Veranstaltungsorte (Arena, Stadion, Messe, Eventhalle): wirken wie
  /// Events und stehen nicht als Spot auf Home. Kino, Theater, Comedy und
  /// Konzertsaal zählen seit 13.12. als Kultur-Spot (Belal: Dinge zum Machen).
  bool get isVenue => !isTop && RegExp(r'Veranstaltung|Event|Halle|Arena|Stadion|Messe|Kongress', caseSensitive: false)
      .hasMatch(info?.typeLabel ?? '');

  /// Wie gut passt der Ort als "Da kann man was machen" (Belal 13.12.)?
  /// Erlebnisse (Bühne, Kino, Bouldern, Biergarten …) vorne, reine
  /// Anschau-Orte (Kirche, Denkmal, Bibliothek, Bäckerei) hinten. Dazu die
  /// Uhrzeit: abends Bühne/Bar/Club, tagsüber Café/Draußen/Museum.
  double doFit(int hour) {
    final t = info?.type ?? '';
    final c = category;
    var f = 0.0;
    if (_doTypes.contains(t) || (info != null && _stageWords.hasMatch(info!.name))) f += 1.5;
    if (_lookTypes.contains(t)) f -= 2.5;
    final evening = hour >= 18 || hour < 3;
    final late = hour >= 22 || hour < 5;
    final stage = const {'comedy_club', 'performing_arts_theater', 'movie_theater', 'opera_house', 'concert_hall', 'live_music_venue', 'jazz_club'}.contains(t) ||
        (info != null && _stageWords.hasMatch(info!.name));
    if (late) {
      if (c == 'bar' || c == 'nightlife') f += 2;
      if (c == 'cafe' || c == 'outdoor' || (c == 'culture' && !stage)) f -= 2;
    } else if (evening) {
      if (c == 'bar' || c == 'nightlife' || c == 'food' || stage) f += 1.5;
      if (c == 'cafe' || (c == 'culture' && !stage)) f -= 1;
    } else {
      if (c == 'cafe' || c == 'outdoor' || c == 'sport' || c == 'culture') f += 1.5;
      if (c == 'nightlife') f -= 2;
    }
    return f;
  }

  static const _doTypes = {
    'comedy_club', 'performing_arts_theater', 'movie_theater', 'opera_house', 'concert_hall', 'live_music_venue', 'jazz_club',
    'karaoke', 'bowling_alley', 'climbing_gym', 'escape_room', 'amusement_center', 'video_arcade', 'miniature_golf_course',
    'beer_garden', 'cocktail_bar', 'wine_bar', 'observation_deck', 'ice_skating_rink', 'swimming_pool', 'spa', 'sauna',
    'public_bath', 'planetarium', 'aquarium', 'zoo', 'botanical_garden', 'art_gallery', 'cultural_center', 'dance_hall',
    'night_club', 'brunch_restaurant', 'coffee_shop', 'lake', 'beach', 'hiking_area', 'adventure_sports_center',
    'go_karting_venue', 'trampoline_park', 'yoga_studio',
  };
  /// Belal 14.12.: Orte, die erst durch Leben interessant werden (Park, Platz,
  /// Kirche, Spielplatz …). Ohne Leute oder Aktivität tauchen sie weder als
  /// Füller im Home noch als ruhiger Punkt auf der Karte auf. Orte, zu denen
  /// man auch leer hingehen kann (Café, Bar, Boulderhalle, Biergarten, See),
  /// dürfen das.
  bool get needsLife {
    final t = info?.type ?? '';
    if (_lookTypes.contains(t)) return true;
    if (category == 'other') return true;
    if (category == 'outdoor') return !_goTypes.contains(t);
    return false;
  }

  static const _goTypes = {'beer_garden', 'lake', 'beach', 'hiking_area', 'zoo', 'botanical_garden', 'swimming_pool', 'observation_deck', 'ice_skating_rink'};

  static const _lookTypes = {
    'church', 'monument', 'sculpture', 'library', 'historical_landmark', 'historical_place', 'cultural_landmark', 'plaza',
    'playground', 'dog_park', 'bakery', 'cafeteria', 'confectionery', 'food_court', 'tourist_attraction', 'athletic_field',
    'sports_club', 'gym', 'fitness_center',
  };

  // Belal 18.12.: Ersatzwörter heißen wie die Filter oben im Home.
  String get categoryLabel => info?.typeLabel ?? switch (category) {
        'cafe' => 'Kaffee',
        'bar' => 'Drinks',
        'nightlife' => 'Nachts',
        'outdoor' => 'Draußen',
        'culture' => 'Kultur',
        'food' => 'Essen',
        'sport' => 'Sport',
        _ => 'Spot',
      };

  String get distanceText => reachText(distanceKm);

  String get meta => [categoryLabel, info?.area ?? '', distanceText].where((e) => e.isNotEmpty).join(' · ');

  /// OSM-Spots ohne Google-ID bekommen "spot:<id>": place-details sucht die
  /// Google-ID dann beim ersten Öffnen kostenlos nach.
  factory LoclSpot.fromJson(Map<String, dynamic> j) => LoclSpot(
        id: '${j['id']}',
        placeId: j['google_place_id'] == null ? 'spot:${j['id']}' : '${j['google_place_id']}',
        category: '${j['category'] ?? 'other'}',
        lat: _d(j['lat']),
        lng: _d(j['lng']),
        hidden: j['hidden'] == true,
        info: osmPlaceInfo(j),
        photo: SpotPhoto.fromJson(j),
      );
}

/// Eigenes Ortsfoto mit Quellenangabe (Belal 15.12.): einmal von Wikimedia
/// Commons geladen und in unserem Speicher abgelegt (spots.photo_url).
class SpotPhoto {
  const SpotPhoto({required this.url, this.credit, this.license, this.page});
  final String url;
  /// Urheber, z. B. "Max Muster".
  final String? credit;
  /// Lizenz-Kurzname, z. B. "CC BY-SA 4.0".
  final String? license;
  /// Seite der Datei auf Wikimedia Commons.
  final String? page;

  /// "Foto: Max Muster, CC BY-SA 4.0, Wikimedia Commons".
  String get line => ['Foto: ${credit == null || credit!.isEmpty ? 'Wikimedia Commons' : credit}', if (license != null && license!.isNotEmpty) license!, if (credit != null && credit!.isNotEmpty) 'Wikimedia Commons']
      .join(', ');

  static SpotPhoto? fromJson(Map<String, dynamic> j) {
    final url = j['photo_url'];
    if (url is! String || url.isEmpty) return null;
    return SpotPhoto(url: url, credit: j['photo_credit'] as String?, license: j['photo_license'] as String?, page: j['photo_page'] as String?);
  }
}

/// Ein Moment: Foto oder Video, nur vor Ort gepostet, 24 Stunden sichtbar.
class LoclMoment {
  const LoclMoment({
    required this.id,
    required this.spotId,
    required this.author,
    required this.mediaPath,
    required this.isVideo,
    required this.createdAt,
    required this.expiresAt,
    this.caption,
    this.eventId,
    this.mediaUrl,
    this.credit,
  });

  final String id;
  final String spotId;
  final LoclPerson author;
  final String mediaPath;
  final bool isVideo;
  final DateTime createdAt;
  final DateTime expiresAt;
  final String? caption;
  final String? eventId;
  final String? mediaUrl;
  /// Bildnachweis, z. B. bei Demo-Fotos von Wikimedia Commons.
  final String? credit;

  LoclMoment withUrl(String? url) => LoclMoment(
        id: id, spotId: spotId, author: author, mediaPath: mediaPath, isVideo: isVideo,
        createdAt: createdAt, expiresAt: expiresAt, caption: caption, eventId: eventId, mediaUrl: url, credit: credit,
      );

  String agoText(DateTime now) {
    final m = now.difference(createdAt).inMinutes;
    if (m < 1) return 'gerade eben';
    if (m < 60) return 'vor $m Min';
    return 'vor ${m ~/ 60} Std';
  }


  factory LoclMoment.fromJson(Map<String, dynamic> j) => LoclMoment(
        id: '${j['id']}',
        spotId: '${j['spot_id']}',
        eventId: j['event_id'] as String?,
        author: j['author'] is Map
            ? LoclPerson.fromJson(Map<String, dynamic>.from(j['author'] as Map))
            : LoclPerson(id: '${j['author_id']}', name: ''),
        mediaPath: '${j['media_path']}',
        isVideo: j['media_type'] == 'video',
        caption: j['caption'] as String?,
        credit: j['media_credit'] as String?,
        createdAt: _date(j['created_at']) ?? DateTime.now(),
        expiresAt: _date(j['expires_at']) ?? DateTime.now().add(const Duration(hours: 24)),
      );
}

/// Ein Event gehört immer zu einem Spot.
class LoclEvent {
  const LoclEvent({
    required this.id,
    required this.spotId,
    required this.title,
    required this.start,
    this.end,
    this.description,
    this.host,
    this.groupId,
    this.groupName,
    this.capacity,
    this.going = 0,
    this.interested = 0,
    this.source = 'user',
    this.ticketUrl,
    this.imageUrl,
    this.category,
    this.priceText,
    this.attribution,
    this.hours = const [],
  });

  final String id;
  final String spotId;

  /// Öffnungszeiten mehrtägiger Events (Märkte, Wiesn): je Eintrag Wochentage (1 = Mo) und
  /// Minuten ab Mitternacht. "bis" kleiner als "von" heißt: bis nach Mitternacht.
  final List<({Set<int> days, int from, int to})> hours;

  /// 'user' (von Leuten in dale geplant) oder 'ticketmaster' (offizielles Event).
  final String source;
  final String? ticketUrl;
  final String? imageUrl;
  final String? category;
  final String? priceText;

  /// Quellen-/Lizenzhinweis (Pflicht bei CC BY), z. B. "Daten: BayernCloud Tourismus über destination.one (CC-BY)".
  final String? attribution;
  bool get isOfficial => source != 'user';
  String get sourceLabel => switch (source) { 'ticketmaster' => 'Ticketmaster', 'destination_one' => 'Veranstalter', 'dale' => 'dale-Tipp', _ => 'dale' };
  bool get sellsTickets => source == 'ticketmaster';
  String? get categoryLabel => switch (category) {
        'konzert' => 'Konzert', 'sport' => 'Sport', 'kultur' => 'Kultur',
        'comedy' => 'Comedy', 'party' => 'Party', 'markt' => 'Markt',
        'fuehrung' => 'Führung', 'fest' => 'Fest', _ => null,
      };
  final String title;
  final DateTime start;
  final DateTime? end;
  final String? description;
  final LoclPerson? host;
  final String? groupId;
  final String? groupName;
  final int? capacity;
  final int going;

  /// Wie viele "Interessiert" getippt haben (zählt nicht als Zusage).
  final int interested;

  static const _days = ['MO', 'DI', 'MI', 'DO', 'FR', 'SA', 'SO'];
  static const _daysLong = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'];
  String get dayShort => _days[start.weekday - 1];
  String get dayLong => _daysLong[start.weekday - 1];
  static String _hm(int min) => '${min ~/ 60}${min % 60 == 0 ? '' : ':${(min % 60).toString().padLeft(2, '0')}'}';

  /// Läuft über mehrere Tage (Markt, Fest): erscheint jeden Tag in Feed und Karte.
  bool get isMultiDay => end != null && end!.difference(start).inHours >= 20;

  /// Uhrzeit steht noch nicht fest (offizielle Events mit 0:00 Uhr).
  bool get timeUnknown => isOfficial && !isMultiDay && start.hour == 0 && start.minute == 0;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Öffnungszeit an einem Tag (null = an dem Tag zu oder keine Zeiten bekannt).
  (DateTime, DateTime)? openOn(DateTime day) {
    final d = _day(day);
    for (final h in hours) {
      if (!h.days.contains(d.weekday)) continue;
      final from = d.add(Duration(minutes: h.from));
      var to = d.add(Duration(minutes: h.to));
      if (!to.isAfter(from)) to = to.add(const Duration(days: 1));
      return (from, to);
    }
    return null;
  }

  /// Findet an diesem Tag statt (bei mehrtägigen: jeder Tag bis zum Ende, an dem geöffnet ist).
  bool runsOn(DateTime day) {
    final d = _day(day);
    if (!isMultiDay) return _day(start) == d;
    if (d.isBefore(_day(start)) || d.isAfter(_day(end!))) return false;
    return hours.isEmpty || openOn(d) != null;
  }

  /// Letzter Tag mehrtägiger Events (Ende um 0:00 Uhr zählt zum Vortag).
  DateTime get lastDay {
    final e = end ?? start;
    final d = _day(e);
    return e == d && d.isAfter(_day(start)) ? d.subtract(const Duration(days: 1)) : d;
  }

  /// Hat jeden Tag offen (keine Öffnungszeiten bekannt zählt als täglich).
  bool get everyDay => hours.isEmpty || {for (final h in hours) ...h.days}.length == 7;

  /// Ende als Text, z. B. "bis 23.12.".
  String? get untilText => isMultiDay ? 'bis ${lastDay.day}.${lastDay.month}.' : null;

  /// "täglich bis 23.12." / "bis 23.12." / "ab 20.12." (noch nicht gestartet).
  String _spanOn(DateTime now) {
    // Mit Jahr, wenn es nicht dieses Jahr ist (sonst wirkt "Ab 16.10." im Dezember veraltet).
    if (_day(now).isBefore(_day(start))) return 'ab ${start.day}.${start.month}.${start.year != now.year && start.difference(now).inDays > 180 ? start.year : ''}';
    return everyDay ? 'täglich $untilText' : untilText!;
  }

  static String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  /// Kurzes Etikett für Event-Kacheln. Mehrtägige (Märkte, Feste) zeigen nie Wochentag + Uhrzeit,
  /// weil das nach einem einzelnen Termin aussieht: "Jetzt offen", "Heute ab 11 Uhr",
  /// "Täglich bis 23.12.", "Ab 20.12.". Einzeltermine: "JETZT", "MO 20:00", "MO 17.1.".
  String badgeOn(DateTime now) {
    if (isMultiDay) {
      if (isLive(now)) return 'Jetzt offen';
      final o = runsOn(now) ? openOn(now) : null;
      if (o != null && now.isBefore(o.$1)) return 'Heute ab ${_hm(o.$1.hour * 60 + o.$1.minute)} Uhr';
      return _cap(_spanOn(now));
    }
    if (isLive(now)) return 'JETZT';
    if (timeUnknown) return '$dayShort ${start.day}.${start.month}.';
    return '$dayShort ${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')}';
  }

  /// Zeit für Teilen-Texte und Listenzeilen: "täglich bis 23.12." / "MO 20 Uhr".
  String whenOn(DateTime now) => isMultiDay ? timeTextOn(now) : '$dayShort ${timeUnknown ? '${start.day}.${start.month}.' : timeText}';

  /// Zeit für Karten: "11–21 Uhr · bis 23.12." / "20 Uhr" / "bis 23.12." / "Uhrzeit folgt".
  String timeTextOn(DateTime now) {
    if (isMultiDay) {
      final day = runsOn(now) ? now : start;
      final o = openOn(day);
      final h = hours.firstWhere((x) => x.days.contains(day.weekday), orElse: () => (days: const <int>{}, from: 0, to: 0));
      return [if (o != null) '${_hm(h.from)}–${_hm(h.to)} Uhr', _spanOn(now)].join(' · ');
    }
    if (timeUnknown) return 'Uhrzeit folgt';
    return timeText;
  }

  /// Zeile für die Eventseite: "13.12. – 23.12. · heute 11–21 Uhr" / "Montag, 17.1. · Uhrzeit folgt".
  String headlineOn(DateTime now) {
    if (isMultiDay) {
      // Der Abgleich setzt den Start jeden Tag auf heute: darum "Täglich bis 23.12." statt "14.12. – 23.12.".
      final o = runsOn(now) ? openOn(now) : null;
      return [_cap(_spanOn(now)), if (o != null) 'heute ${_hm(o.$1.hour * 60 + o.$1.minute)}–${_hm(o.$2.hour * 60 + o.$2.minute)} Uhr'].join(' · ');
    }
    return '$dateText · ${timeUnknown ? 'Uhrzeit folgt' : timeText}';
  }

  /// Kurze Zeit für Kacheln: "20:00", "11–21", "heute" oder Datum.
  String shortTimeOn(DateTime now) {
    if (isMultiDay) {
      final o = runsOn(now) ? openOn(now) : null;
      if (o != null) return '${_hm(o.$1.hour * 60 + o.$1.minute)}–${_hm(o.$2.hour * 60 + o.$2.minute)}';
      return runsOn(now) ? 'heute' : '${start.day}.${start.month}.';
    }
    if (timeUnknown) return '${start.day}.${start.month}.';
    return '${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')}';
  }

  String get timeText => '${start.hour}${start.minute == 0 ? '' : ':${start.minute.toString().padLeft(2, '0')}'} Uhr';
  String get dateText {
    // Jahr nur, wenn das Event nicht in diesem Jahr liegt ("16.10. – 24.10.2027").
    final y = DateTime.now().year;
    final last = isMultiDay ? lastDay : start;
    final yr = last.year != y ? '${last.year}' : '';
    return isMultiDay
        ? '${start.day}.${start.month}.${start.year != last.year ? '${start.year}' : ''} – ${last.day}.${last.month}.$yr'
        : '$dayLong, ${start.day}.${start.month}.$yr';
  }

  bool isLive(DateTime now) {
    if (isMultiDay) {
      if (now.isAfter(end!) || !runsOn(now) && openOn(now.subtract(const Duration(days: 1))) == null) return false;
      // Ohne Öffnungszeiten wissen wir nicht, ob gerade offen ist: dann nur "heute", nie "läuft".
      for (final d in [now, now.subtract(const Duration(days: 1))]) {
        if (!runsOn(d)) continue;
        final o = openOn(d);
        if (o != null && !now.isBefore(o.$1) && now.isBefore(o.$2)) return true;
      }
      return false;
    }
    if (timeUnknown) return false;
    return !start.isAfter(now) && now.isBefore(end ?? start.add(const Duration(hours: 3)));
  }

  factory LoclEvent.fromJson(Map<String, dynamic> j) {
    final attendees = j['event_attendees'];
    var going = 0;
    var interested = 0;
    if (attendees is List && attendees.isNotEmpty && attendees.first is Map && (attendees.first as Map).containsKey('count')) {
      going = ((attendees.first as Map)['count'] as num?)?.toInt() ?? 0;
    } else if (attendees is List) {
      for (final a in attendees) {
        if (a is Map && a['status'] == 'interested') {
          interested++;
        } else {
          going++;
        }
      }
    }
    final group = j['group'];
    return LoclEvent(
      id: '${j['id']}',
      spotId: '${j['spot_id']}',
      title: '${j['title']}',
      description: j['description'] as String?,
      start: _date(j['starts_at']) ?? DateTime.now(),
      end: _date(j['ends_at']),
      host: j['host'] is Map ? LoclPerson.fromJson(Map<String, dynamic>.from(j['host'] as Map)) : null,
      groupId: j['group_id'] as String?,
      groupName: group is Map ? group['name'] as String? : null,
      capacity: (j['capacity'] as num?)?.toInt(),
      going: going,
      interested: interested,
      source: (j['source'] as String?) ?? 'user',
      ticketUrl: j['ticket_url'] as String?,
      imageUrl: j['image_url'] as String?,
      category: j['category'] as String?,
      priceText: j['price_text'] as String?,
      attribution: j['attribution'] as String?,
      hours: _hours(j['hours']),
    );
  }

  static List<({Set<int> days, int from, int to})> _hours(Object? raw) {
    if (raw is! List) return const [];
    int min(Object? t) {
      final p = '$t'.split(':');
      return p.length == 2 ? (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0) : 0;
    }
    return [
      for (final h in raw)
        if (h is Map && h['d'] is List)
          (days: {for (final d in h['d'] as List) (d as num).toInt()}, from: min(h['from']), to: min(h['to'])),
    ];
  }
}

/// Eine Liste mit Spots (eigene Liste oder Creator-Liste).
class LoclList {
  const LoclList({
    required this.id,
    required this.title,
    required this.owner,
    this.description,
    this.spotIds = const [],
    this.isPublic = true,
    this.followers = 0,
    this.coverUrl,
    this.entries = const {},
    this.addedAt = const {},
  });

  final String id;
  final String title;
  final LoclPerson owner;

  /// Wann ein Ort in die Liste kam, nach Spot-ID (für "neu" bei gespeicherten Listen).
  final Map<String, DateTime> addedAt;

  /// Orte, die in den letzten [days] Tagen dazugekommen sind. Nur was
  /// mindestens einen Tag nach dem Anlegen der Liste kam: eine frisch
  /// angelegte Liste ist nicht "alles neu" (Abschlussprüfung 15.12.: sonst
  /// stand zum Start bei jeder dale-Liste jeder Ort auf NEU).
  DateTime? get _firstAdded => addedAt.isEmpty ? null : addedAt.values.reduce((a, b) => a.isBefore(b) ? a : b);
  bool _isNew(DateTime t, DateTime now, int days) {
    final first = _firstAdded;
    return first != null && t.difference(first).inHours >= 24 && now.difference(t).inDays < days;
  }

  int newSpots(DateTime now, {int days = 7}) => addedAt.values.where((t) => _isNew(t, now, days)).length;
  bool isNewSpot(String spotId, DateTime now, {int days = 7}) {
    final t = addedAt[spotId];
    return t != null && _isNew(t, now, days);
  }
  final String? description;
  final List<String> spotIds;
  final bool isPublic;
  final int followers;

  /// Eigenes Titelbild der Liste (sonst das erste Spot-Foto).
  final String? coverUrl;

  /// Text, Foto oder Video pro Eintrag, nach Spot-ID.
  final Map<String, ListEntry> entries;

  Color get color => coverColorFor(id);

  factory LoclList.fromJson(Map<String, dynamic> j) {
    final spots = (j['list_spots'] as List? ?? const [])
        .whereType<Map>()
        .toList()
      ..sort((a, b) => ((a['position'] as num?) ?? 0).compareTo((b['position'] as num?) ?? 0));
    final follows = j['list_follows'];
    return LoclList(
      id: '${j['id']}',
      title: '${j['title']}',
      description: j['description'] as String?,
      isPublic: j['is_public'] != false,
      owner: j['owner'] is Map
          ? LoclPerson.fromJson(Map<String, dynamic>.from(j['owner'] as Map))
          : LoclPerson(id: '${j['owner_id']}', name: ''),
      spotIds: [for (final s in spots) '${s['spot_id']}'],
      addedAt: {
        for (final s in spots)
          if (DateTime.tryParse('${s['added_at'] ?? ''}') != null) '${s['spot_id']}': DateTime.parse('${s['added_at']}').toLocal(),
      },
      coverUrl: (j['cover_url'] as String?)?.trim().isEmpty == true ? null : j['cover_url'] as String?,
      entries: {
        for (final s in spots)
          if (ListEntry.fromJson(Map<String, dynamic>.from(s)).hasContent) '${s['spot_id']}': ListEntry.fromJson(Map<String, dynamic>.from(s)),
      },
      followers: follows is List && follows.isNotEmpty && follows.first is Map
          ? (((follows.first as Map)['count'] as num?)?.toInt() ?? 0)
          : 0,
    );
  }
}

/// Was der Ersteller zu einem Spot in seiner Liste geschrieben oder gezeigt hat.
/// Ein Foto oder Video in einem Listen-Eintrag.
class MediaItem {
  const MediaItem({required this.url, this.type = 'image', this.credit});
  final String url;
  final String type;
  final String? credit;
  bool get isVideo => type == 'video';
  Map<String, dynamic> toJson() => {'url': url, 'type': type, if (credit != null) 'credit': credit};
}

class ListEntry {
  const ListEntry({this.note, this.media = const []});
  final String? note;

  /// Bis zu [maxMedia] Fotos/Videos, das erste ist das Hauptbild.
  final List<MediaItem> media;
  static const maxMedia = 6;

  String? get mediaUrl => media.isEmpty ? null : media.first.url;
  String? get mediaType => media.isEmpty ? null : media.first.type;
  String? get mediaCredit => media.isEmpty ? null : media.first.credit;
  bool get isVideo => media.isNotEmpty && media.first.isVideo;
  bool get hasMedia => media.isNotEmpty;
  bool get hasNote => note != null && note!.trim().isNotEmpty;
  bool get hasContent => hasMedia || hasNote;

  factory ListEntry.fromJson(Map<String, dynamic> j) {
    final items = <MediaItem>[
      for (final m in (j['media'] as List? ?? const []))
        if (m is Map && m['url'] is String && (m['url'] as String).isNotEmpty)
          MediaItem(url: m['url'] as String, type: m['type'] == 'video' ? 'video' : 'image', credit: m['credit'] as String?),
    ];
    final single = j['media_url'] as String?;
    if (items.isEmpty && single != null && single.isNotEmpty) {
      items.add(MediaItem(url: single, type: j['media_type'] == 'video' ? 'video' : 'image', credit: j['media_credit'] as String?));
    }
    return ListEntry(note: j['note'] as String?, media: items);
  }
}

/// Eine Gruppe, die sich an Spots trifft.
class LoclGroup {
  const LoclGroup({
    required this.id,
    required this.name,
    required this.ownerId,
    this.about,
    this.city = '',
    this.memberCount = 0,
    this.coverUrl,
    this.category,
    this.womenOnly = false,
  });

  final String id;
  final String name;
  final String ownerId;
  /// Nur Frauen können beitreten (DB prüft user_private.gender).
  final bool womenOnly;
  /// Thema (Sport, Ausgehen …), gesetzt von Admins.
  final String? category;
  final String? coverUrl;
  final String? about;
  final String city;
  final int memberCount;

  Color get color => coverColorFor(id);

  factory LoclGroup.fromJson(Map<String, dynamic> j) {
    final m = j['group_members'];
    return LoclGroup(
      id: '${j['id']}',
      name: '${j['name']}',
      ownerId: '${j['owner_id']}',
      about: j['about'] as String?,
      city: '${j['city'] ?? ''}',
      coverUrl: (j['cover_url'] as String?)?.trim().isEmpty == true ? null : j['cover_url'] as String?,
      category: j['category'] as String?,
      womenOnly: j['women_only'] == true,
      memberCount: m is List && m.isNotEmpty && m.first is Map
          ? (((m.first as Map)['count'] as num?)?.toInt() ?? 0)
          : 0,
    );
  }
}

/// Eine Chat-Nachricht (Gruppe oder DM).
class ChatMessage {
  const ChatMessage({required this.id, required this.sender, required this.body, required this.createdAt, this.readAt,
      this.imageUrl, this.reactions = const {}, this.myReaction, this.editedAt, this.replyTo});
  final String? imageUrl;
  /// Emoji → Anzahl, wie bei WhatsApp unter der Nachricht.
  final Map<String, int> reactions;
  final String? myReaction;
  /// Gesetzt, wenn der Absender die Nachricht nachträglich geändert hat.
  final DateTime? editedAt;
  /// Id der Nachricht, auf die geantwortet wird.
  final String? replyTo;
  ChatMessage withExtras({String? imageUrl, Map<String, int>? reactions, String? myReaction, String? body, DateTime? editedAt}) => ChatMessage(
      id: id, sender: sender, body: body ?? this.body, createdAt: createdAt, readAt: readAt,
      imageUrl: imageUrl ?? this.imageUrl, reactions: reactions ?? this.reactions, myReaction: myReaction ?? this.myReaction,
      editedAt: editedAt ?? this.editedAt, replyTo: replyTo);
  final String id;
  final LoclPerson sender;
  final String body;
  final DateTime createdAt;
  final DateTime? readAt;
}

/// Eigene Einstellungen pro Chat (nur für mich sichtbar): anpinnen,
/// stummschalten, als ungelesen markieren, Verlauf ausblenden.
class ChatPref {
  const ChatPref({this.pinned = false, this.mutedUntil, this.hiddenBefore, this.unread = false});
  final bool pinned;
  final DateTime? mutedUntil;
  final DateTime? hiddenBefore;
  final bool unread;
  bool muted(DateTime now) => mutedUntil != null && mutedUntil!.isAfter(now);
}

/// Eintrag in der "Glocke" (Aktivität): follow, join, reaction, list_spot.
class ActivityItem {
  const ActivityItem({required this.kind, required this.at, required this.actor, this.refId, this.spotId, this.label});
  final String kind;
  final DateTime at;
  final LoclPerson actor;
  /// Aktivität (join), Moment (reaction) oder Liste (list_spot).
  final String? refId;
  final String? spotId;
  /// Titel der Aktivität/Liste oder das Emoji.
  final String? label;
}

/// Ungefährer Standort eines Freundes, der ihn freiwillig teilt (auf ~1 km gerundet).
class FriendLocation {
  const FriendLocation({required this.person, required this.lat, required this.lng, required this.updatedAt});
  final LoclPerson person;
  final double lat, lng;
  final DateTime updatedAt;
}

/// Eine DM-Unterhaltung in der Übersicht: letzte Nachricht, ungelesen.
class Conversation {
  const Conversation({required this.partner, required this.last, this.unread = 0, this.iSent = true});
  final LoclPerson partner;
  final ChatMessage last;
  final int unread;
  /// Ob ich in diesem Chat schon geschrieben habe. Wenn nicht und ich der Person nicht folge,
  /// ist es eine Nachrichtenanfrage.
  final bool iSent;
}

/// "Wer kommt mit?": spontanes Treffen an einem Spot, 3 Std. nach Start weg.
/// "Wer kommt mit?" bzw. Gesuch (z. B. Tennispartner gesucht): ein kleines
/// selbst veranstaltetes Event. Ort und Zeit sind optional. Mit Ort hängt es
/// am Spot (Karte), ohne Ort steht es im Feed und in der passenden Gruppe.
class LoclMeetup {
  LoclMeetup({
    required this.id,
    required this.host,
    this.spotId,
    this.startsAt,
    this.note,
    this.activity,
    this.groupId,
    this.eventId,
    this.areaLat,
    this.areaLng,
    this.joiners = const [],
    this.interested = const [],
    this.spotsNeeded,
    this.imageUrl,
    this.kind = 'activity',
    this.joinMode = 'open',
    this.requested = const [],
    this.declined = const [],
  });

  /// 'activity' oder 'gesuch' ("Leute gesucht" in Gruppen, Belal 14.12.).
  final String kind;
  bool get isGesuch => kind == 'gesuch';

  /// 'open' = alle direkt dabei, 'pick' = Ersteller wählt aus Anfragen.
  final String joinMode;
  bool get picks => joinMode == 'pick';

  /// Offene Anfragen (nur bei 'pick') und Abgelehnte.
  List<LoclPerson> requested;
  List<LoclPerson> declined;

  /// Wie viele Leute gesucht werden (null = egal).
  final int? spotsNeeded;
  /// Optionales Foto zur Aktivität.
  final String? imageUrl;

  /// Noch freie Plätze (null = keine Grenze).
  int? get spotsLeft => spotsNeeded == null ? null : (spotsNeeded! - joiners.length).clamp(0, 99);
  bool get isFull => spotsLeft == 0;
  final double? areaLat;
  final double? areaLng;

  /// Gesuch zu einem offiziellen Event, z. B. "Wer kommt mit zum Konzert?".
  final String? eventId;
  final String id;
  final LoclPerson host;
  final String? spotId;
  final DateTime? startsAt;
  final String? note;

  /// Worum es geht, z. B. "Tennis" oder "Tanzen".
  final String? activity;
  final String? groupId;
  List<LoclPerson> joiners;

  /// Leute, die "Interessiert" getippt haben (noch keine Zusage).
  List<LoclPerson> interested;

  bool get isOpen => startsAt == null;

  /// Überschrift, z. B. "Tennis-Partner gesucht".
  String get headline => activity == null || activity!.isEmpty ? 'Aktivität' : activity!;
}

/// Aktivitäten für Gesuche (Auswahl beim Anlegen, Filter in Gruppen).
const meetupActivities = ['Tennis', 'Padel', 'Laufen', 'Fitness', 'Bouldern', 'Fußball', 'Tanzen', 'Yoga', 'Brettspiele', 'Ausgehen', 'Kaffee', 'Sonstiges'];

/// "Frag vor Ort": Frage an Leute, die gerade am Spot sind.
class SpotQuestion {
  const SpotQuestion({required this.id, required this.person, required this.body, required this.createdAt, this.answers = const []});
  final String id;
  final LoclPerson person;
  final String body;
  final DateTime createdAt;
  final List<(LoclPerson, String)> answers;
}

/// Wer von den Leuten, denen ich folge, war an einem Spot.
class SpotVisit {
  const SpotVisit({required this.person, this.quote, this.recommended = false});
  final LoclPerson person;
  final String? quote;
  final bool recommended;
}

class TripStop {
  const TripStop({required this.time, required this.kind, required this.title, this.note = '', this.spotId, required this.mood});
  final String time;
  final String kind;
  final String title;
  final String note;
  final String? spotId;
  final LoclMood mood;
}

class TripPlan {
  const TripPlan({required this.title, required this.prompt, required this.stops});
  final String title;
  final String prompt;
  final List<TripStop> stops;
}


/// Eigene Einstellungen (Tabelle user_settings, nur selbst lesbar).
class UserSettings {
  const UserSettings({
    this.dmFrom = 'all', this.push = const {}, this.quietStart, this.quietEnd, this.momentsFrom = 'all',
    this.showPeople = true, this.suggestMe = true, this.shareSpots = false, this.showAge = true,
  });

  /// People (Belal 16.12.): andere sehen meine People / gemeinsame Bekannte.
  final bool showPeople;
  /// Ich erscheine in "Leute entdecken".
  final bool suggestMe;
  /// Lieblingsspots für Gemeinsamkeiten nutzen (Standard aus).
  final bool shareSpots;
  /// Alter neben dem Namen zeigen.
  final bool showAge;
  /// Wer meine Momente sieht: 'all' oder 'friends'.
  final String momentsFrom;
  /// 'all' oder 'friends'
  final String dmFrom;
  /// Push-Kategorien: messages, activity, follows, nearby (fehlend = an).
  final Map<String, bool> push;
  /// Ruhezeit in Stunden (z. B. 23 bis 8), null = aus.
  final int? quietStart;
  final int? quietEnd;

  bool pushOn(String k) => push[k] ?? true;
  bool get quiet => quietStart != null && quietEnd != null;

  factory UserSettings.fromJson(Map<String, dynamic> j) => UserSettings(
        dmFrom: '${j['dm_from'] ?? 'all'}',
        push: {for (final e in ((j['push_prefs'] as Map?) ?? {}).entries) '${e.key}': e.value == true},
        quietStart: (j['quiet_start'] as num?)?.toInt(),
        quietEnd: (j['quiet_end'] as num?)?.toInt(),
        momentsFrom: '${j['moments_audience'] ?? 'all'}',
        showPeople: j['show_people'] != false,
        suggestMe: j['suggest_me'] != false,
        shareSpots: j['share_spots'] == true,
        showAge: j['show_age'] != false,
      );
  Map<String, dynamic> toJson() => {
        'dm_from': dmFrom,
        'push_prefs': push,
        'quiet_start': quietStart,
        'quiet_end': quietEnd,
        'tz_offset_min': DateTime.now().timeZoneOffset.inMinutes,
        'moments_audience': momentsFrom,
        'show_people': showPeople,
        'suggest_me': suggestMe,
        'share_spots': shareSpots,
        'show_age': showAge,
      };
  UserSettings copyWith({String? dmFrom, Map<String, bool>? push, int? quietStart, int? quietEnd, bool clearQuiet = false, String? momentsFrom,
          bool? showPeople, bool? suggestMe, bool? shareSpots, bool? showAge}) => UserSettings(
        dmFrom: dmFrom ?? this.dmFrom,
        showPeople: showPeople ?? this.showPeople,
        suggestMe: suggestMe ?? this.suggestMe,
        shareSpots: shareSpots ?? this.shareSpots,
        showAge: showAge ?? this.showAge,
        momentsFrom: momentsFrom ?? this.momentsFrom,
        push: push ?? this.push,
        quietStart: clearQuiet ? null : quietStart ?? this.quietStart,
        quietEnd: clearQuiet ? null : quietEnd ?? this.quietEnd,
      );
}


/// Ortsnamen für die Anzeige glätten: GROSSBUCHSTABEN normal schreiben und
/// angehängte Kategorien kürzen ("CALL SOUL - Breaking Bar" -> "Call Soul").
String niceSpotName(String raw) {
  var n = raw.trim();
  // Zusatz nach " - ", " | " oder " – " weg, wenn vorne genug Name übrig bleibt.
  final cut = RegExp(r'\s+[-–|·]\s+').firstMatch(n);
  if (cut != null && cut.start >= 3) n = n.substring(0, cut.start).trim();
  // Stadt-Anhängsel weg ("Yaras Café & Deli / München", "Bar X, Munich").
  final city = RegExp(r'\s*[/,]\s*(München|Muenchen|Munich)(\b.*)?$', caseSensitive: false).firstMatch(n);
  if (city != null && city.start >= 3) n = n.substring(0, city.start).trim();
  // Rechtsform und Klammer-Zusätze weg ("Vits Kaffee GmbH & Co.KG" -> "Vits Kaffee").
  final short = n
      .replaceAll(RegExp(r'\s*\([^)]*\)?\s*$'), '')
      .replaceAll(RegExp(r'[\s,]+(GmbH|UG|AG|KG|OHG|GbR|e\.\s?V\.?|Ltd\.?|Inc\.?)(\s*&\s*Co\.?\s*(KG|OHG)?)?\.?\s*$', caseSensitive: false), '')
      .trim();
  if (short.length >= 3) n = short;
  final letters = n.replaceAll(RegExp(r'[^A-Za-zÄÖÜäöüß]'), '');
  if (letters.length >= 4 && letters == letters.toUpperCase()) {
    n = n.toLowerCase().split(' ').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');
  }
  return n;
}

/// K24: Wege in Minuten statt km. Bis 30 Min. zu Fuß, dann Rad, ab 30 Min. Rad Auto.
String reachText(double? km) {
  if (km == null) return '';
  final walk = (km * 1000 / 80).ceil();
  if (walk <= 30) return '${walk.clamp(1, 30)} Min. zu Fuß';
  final bike = (km * 4).ceil();
  if (bike <= 30) return '$bike Min. mit dem Rad';
  final car = (km * 2 + 5).ceil();
  return car >= 90 ? '${(car / 60).round()} Std. mit dem Auto' : '$car Min. mit dem Auto';
}


/// Ranking für Listen (Belal 14.12.): Likes heben eine Liste, Frische zählt
/// mit. Erwartet die Listen nach Aktualität sortiert (neueste zuerst).
List<LoclList> rankLists(List<LoclList> byRecency) {
  final n = byRecency.length;
  double score(int i) {
    final l = byRecency[i];
    final fresh = n <= 1 ? 1.0 : 1 - i / (n - 1); // 1 = neueste
    return math.log(1 + l.followers) * 2 + fresh * 1.5;
  }
  final idx = List<int>.generate(n, (i) => i)..sort((a, b) => score(b).compareTo(score(a)));
  return [for (final i in idx) byRecency[i]];
}


/// Google liefert manche Typ-Namen trotz languageCode=de nur englisch
/// ("Art museum" im Simulator-Test 14.12.). Die häufigsten übersetzen wir.
String? germanTypeLabel(String? label) {
  if (label == null) return null;
  return _typeDe[label.toLowerCase()] ?? label;
}

const _typeDe = {
  'art museum': 'Kunstmuseum',
  'history museum': 'Geschichtsmuseum',
  'museum': 'Museum',
  'art gallery': 'Galerie',
  'cultural center': 'Kulturzentrum',
  'performing arts theater': 'Theater',
  'concert hall': 'Konzerthalle',
  'movie theater': 'Kino',
  'event venue': 'Veranstaltungsort',
  'tourist attraction': 'Sehenswürdigkeit',
  'historical landmark': 'Wahrzeichen',
  'monument': 'Denkmal',
  'observation deck': 'Aussichtspunkt',
  'plaza': 'Platz',
  'park': 'Park',
  'dog park': 'Hundewiese',
  'garden': 'Garten',
  'botanical garden': 'Botanischer Garten',
  'playground': 'Spielplatz',
  'hiking area': 'Wandergebiet',
  'lake': 'See',
  'beach': 'Strand',
  'swimming pool': 'Schwimmbad',
  'gym': 'Fitnessstudio',
  'fitness center': 'Fitnessstudio',
  'sports club': 'Sportverein',
  'sports complex': 'Sportanlage',
  'bowling alley': 'Bowlingbahn',
  'spa': 'Spa',
  'sauna': 'Sauna',
  'cafe': 'Café',
  'coffee shop': 'Café',
  'bakery': 'Bäckerei',
  'ice cream shop': 'Eisdiele',
  'breakfast restaurant': 'Frühstück',
  'brunch restaurant': 'Brunch',
  'restaurant': 'Restaurant',
  'bar': 'Bar',
  'pub': 'Kneipe',
  'wine bar': 'Weinbar',
  'cocktail bar': 'Cocktailbar',
  'beer garden': 'Biergarten',
  'night club': 'Club',
  'comedy club': 'Comedy-Club',
  'karaoke': 'Karaoke',
  'market': 'Markt',
  'shopping mall': 'Einkaufszentrum',
  'book store': 'Buchhandlung',
  'library': 'Bibliothek',
  'church': 'Kirche',
  'zoo': 'Zoo',
  'aquarium': 'Aquarium',
};

/// Was ich mit einer anderen Person gemeinsam habe (RPC people_common,
/// Belal 16.12.): gemeinsame Bekannte, Interessen, Lieblingsspots.
/// Gemeinsame Bekannte nur, wenn niemand seine People verbirgt; Lieblingsspots
/// nur, wenn beide "Lieblingsspots teilen" an haben. Nur Orte, nie Zeiten.
class PeopleCommon {
  const PeopleCommon({
    this.people = const [],
    this.peopleCount = 0,
    this.interests = const [],
    this.spots = const [],
    this.groups = const [],
    this.events = const [],
    this.activities = 0,
    this.age,
    this.iGave = false,
    this.theyGave = false,
  });

  /// Bis zu drei gemeinsame Bekannte (für die Bilder).
  final List<LoclPerson> people;
  final int peopleCount;
  final List<String> interests;
  /// (id, Name, Viertel)
  final List<(String, String, String?)> spots;
  /// Gemeinsame Gruppen (id, Name), bis 3.
  final List<(String, String)> groups;
  /// Gemeinsame Events (id, Titel), bis 3.
  final List<(String, String)> events;
  /// Aktivitäten, bei denen beide dabei waren.
  final int activities;
  /// Alter der anderen Person, null wenn verborgen.
  final int? age;
  /// Ich habe ein High Five gegeben / sie mir.
  final bool iGave;
  final bool theyGave;

  /// Gegenseitiges High Five: Profil ist offen.
  bool get connected => iGave && theyGave;
  bool get isEmpty => peopleCount == 0 && interests.isEmpty && spots.isEmpty && groups.isEmpty && events.isEmpty && activities == 0;

  factory PeopleCommon.fromJson(Map<String, dynamic> j) => PeopleCommon(
        people: [for (final p in (j['people'] as List? ?? const [])) LoclPerson.fromJson(Map<String, dynamic>.from(p as Map))],
        peopleCount: (j['people_count'] as num?)?.toInt() ?? 0,
        interests: [for (final i in (j['interests'] as List? ?? const [])) '$i'],
        spots: [
          for (final s in (j['spots'] as List? ?? const []))
            ('${(s as Map)['id']}', '${s['name'] ?? ''}', s['district'] as String?),
        ],
        groups: [for (final g in (j['groups'] as List? ?? const [])) ('${(g as Map)['id']}', '${g['name'] ?? ''}')],
        events: [for (final e in (j['events'] as List? ?? const [])) ('${(e as Map)['id']}', '${e['title'] ?? ''}')],
        activities: (j['activities'] as num?)?.toInt() ?? 0,
        age: (j['age'] as num?)?.toInt(),
        iGave: j['i_gave'] == true,
        theyGave: j['they_gave'] == true,
      );

  /// Kurze Zeile für Vorschläge (Belal 17.12.): "Kennt Max und 2 weitere".
  String? get peopleLine {
    if (peopleCount == 0) return null;
    if (people.isEmpty) return peopleCount == 1 ? 'Kennt 1 Person, die du kennst' : 'Kennt $peopleCount Leute, die du kennst';
    final first = people.first.firstName;
    final more = peopleCount - 1;
    return more <= 0 ? 'Kennt $first' : 'Kennt $first und $more ${more == 1 ? 'weitere Person' : 'weitere'}';
  }
}

/// Ein Vorschlag aus "Leute entdecken" (RPC people_suggestions, 3 pro Tag).
class PeopleSuggestion {
  const PeopleSuggestion({required this.person, required this.common});
  final LoclPerson person;
  final PeopleCommon common;

  factory PeopleSuggestion.fromJson(Map<String, dynamic> j) => PeopleSuggestion(
        person: LoclPerson.fromJson(j),
        common: PeopleCommon.fromJson(Map<String, dynamic>.from((j['common'] as Map?) ?? const {})),
      );
}

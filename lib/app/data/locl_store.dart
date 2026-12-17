import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'home_widget_sync.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'analytics.dart';
import 'cached_http.dart';
import 'locl_api.dart';
import 'interests.dart';
import 'models.dart';
import 'taste.dart';
import 'quiet_picks.dart' show Weather, isGoodPlace, sightseeingWeight, openMinutesLeft;
import 'levels.dart';
import 'push.dart';
import 'here.dart';
import 'trip_planner.dart';
import 'regions.dart';
import 'scoring.dart';

typedef Locator = Future<(double, double)?> Function();

/// Standort über GPS, mit kurzer Wartezeit. Null, wenn nicht erlaubt.
Future<(double, double)?> deviceLocation() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return null;
    // Performance (Belal 14.12.): Ein frischer, gemerkter Standort (< 15 Min.)
    // reicht für den Start, statt bis zu 8 s auf GPS zu warten. Die laufende
    // Standort-Verfolgung lädt neu, sobald man sich 400 m bewegt hat.
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && DateTime.now().difference(last.timestamp).inMinutes < 15 && last.accuracy < 500) {
        return (last.latitude, last.longitude);
      }
    } catch (_) {}
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 6)),
    );
    return (pos.latitude, pos.longitude);
  } catch (_) {
    try {
      final last = await Geolocator.getLastKnownPosition();
      return last == null ? null : (last.latitude, last.longitude);
    } catch (_) {
      return null;
    }
  }
}

double distanceKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLng = (lng2 - lng1) * math.pi / 180;
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1 * math.pi / 180) * math.cos(lat2 * math.pi / 180) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

/// Zentrale Datenquelle der App. Spots kommen aus Supabase (Google-IDs),
/// Namen und Details live von Google, alles Soziale aus Supabase.
class LoclStore extends ChangeNotifier {
  LoclStore({LoclApi? api, Locator? locator, DateTime Function()? clock})
      : _api = api,
        _locator = locator ?? deviceLocation,
        _clock = clock ?? DateTime.now;

  static final LoclStore instance = LoclStore();

  /// Performance (Belal 14.12.): Beim Laden kommen viele Antworten kurz
  /// hintereinander. Statt bei jeder neu zu zeichnen, höchstens einmal pro Bild.
  bool _notifyQueued = false;

  /// Zählt jede Änderung: teure Ableitungen (z. B. [LiveNow]) rechnen nur neu,
  /// wenn sich etwas geändert hat.
  int version = 0;
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed || _notifyQueued) return;
    SchedulerBinding? binding;
    try {
      binding = SchedulerBinding.instance;
    } catch (_) {}
    if (binding == null) {
      version++;
      return super.notifyListeners();
    }
    _notifyQueued = true;
    binding.scheduleFrameCallback((_) {
      _notifyQueued = false;
      version++;
      if (!_disposed) super.notifyListeners();
    });
  }

  LoclApi? _api;
  LoclApi get api => _api ??= SupabaseLoclApi();
  final Locator _locator;
  final DateTime Function() _clock;
  DateTime get now => _clock();

  /// Marienplatz, falls kein Standort erlaubt ist.
  static const fallback = (48.1374, 11.5755);
  double lat = fallback.$1;
  double lng = fallback.$2;
  bool hasLocation = false;

  // ---------------------------------------------------- Gebiet (Belal 15.12.)
  // dale startet nur in München. Wer woanders ist, sieht die Warteliste und
  // es laufen keine Google-Abfragen. "München ansehen" schaltet die Vorschau
  // ein: dann tut die App so, als stünde man am Marienplatz.

  /// Echter Standort laut GPS (auch außerhalb des Gebiets).
  (double, double)? device;

  /// Vorschau "München ansehen" ist an (gemerkt über Neustarts).
  bool previewOn = false;
  static const _previewKey = 'dale_region_preview';

  /// Standort bekannt und außerhalb jedes Gebiets.
  bool get awayFromRegion => device != null && !Regions.covers(device!.$1, device!.$2);

  /// Außerhalb und keine Vorschau: Warteliste statt App, nichts laden.
  bool get outsideRegion => awayFromRegion && !previewOn;

  /// Außerhalb, aber mit Vorschau unterwegs (Banner oben).
  bool get inPreview => awayFromRegion && previewOn;

  /// Liegt der Punkt in einem Gebiet? (Karte "Hier schauen", Suche)
  bool regionCovers(double la, double ln) => Regions.covers(la, ln);

  /// Neuen GPS-Punkt übernehmen. Außerhalb zeigt die App (in der Vorschau)
  /// auf die Mitte des Gebiets, sonst auf den echten Standort.
  void _setDevice(double la, double ln) {
    device = (la, ln);
    hasLocation = true;
    if (awayFromRegion && previewOn) {
      lat = Regions.preview.lat;
      lng = Regions.preview.lng;
    } else {
      lat = la;
      lng = ln;
    }
  }

  Future<void> setPreview(bool on) async {
    previewOn = on;
    try {
      (await SharedPreferences.getInstance()).setBool(_previewKey, on);
    } catch (_) {}
    final d = device;
    if (d != null) _setDevice(d.$1, d.$2);
    for (final s in _spots.values) {
      if (s.lat != null) s.distanceKm = distanceKm(lat, lng, s.lat!, s.lng!);
    }
    _loadedAt = (lat, lng);
    notifyListeners();
    if (on) {
      try {
        await refreshNearby();
      } catch (_) {}
      notifyListeners();
    }
  }

  /// Gebiete vom Server (still im Hintergrund). Ändert sich etwas, wird neu
  /// geprüft, ob man drin ist.
  Future<void> _refreshRegions() async {
    try {
      final wasOutside = outsideRegion;
      if (await Regions.apply(await api.regions())) {
        final d = device;
        if (d != null) _setDevice(d.$1, d.$2);
        if (wasOutside && !outsideRegion) unawaited(refreshNearby().catchError((_) {}));
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> joinWaitlist({required String city, String? email, bool push = false}) => api.joinWaitlist(
        city: city,
        email: email,
        push: push,
        lat: device?.$1,
        lng: device?.$2,
      );

  bool loading = false;
  String? error;

  final Map<String, LoclSpot> _spots = {};
  final Map<String, PlaceInfo> _info = {};
  final Map<String, PlaceInfo> _fullInfo = {};
  List<String> _nearbyIds = [];
  // ---------------------------------------------------- Bots ausblenden
  // Der Test-Schalter "App voll / App leer" ist raus (Belal 15.12.).
  // demoHidden bleibt nur als Haken für Tests; in der App immer false.
  bool demoHidden = false;
  Set<String> _demoIds = {};
  bool _isBot(LoclPerson p) => p.isDemo || _demoIds.contains(p.id);
  bool hideBot(LoclPerson p) => demoHidden && _isBot(p);

  @visibleForTesting
  Future<void> setDemoHidden(bool hide) async {
    demoHidden = hide;
    if (hide && _demoIds.isEmpty) {
      try {
        _demoIds = await api.demoUserIds();
      } catch (e) {
        debugPrint('LoclStore.demoUserIds: $e');
      }
    }
    notifyListeners();
  }

  /// Wer früher "App leer" gewählt hatte, sieht ab jetzt wieder alles.
  Future<void> _dropDemoSwitch() async {
    (await SharedPreferences.getInstance()).remove('test_demo_hidden');
  }

  List<LoclMoment> _moments = [];
  List<LoclMoment> get moments => demoHidden ? [for (final m in _moments) if (!_isBot(m.author)) m] : _moments;
  set moments(List<LoclMoment> v) => _moments = v;
  /// Alle geladenen Events; [events] lässt ungeliebte Event-Arten weg
  /// (Belal 16.12.: wer keine Weihnachtsmärkte mag, sieht sie nicht überall).
  List<LoclEvent> _allEvents = [];
  List<LoclEvent>? _visibleEvents;
  List<LoclEvent> get events {
    final test = eventKindOf;
    if (hiddenEventKinds.isEmpty || test == null) return _allEvents;
    return _visibleEvents ??= [for (final e in _allEvents) if (!hiddenEventKinds.contains(test(e))) e];
  }

  set events(List<LoclEvent> v) {
    _allEvents = v;
    _visibleEvents = null;
  }

  /// Ordnet ein Event seiner Art zu (setzt die App, siehe EventKind.of).
  String Function(LoclEvent)? eventKindOf;
  Set<String> hiddenEventKinds = {};
  static const _hiddenKindsKey = 'hidden_event_kinds';

  Future<void> setEventKindHidden(String kind, bool hidden) async {
    hidden ? hiddenEventKinds.add(kind) : hiddenEventKinds.remove(kind);
    _visibleEvents = null;
    notifyListeners();
    (await SharedPreferences.getInstance()).setStringList(_hiddenKindsKey, hiddenEventKinds.toList());
    _syncTaste();
  }

  void _syncTaste() => unawaited(api.saveTaste({
        'hidden_event_kinds': hiddenEventKinds.toList()..sort(),
        'cuisines': cuisinesLiked.toList()..sort(),
        'interests': tasteInterests.toList()..sort(),
      }).catchError((_) {}));

  /// Geschmack vom Server übernehmen (z. B. neues Gerät), falls lokal leer.
  Future<void> pullTaste() async {
    final t = await api.savedTaste();
    if (t == null) return;
    List<String> l(String k) => [for (final x in (t[k] as List? ?? const [])) '$x'];
    if (hiddenEventKinds.isEmpty) hiddenEventKinds = l('hidden_event_kinds').toSet();
    if (cuisinesLiked.isEmpty) cuisinesLiked = l('cuisines').toSet();
    if (tasteInterests.isEmpty) tasteInterests = l('interests').toSet();
    _visibleEvents = null;
    notifyListeners();
  }

  LoclPerson? me;
  Set<String> following = {};
  Set<String> saved = {};
  Set<String> myEventIds = {};
  Set<String> myInterestedEventIds = {};
  Set<String> visited = {};
  List<LoclList> myLists = [];
  List<LoclList> followedLists = [];
  List<LoclList> _forYouLists = [];
  List<LoclList> get forYouLists {
    final l = demoHidden ? [for (final l in _forYouLists) if (!_isBot(l.owner)) l] : _forYouLists;
    return _personalLists(l);
  }

  /// Personalisierung (16.12.): Listen, deren Orte zu dir passen, nach vorne.
  /// Die Server-Reihenfolge (Likes, Frische) zählt weiter mit.
  List<LoclList> _personalLists(List<LoclList> l) {
    if (taste.isEmpty || l.length < 2) return l;
    final key = (version, l.length, identical(l, _forYouLists));
    if (_listsMemo?.$1 == key) return _listsMemo!.$2;
    final n = l.length;
    final sc = <String, double>{
      for (var i = 0; i < n; i++) l[i].id: (1 - i / (n - 1)) * 10 + taste.fitList(l[i], spot) * TasteWeights.lists,
    };
    final out = [...l]..sort((a, b) => sc[b.id]!.compareTo(sc[a.id]!));
    _listsMemo = (key, out);
    return out;
  }

  ((int, int, bool), List<LoclList>)? _listsMemo;
  set forYouLists(List<LoclList> v) => _forYouLists = v;
  List<LoclGroup> myGroups = [];
  List<LoclGroup> _publicGroups = [];
  /// Gruppen "Nur für Frauen" nur zeigen, wenn man Frau angegeben hat
  /// (sonst kann man ohnehin nicht beitreten; Simulator-Test 14.12.).
  List<LoclGroup> get publicGroups => [
        for (final g in _publicGroups)
          if (!(demoHidden && _demoIds.contains(g.ownerId)) && (!g.womenOnly || gender == 'female')) g
      ];

  /// Privat, nur für "Nur für Frauen" (user_private.gender).
  String? gender;
  set publicGroups(List<LoclGroup> v) => _publicGroups = v;
  Set<String> interests = {'Kaffee', 'Picknick & Park', 'Wein & Drinks'};
  TripPlan? lastTrip;

  StreamSubscription<void>? _authSub;

  bool get signedIn => api.userId != null;

  /// Altersprüfung: unknown = noch nicht geladen oder nicht prüfbar (dann kein Sperrbildschirm),
  /// needed = Geburtsdatum fehlt, adult = ab 18, minor = unter 18.
  AgeStatus age = AgeStatus.unknown;

  static bool isAdultOn(DateTime birth, DateTime today) {
    final eighteen = DateTime(birth.year + 18, birth.month, birth.day);
    return !eighteen.isAfter(DateTime(today.year, today.month, today.day));
  }

  Future<void> _loadAge() async {
    if (api.userId == null) {
      age = AgeStatus.unknown;
      return;
    }
    try {
      final b = await api.birthdate();
      age = b == null ? AgeStatus.needed : (isAdultOn(b, DateTime.now()) ? AgeStatus.adult : AgeStatus.minor);
    } catch (e) {
      debugPrint('LoclStore: Alter: $e');
      age = AgeStatus.unknown;
    }
  }

  Future<void> setBirthdate(DateTime date) async {
    await api.setBirthdate(date);
    age = isAdultOn(date, DateTime.now()) ? AgeStatus.adult : AgeStatus.minor;
    notifyListeners();
  }
  String? get userId => api.userId;

  // ---------- Profil-Zahlen + Level (Belal 14.12.) ----------
  final Map<String, ProfileStats> _stats = {};
  final Set<String> _statsWanted = {};
  Timer? _statsTimer;

  /// Zahlen einer Person; lädt gebündelt nach. Ohne Server-Zahlen Level 1.
  ProfileStats statsOf(String id) {
    final local = id == userId ? _myLocalStats : const ProfileStats();
    final known = _stats[id];
    if (known == null && userId != null && !_statsWanted.contains(id)) {
      _statsWanted.add(id);
      _statsTimer ??= Timer(const Duration(milliseconds: 60), _loadStats);
    }
    return known == null ? local : known.atLeast(local);
  }

  ProfileStats get _myLocalStats => ProfileStats(
        moments: _moments.where((m) => m.author.id == userId).length,
        activities: _meetups.where((m) => joinedMeetup(m) && (m.startsAt?.isBefore(DateTime.now()) ?? true)).length,
        visits: visited.length,
      );

  Future<void> _loadStats() async {
    _statsTimer = null;
    final ids = _statsWanted.where((id) => !_stats.containsKey(id)).toList();
    if (ids.isEmpty) return;
    try {
      _stats.addAll(await api.profileStats(ids));
      for (final id in ids) {
        _stats.putIfAbsent(id, () => const ProfileStats());
      }
      notifyListeners();
    } catch (_) {
      // RPC noch nicht da: still bei Level 1 bzw. lokalen Zahlen bleiben.
      for (final id in ids) {
        _stats[id] = const ProfileStats();
      }
    }
  }

  /// Nach eigenem Moment/Aktivität neu laden.
  void refreshMyStats() {
    if (userId == null) return;
    _stats.remove(userId);
    _statsWanted.remove(userId);
    statsOf(userId!);
  }

  // ---------- Lesen ----------
  LoclSpot? spot(String id) {
    final s = _spots[id];
    return s == null || s.isBlocked ? null : s;
  }
  List<LoclSpot> get nearby => [for (final id in _nearbyIds) if (_spots[id] != null && !_spots[id]!.isBlocked) _spots[id]!];
  List<LoclSpot> get namedNearby => nearby.where((s) => s.hasName).toList();

  /// Momente gruppiert nach Spot, neueste zuerst.
  Map<String, List<LoclMoment>> get momentsBySpot {
    final out = <String, List<LoclMoment>>{};
    for (final m in moments) {
      if (m.expiresAt.isAfter(now)) (out[m.spotId] ??= []).add(m);
    }
    return out;
  }

  /// Events an einem Tag; mehrtägige (Märkte, Wiesn) an jedem Tag, an dem sie offen sind.
  List<LoclEvent> eventsOn(DateTime day) => events.where((e) => e.runsOn(day)).toList();

  /// Für kleine UI-Zustände außerhalb des Stores (z. B. "Ich bin da").
  void touch() => notifyListeners();

  bool isGoing(String eventId) => myEventIds.contains(eventId);
  bool isInterested(String eventId) => myInterestedEventIds.contains(eventId);
  bool isSaved(String spotId) => saved.contains(spotId);

  /// Gesehene Momente (nur auf dem Gerät, wie bei Storys üblich).
  Set<String> seenMoments = {};
  static const _seenKey = 'seen_moments';
  bool isSeen(String momentId) => seenMoments.contains(momentId);
  Future<void> loadSeen() async {
    final prefs = await SharedPreferences.getInstance();
    seenMoments = (prefs.getStringList(_seenKey) ?? const []).toSet();
    tasteInterests = (prefs.getStringList(_tasteKey) ?? const []).toSet();
    cuisinesLiked = (prefs.getStringList(_cuisineKey) ?? const []).toSet();
    hiddenEventKinds = (prefs.getStringList(_hiddenKindsKey) ?? const []).toSet();
    _visibleEvents = null;
    for (final e in prefs.getStringList(_hereNoKey) ?? const <String>[]) {
      final i = e.lastIndexOf('|');
      if (i > 0) _hereNo[e.substring(0, i)] = int.tryParse(e.substring(i + 1)) ?? 0;
    }
  }

  /// "Bist du hier?" mit Nein beantwortet: am selben Spot 24 h nicht mehr
  /// fragen, an keinem Spot 3 h lang. Bleibt über App-Neustarts erhalten.
  final Map<String, int> _hereNo = {};
  static const _hereNoKey = 'here_no';
  bool mayAskHere(String spotId) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final last = _hereNo.values.fold<int>(0, (a, b) => b > a ? b : a);
    if (nowMs - last < const Duration(hours: 3).inMilliseconds) return false;
    final mine = _hereNo[spotId];
    return mine == null || nowMs - mine > const Duration(hours: 24).inMilliseconds;
  }

  void declineHere(String spotId) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _hereNo[spotId] = nowMs;
    _hereNo.removeWhere((_, t) => nowMs - t > const Duration(days: 2).inMilliseconds);
    SharedPreferences.getInstance().then((p) => p.setStringList(_hereNoKey, [for (final e in _hereNo.entries) '${e.key}|${e.value}']));
    notifyListeners();
  }

  void markSeen(String momentId) {
    if (!seenMoments.add(momentId)) return;
    // Nur die letzten 500 merken (Momente leben 24 h).
    final list = seenMoments.toList();
    if (list.length > 500) seenMoments = list.sublist(list.length - 500).toSet();
    SharedPreferences.getInstance().then((p) => p.setStringList(_seenKey, seenMoments.toList()));
    notifyListeners();
  }
  bool isFollowing(String personId) => following.contains(personId);
  bool isMember(String groupId) => myGroups.any((g) => g.id == groupId);
  bool followsList(String listId) => followedLists.any((l) => l.id == listId);

  /// Heute schon eingecheckt (in dieser App-Sitzung).
  final Set<String> _checkedInToday = {};
  bool hasVisitedToday(String spotId) => _checkedInToday.contains(spotId);

  /// Einchecken + als besucht markieren.
  Future<void> checkInHere(LoclSpot s) async {
    await api.checkIn(s.id);
    _checkedInToday.add(s.id);
    if (!visited.contains(s.id)) await toggleVisited(s.id);
    notifyListeners();
  }

  // ---------- Laden ----------
  /// Alle bekannten Spots mit Ort (für die Karte).
  List<LoclSpot> get located {
    final chains = chainLike;
    // Orte mit Event zählen immer (Belal 13.12.: Events gehören auf die Karte),
    // auch wenn Google sie keiner unserer Arten zuordnet (Plätze, Hallen).
    final eventSpots = {for (final e in events) e.spotId};
    return _spots.values
        .where((s) => s.lat != null && (s.category != 'other' || eventSpots.contains(s.id)) && !s.isBlocked && !s.isJunk && !chains.contains(s.info?.name.toLowerCase()))
        .toList();
  }

  /// Namen, die mindestens 3-mal vorkommen, gelten als Kette (Belal 13.12.:
  /// Ketten ganz raus, nur über die Suche auffindbar).
  Set<String> get chainLike {
    final n = <String, int>{};
    for (final s in _spots.values) {
      final name = s.info?.name.toLowerCase();
      if (name != null && name.length > 2) n[name] = (n[name] ?? 0) + 1;
    }
    return {for (final e in n.entries) if (e.value >= 3) e.key};
  }


  /// Lädt Spots rund um einen Kartenausschnitt nach.
  Future<void> exploreArea(double la, double ln) async {
    if (!regionCovers(la, ln)) return;
    try {
      final spots = await api.spotsNearby(la, ln, radius: 1500);
      for (final s in spots) {
        s.distanceKm = s.lat == null ? null : distanceKm(lat, lng, s.lat!, s.lng!);
        _remember(s);
      }
      // Genug Namen laden, damit die Karte 8-12 Orte zeigen kann.
      spots.sort((a, b) => distanceKm(la, ln, a.lat ?? la, a.lng ?? ln).compareTo(distanceKm(la, ln, b.lat ?? la, b.lng ?? ln)));
      await ensureInfo(spots.take(20).toList(), prefetch: true);
      notifyListeners();
    } catch (e) {
      debugPrint('LoclStore.exploreArea: $e');
    }
  }

  /// "Hier schauen" auf der großen Karte (Belal 14.12.): lädt genau den
  /// sichtbaren Ausschnitt. Google-Suche so groß wie der Ausschnitt (nicht
  /// fest 1,5 km), Namen und Bewertungen zuerst für Ziel-Orte, danach die
  /// Titelbilder der besten. Erst wenn alles da ist, kommt die Antwort, damit
  /// die Karte alle Pins auf einmal zeigen kann.
  Future<void> loadBox(double south, double west, double north, double east) async {
    final la = (south + north) / 2, ln = (west + east) / 2;
    // Außerhalb des Gebiets nichts laden (keine Google-Kosten).
    if (!regionCovers(la, ln)) return;
    bool inBox(LoclSpot s) => s.lat != null && s.lat! >= south && s.lat! <= north && s.lng! >= west && s.lng! <= east;
    try {
      // Halbe Diagonale = Kreis, der den Ausschnitt gerade abdeckt.
      final r = (distanceKm(south, west, north, east) * 500).round().clamp(400, 5000);
      final spots = await api.spotsNearby(la, ln, radius: r);
      for (final s in spots) {
        s.distanceKm = s.lat == null ? null : distanceKm(lat, lng, s.lat!, s.lng!);
        _remember(s);
      }
      final box = _spots.values.where(inBox).where((s) => !s.isBlocked).toList();
      // Ohne Bewertung weiß man noch nicht, was gut ist: zuerst Ziel-Arten
      // (Bar, Café, Kultur, Club, Draußen) laden, Restaurants danach.
      int kind(LoclSpot s) => switch (s.category) {
            'bar' || 'cafe' || 'culture' || 'nightlife' || 'outdoor' || 'sport' => 0,
            'food' => 1,
            _ => 2,
          };
      double d(LoclSpot s) => distanceKm(la, ln, s.lat!, s.lng!);
      box.sort((a, b) => kind(a) != kind(b) ? kind(a).compareTo(kind(b)) : d(a).compareTo(d(b)));
      await ensureInfo(box.take(24).toList(), max: 24);
      // Titelbilder der besten (die Karte zeigt ruhige Orte nur mit Foto).
      final best = box.where((s) => s.hasName && !s.isJunk && !s.needsLife).toList()
        ..sort((a, b) => destinationScore(b).compareTo(destinationScore(a)));
      await ensureCovers(best.take(12).toList()).timeout(const Duration(seconds: 4), onTimeout: () {});
    } catch (e) {
      debugPrint('LoclStore.loadBox: $e');
    }
    notifyListeners();
  }

  /// Alle bekannten Spots bis [km] um mich aus der Datenbank (für die
  /// Auto-Reichweite im Feed). Einmal pro Reichweite und Sitzung.
  final Set<int> _areaLoaded = {};
  Future<void> loadArea(double km) async {
    if (!hasLocation || !_areaLoaded.add(km.round())) return;
    try {
      final spots = await api.spotsInArea(lat, lng, km);
      for (final s in spots) {
        s.distanceKm = s.lat == null ? null : distanceKm(lat, lng, s.lat!, s.lng!);
        _remember(s);
      }
      notifyListeners();
    } catch (e) {
      _areaLoaded.remove(km.round());
      debugPrint('LoclStore.loadArea: $e');
    }
  }

  /// Beliebt in deiner Stadt: größerer Umkreis, nach dale-Ranking und Jahreszeit,
  /// unabhängig von der Entfernung.
  List<LoclSpot> cityTop = [];

  /// Münchner Top Spots (Tabelle top_spots, Belal 15.12.): id -> (Rang, Kategorie).
  /// Einmal pro Sitzung geladen; die Orte selbst kommen gleich mit, damit sie
  /// in Entdecken und im Home-Blatt auftauchen, auch wenn die Umgebungs-Abfrage
  /// sie nicht liefert.
  Map<String, (int, String)> _top = const {};
  Set<String> _curatedTop = const {};
  Future<void>? _topRun;

  Future<void> loadTopSpots() => _topRun ??= _loadTopSpots();

  Future<void> _loadTopSpots() async {
    try {
      final rows = await api.topSpots();
      // Bestenliste je Viertel (monatlich aus Google-Bewertungen). Steht ein
      // Ort in beiden Listen, zählt der bessere Rang.
      final local = await api.localTop().catchError((_) => <(String, int, String)>[]);
      if (rows.isEmpty && local.isEmpty) return;
      final top = <String, (int, String)>{};
      for (final r in [...rows, ...local]) {
        final had = top[r.$1];
        if (had == null || r.$2 < had.$1) top[r.$1] = (r.$2, r.$3);
      }
      _top = top;
      _curatedTop = {for (final r in rows) r.$1};
      for (final s in _spots.values) {
        final t = _top[s.id];
        if (t != null) {
          s.topRank = t.$1;
          s.topCategory = t.$2;
        }
      }
      final missing = _top.keys.where((id) => !_spots.containsKey(id)).toList();
      if (missing.isNotEmpty) {
        for (var i = 0; i < missing.length; i += 200) {
          for (final s in await api.spotsByIds(missing.skip(i).take(200).toList())) {
            _remember(s);
          }
        }
      }
      // Orte aus der Bestenliste ohne eigenen Namen (nur Google-ID): Namen für
      // die nächsten laden, damit sie im Home auftauchen können.
      final unnamed = [for (final id in _top.keys) if (_spots[id] case final s? when !s.hasName && (s.distanceKm ?? 99) <= 3) s]
        ..sort((a, b) => (a.distanceKm ?? 99).compareTo(b.distanceKm ?? 99));
      if (unnamed.isNotEmpty) await ensureInfo(unnamed.take(30).toList(), prefetch: true);
      notifyListeners();
    } catch (e) {
      _topRun = null;
      debugPrint('LoclStore.loadTopSpots: $e');
    }
  }

  /// Vorsprung für Top Spots in den Top-Listen (unabhängig von Google-Sternen,
  /// die bei OSM-Orten nur geschätzt sind). Rang 1 bekommt am meisten.
  double _topBoost(LoclSpot s) => s.isTop ? math.max(3.0, 8 - s.topRank! * 0.15) : 0;

  /// Dieselbe Auswahl auf der Karte wie in den Listen (Belal 15.12.): Top
  /// Spots und Bestenliste je Viertel vorne, Parks und Sehenswürdigkeiten
  /// (vor allem im Winter) hinten.
  double mapBoost(LoclSpot s) => _topBoost(s) + sightseeingWeight(s, now);

  /// Letzter Lauf von [loadCityTop] aus [load] (Tests warten darauf).
  Future<void>? cityTopRun;

  Future<void> loadCityTop() async {
    await loadTopSpots();
    try {
      // Google-Suche reicht nur 5 km weit; für "Ganze Stadt" zusätzlich alle
      // schon bekannten Spots bis 25 km aus der eigenen Datenbank.
      final spots = [
        ...await api.spotsNearby(lat, lng, radius: 5000),
        ...await api.spotsInArea(lat, lng, 25).catchError((_) => <LoclSpot>[]),
      ];
      for (final s in spots) {
        s.distanceKm = s.lat == null ? null : distanceKm(lat, lng, s.lat!, s.lng!);
        _remember(s);
      }
      final pool = {for (final s in [...spots, ..._spots.values]) s.id: _spots[s.id] ?? s}.values
          .where((s) => s.category != 'other' && (s.distanceKm ?? 0) <= 25).toList();
      final m = now.month;
      final summer = m >= 5 && m <= 9;
      final winter = m == 12 || m <= 2;
      double season(LoclSpot s) => switch (s.category) {
            'outdoor' => summer ? 3 : winter ? -1 : 1,
            'culture' => winter ? 2 : 0,
            'cafe' => winter ? 1 : 0,
            'bar' => summer ? 1 : 0.5,
            _ => 0,
          };
      pool.sort((a, b) => (daleScore(b) + season(b)).compareTo(daleScore(a) + season(a)));
      cityTop = pool.take(30).toList();
      await ensureInfo(cityTop.take(12).toList(), prefetch: true);
    } catch (e) {
      debugPrint('LoclStore.loadCityTop: $e');
    }
    notifyListeners();
  }

  /// Vorzeige-Orte für Beispiele in Einführung und Onboarding (Belal 15.12.:
  /// "wirklich das Beste, niemals so kleine Sachen"). Nur gute, bekannte
  /// Orte (ab 1.000 Bewertungen), nach Ziel-Güte; nichts Neues geladen.
  List<LoclSpot> showcaseSpots({int n = 4}) {
    final good = _spots.values.where((s) => s.hasName && !s.isJunk && !s.isVenue && !s.isBlocked && isGoodPlace(s)).toList()
      ..sort((a, b) => destinationScore(b).compareTo(destinationScore(a)));
    final famous = good.where((s) => (s.info?.ratingCount ?? 0) >= 1000).toList();
    return (famous.length >= 2 ? famous : good).take(n).toList();
  }

  /// Automatische Stadt-Liste einer Kategorie ("Top Kaffee in deiner Stadt"):
  /// alle bekannten Orte bis 25 km, nach dale-Ranking, ohne Kino/Theater.
  List<LoclSpot> cityList(String category, {int n = 10, double maxKm = 25, double minKm = 0, bool walk = false}) {
    final pool = _spots.values
        .where((s) => s.category == category &&
            (s.distanceKm ?? (maxKm < 25 ? 99 : 0)) <= maxKm &&
            (minKm <= 0 || (s.distanceKm ?? 0) > minKm) &&
            !s.isVenue && !s.isJunk && s.hasName && !isDismissed(s.id) &&
            // Belal 14.12.: bei Draußen nur Größeres (keine Mini-Grünflächen,
            // Spielplätze): bekannte Orte mit vielen Bewertungen.
            (category != 'outdoor' || ((s.info?.ratingCount ?? 0) >= 300 && s.info?.type != 'playground')))
        .toList()
      // Umgebung: Nähe zählt stark (jeder km kostet deutlich), Stadt: gar nicht.
      // Belal 13.12.: Anzahl der Bewertungen zählt am meisten, dann Sterne,
      // dazu etwas Leben bei dale. Entfernung nur leicht.
      ..sort((a, b) {
        final w = category == 'outdoor' ? 0.05 : (walk ? (maxKm <= 2 ? 0.8 : 0.5) : (maxKm <= 2 ? 0.8 : 0.05));
        // Reine Anschau-Orte (Kirche, Denkmal) rutschen nach hinten.
        double sc(LoclSpot s) => topScore(s) + _topBoost(s) + daleScore(s) * 0.3 - (s.distanceKm ?? maxKm) * w + math.min(0.0, s.doFit(12)) +
            taste.fitSpot(s) * TasteWeights.discover + socialScore('spot', s.id);
        return sc(b).compareTo(sc(a));
      });
    if (maxKm > 2 && minKm <= 0 && !walk) {
      // Mit dem Auto: höchstens 2 Orte, die man auch zu Fuß erreicht, damit
      // sich die Listen spürbar unterscheiden (Belal 13.12.).
      final near = pool.where((s) => (s.distanceKm ?? 99) <= 1.6).take(2).toSet();
      return [...pool.where((s) => near.contains(s) || (s.distanceKm ?? 99) > 1.6)].take(n).toList();
    }
    return pool.take(n).toList();
  }

  /// Wie weit "in der Nähe" an diesem Punkt reicht (Belal 16.12.): in dichten
  /// Vierteln liegen viele gute Läden auf engem Raum, am Stadtrand braucht es
  /// mehr Umkreis. Der Umkreis wächst, bis genug wirklich gute Orte (Top Spots
  /// und Bestenliste des Viertels) darin liegen, höchstens 6 km.
  double reachKm(double la, double ln, {String? category, int want = 10}) {
    final d = [
      for (final s in _spots.values)
        if (s.isTop && s.lat != null && s.lng != null && s.hasName && (category == null || s.category == category))
          distanceKm(la, ln, s.lat!, s.lng!),
    ];
    for (final km in const [0.8, 1.2, 1.6, 2.5, 3.75]) {
      if (d.where((x) => x <= km).length >= want) return km;
    }
    return 6;
  }

  /// Beste Orte einer Kategorie rund um einen Punkt (Home-Filter, Belal
  /// 15.12.): gleiche Rangfolge wie die Top Spots in Entdecken, der Umkreis
  /// wächst, bis mindestens [n] Orte da sind. Offene Orte stehen vorne.
  List<LoclSpot> bestNear(String category, double la, double ln, {int n = 8}) {
    final now = this.now;
    final all = <(LoclSpot, double)>[
      for (final s in _spots.values)
        if (s.category == category && s.lat != null && s.lng != null && s.hasName && !s.isVenue && !s.isJunk && !isDismissed(s.id) &&
            !(category == 'outdoor' && s.info?.type == 'playground'))
          (s, distanceKm(la, ln, s.lat!, s.lng!)),
    ];
    // Mindestens so weit, dass einige wirklich gute Orte der Kategorie
    // dabei sind; dann weiter, bis genug Orte da sind.
    final reach = reachKm(la, ln, category: category, want: 4);
    var out = <(LoclSpot, double)>[];
    for (final km in const [1.2, 2.0, 3.5, 6.0, 12.0, 25.0]) {
      if (km < reach && km < 6.0) continue;
      out = all.where((x) => x.$2 <= km).toList();
      if (out.length >= n) break;
    }
    double sc((LoclSpot, double) x) =>
        topScore(x.$1) + _topBoost(x.$1) + daleScore(x.$1) * 0.3 - x.$2 * 0.4 + math.min(0.0, x.$1.doFit(now.hour)) +
        ((openMinutesLeft(x.$1, now) ?? 0) >= 60 ? 2 : 0) +
        taste.fitSpot(x.$1) * TasteWeights.discover + socialScore('spot', x.$1.id);
    out.sort((a, b) => sc(b).compareTo(sc(a)));
    return [for (final x in out.take(n)) x.$1];
  }

  /// Home ohne Filter (Belal 17.12.: "mit Filter kommen bessere Ergebnisse"):
  /// die besten Orte ALLER Kategorien mit derselben Bewertung wie die Filter
  /// ([bestNear]), höchstens [perCat] je Kategorie, Geschlossenes nach hinten.
  List<LoclSpot> bestMix(double la, double ln, {int n = 10, int perCat = 3, Set<String> skip = const {}}) {
    final now = this.now;
    final scored = <(LoclSpot, double)>[];
    for (final cat in const ['cafe', 'food', 'bar', 'nightlife', 'culture', 'sport', 'outdoor']) {
      for (final s in bestNear(cat, la, ln, n: 6)) {
        if (skip.contains(s.id)) continue;
        final d = distanceKm(la, ln, s.lat!, s.lng!);
        final open = openMinutesLeft(s, now);
        // Jetzt zu (oder gleich zu): nicht vorne in "Heute".
        final shut = open == null || open < 45 ? (cat == 'outdoor' ? 0.0 : 4.0) : 0.0;
        final sc = topScore(s) + _topBoost(s) + daleScore(s) * 0.3 - d * 0.4 + s.doFit(now.hour) * 0.6 + ((open ?? 0) >= 60 ? 2 : 0) - shut +
            taste.fitSpot(s) * TasteWeights.discover + socialScore('spot', s.id);
        scored.add((s, sc));
      }
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    final perC = <String, int>{};
    final out = <LoclSpot>[];
    final seen = <String>{};
    for (final (s, _) in scored) {
      if (out.length >= n) break;
      if (!seen.add(s.id)) continue;
      if ((perC[s.category] ?? 0) >= perCat) continue;
      perC[s.category] = (perC[s.category] ?? 0) + 1;
      out.add(s);
    }
    return out;
  }

  /// Top-Listen immer voll (Belal: "immer 10"): fehlen Orte, holt dale per
  /// Google-Textsuche gute Orte der Kategorie im gewählten Umkreis nach.
  final Set<String> _topAsked = {};
  static const _topQueries = {
    'cafe': ['Café', 'Specialty Coffee'],
    'outdoor': ['Park', 'See', 'Badesee', 'Ausflugsziel', 'Aussichtspunkt'],
    'sport': ['Bouldern', 'Bowling'],
    'bar': ['Bar', 'Cocktailbar'],
    'food': ['Restaurant', 'Brunch'],
    'culture': ['Theater', 'Comedy Club', 'Kino'],
    'nightlife': ['Club', 'Livemusik'],
  };

  Future<void> loadTopList(String category, double km, {double minKm = 0}) async {
    if (!hasLocation || cityList(category, maxKm: km, minKm: minKm).length >= 10) return;
    if (!_topAsked.add('$category:${km.round()}')) return;
    final found = <LoclSpot>[];
    for (final q in _topQueries[category] ?? const <String>[]) {
      try {
        final res = await api.searchPlaces(q, lat, lng, radiusKm: km);
        for (final s in res) {
          // Ohne Kurz-Info merken, damit ensureInfo die Bewertung nachlädt.
          s.info = null;
          if (!_spots.containsKey(s.id)) _remember(s);
          found.add(_spots[s.id]!);
        }
      } catch (e) {
        debugPrint('LoclStore.loadTopList: $e');
      }
      if (cityList(category, maxKm: km, minKm: minKm).length >= 10) break;
    }
    await ensureInfo(found);
    notifyListeners();
  }

  /// Offene "Wer kommt mit?"-Treffen in der Nähe (bis 3 km).
  List<LoclMeetup> _meetups = [];
  /// Alle Aktivitäten. Belal 14.12.: Gesuche sind normale Aktivitäten
  /// (mit "Ich wähle aus"), kein eigener Bereich mehr.
  List<LoclMeetup> get meetups => [for (final m in _meetups) if (!(demoHidden && _isBot(m.host))) m];
  set meetups(List<LoclMeetup> v) => _meetups = v;

  /// Alle aktiven Gesuche (nicht nur in der Nähe), für "Alle Gesuche".
  List<LoclMeetup> _allMeetups = [];
  List<LoclMeetup> get allMeetups => [for (final m in _allMeetups) if (!(demoHidden && _isBot(m.host))) m];

  /// "Leute gesucht" (Belal 14.12.): Gesuche in Gruppen, alle geladenen.
  List<LoclMeetup> get gesuche => [for (final m in _allMeetups) if (m.isGesuch && !(demoHidden && _isBot(m.host))) m];

  bool requestedMeetup(LoclMeetup m) => m.requested.any((p) => p.id == userId);
  bool declinedMeetup(LoclMeetup m) => m.declined.any((p) => p.id == userId);

  Future<void> createGesuch({required LoclGroup group, required String activity, required String note, int? spotsNeeded, required bool picks, String? spotId}) async {
    await api.createMeetup(
        spotId: spotId, note: note, activity: activity, groupId: group.id, lat: lat, lng: lng, spotsNeeded: spotsNeeded, kind: 'gesuch', joinMode: picks ? 'pick' : 'open');
    await loadMeetups();
  }

  Future<void> updateGesuch(LoclMeetup m, {required String activity, required String note, int? spotsNeeded, required bool picks, String? spotId}) async {
    await api.updateMeetup(m.id,
        note: note, activity: activity, spotsNeeded: spotsNeeded, clearSpotsNeeded: spotsNeeded == null, joinMode: picks ? 'pick' : 'open', spotId: spotId, clearSpot: spotId == null);
    await loadMeetups();
  }

  Future<void> closeMeetup(LoclMeetup m) async {
    await api.closeMeetup(m.id);
    _allMeetups = [for (final x in _allMeetups) if (x.id != m.id) x];
    _meetups = [for (final x in _meetups) if (x.id != m.id) x];
    notifyListeners();
  }

  Future<void> deleteMeetup(LoclMeetup m) async {
    await api.deleteMeetup(m.id);
    _allMeetups = [for (final x in _allMeetups) if (x.id != m.id) x];
    _meetups = [for (final x in _meetups) if (x.id != m.id) x];
    notifyListeners();
  }

  /// Ersteller: Anfrage annehmen oder ablehnen.
  Future<void> decideRequest(LoclMeetup m, LoclPerson p, bool accept) async {
    await api.setJoinStatus(m.id, p.id, accept ? 'going' : 'declined');
    m.requested = [for (final x in m.requested) if (x.id != p.id) x];
    if (accept) {
      m.joiners = [...m.joiners, p];
    } else {
      m.declined = [...m.declined, p];
    }
    notifyListeners();
  }
  set allMeetups(List<LoclMeetup> v) => _allMeetups = v;

  /// Entfernung eines Gesuchs zu mir in km (null = unbekannt).
  double? meetupDistance(LoclMeetup m) {
    if (m.spotId != null) {
      final s = _spots[m.spotId];
      return s?.lat == null ? null : distanceKm(lat, lng, s!.lat!, s.lng!);
    }
    return m.areaLat == null ? null : distanceKm(lat, lng, m.areaLat!, m.areaLng!);
  }

  Future<void> loadMeetups() async {
    if (!signedIn) {
      meetups = [];
      return;
    }
    try {
      final all = await api.meetups();
      final missing = all.map((m) => m.spotId).whereType<String>().where((id) => !_spots.containsKey(id)).toSet().toList();
      if (missing.isNotEmpty) await fetchSpots(missing);
      final myGroupIds = myGroups.map((g) => g.id).toSet();
      bool near(LoclMeetup m) {
        if (m.spotId != null) {
          final s = _spots[m.spotId];
          return s != null && (s.lat == null || distanceKm(lat, lng, s.lat!, s.lng!) <= 3);
        }
        // Gesuch ohne Ort: in der Gegend (10 km) oder in einer meiner Gruppen.
        if (m.groupId != null && myGroupIds.contains(m.groupId)) return true;
        return m.areaLat != null && distanceKm(lat, lng, m.areaLat!, m.areaLng!) <= 10;
      }
      meetups = [for (final m in all) if (near(m) || m.host.id == userId) m];
      allMeetups = all;
      final withSpot = [for (final m in meetups) if (m.spotId != null && _spots[m.spotId] != null) _spots[m.spotId]!];
      await ensureInfo(withSpot);
      unawaited(ensureCovers(withSpot));
    } catch (e) {
      debugPrint('LoclStore: Treffen: $e');
    }
    notifyListeners();
  }

  /// Aktivitäten für Home und Karte: wer nur 1 Person sucht (z. B.
  /// Tanzpartner), steht nur unter Alle, in der Gruppe und am Ort (Belal 14.12.).
  List<LoclMeetup> get feedMeetups => [for (final m in meetups) if (m.spotsNeeded != 1 || m.host.id == userId) m];

  bool joinedMeetup(LoclMeetup m) => m.host.id == userId || m.joiners.any((p) => p.id == userId);

  bool interestedMeetup(LoclMeetup m) => m.interested.any((p) => p.id == userId);

  /// Bei "Ich wähle aus" zieht ein zweiter Tipp die Anfrage zurück.
  Future<void> toggleMeetup(LoclMeetup m) =>
      setMeetupStatus(m, m.joiners.any((p) => p.id == userId) || requestedMeetup(m) ? null : 'going');


  /// 'going', 'interested' oder null. Beides schließt sich aus.
  Future<void> setMeetupStatus(LoclMeetup m, String? status) async {
    await api.setMeetupStatus(m.id, status);
    tasteChanged();
    final others = m.joiners.where((p) => p.id != userId).toList();
    final otherInt = m.interested.where((p) => p.id != userId).toList();
    // Bei "Ich wähle aus" wird aus der Zusage eine Anfrage (DB-Trigger).
    if (m.picks && m.host.id != userId) {
      m.requested = [...m.requested.where((p) => p.id != userId), if (status == 'going' && me != null) me!];
      if (status == 'going') status = null;
    }
    m.joiners = [...others, if (status == 'going' && me != null) me!];
    m.interested = [...otherInt, if (status == 'interested' && me != null) me!];
    notifyListeners();
  }

  Future<void> createMeetup({String? spotId, DateTime? at, String? note, String? activity, String? groupId, String? eventId, int? spotsNeeded, List<int>? image, bool picks = false}) async {
    final imageUrl = image == null ? null : await api.uploadListMedia(image, 'image/jpeg');
    await api.createMeetup(spotId: spotId, startsAt: at, note: note, activity: activity, groupId: groupId, eventId: eventId, lat: lat, lng: lng,
        spotsNeeded: spotsNeeded, imageUrl: imageUrl, joinMode: picks ? 'pick' : 'open');
    await loadMeetups();
  }

  /// Gesuche einer Gruppe: direkt der Gruppe zugeordnet oder mit gleichem
  /// Interesse (z. B. Tennis-Gesuch in der Tennis-Community).
  List<LoclMeetup> meetupsForGroup(LoclGroup g) {
    final seen = <String>{};
    return [for (final m in [...meetups, ...allMeetups]) if (meetupFitsGroup(m, g) && seen.add(m.id)) m];
  }

  /// Passende Community zu einem Gesuch (eigene zuerst, dann öffentliche).
  LoclGroup? groupForMeetup(LoclMeetup m) {
    if (m.groupId != null) {
      for (final g in [...myGroups, ...publicGroups]) {
        if (g.id == m.groupId) return g;
      }
    }
    final mine = myGroups.map((g) => g.id).toSet();
    final cands = [...publicGroups.where((g) => !mine.contains(g.id)), ...myGroups].where((g) => meetupFitsGroup(m, g)).toList();
    return cands.isEmpty ? null : cands.first;
  }

  /// Meine Interessen (Profil).
  Set<String> get myInterests => {...?me?.interests};

  /// Wie gut passt etwas zu meinen Interessen (Anzahl Überschneidungen).
  int interestScore(Set<String> tags) => tags.intersection(myInterests).length;

  /// Für Gruppen-Vorschläge: eigene Interessen zählen doppelt, dazu, was zu
  /// den Lieblingsspots passt (Belal 16.12.: Gruppen passend zu den Spots).
  /// Personalisierung (16.12.): dazu, wie sehr die Themen der Gruppe zu den
  /// Kategorien passen, die du magst (Taste.fitTopics, 0–10).
  double groupScore(Set<String> tags) =>
      tags.intersection(myInterests).length * 2 + tags.intersection(tasteInterests).length + taste.fitTopics(tags) * TasteWeights.groups;

  /// Interessen aus den Lieblingsspots (Onboarding) und gewählte Küchen.
  Set<String> tasteInterests = {};
  Set<String> cuisinesLiked = {};
  static const _tasteKey = 'taste_interests';
  static const _cuisineKey = 'taste_cuisines';

  Future<void> toggleCuisine(String key) async {
    cuisinesLiked.contains(key) ? cuisinesLiked.remove(key) : cuisinesLiked.add(key);
    notifyListeners();
    (await SharedPreferences.getInstance()).setStringList(_cuisineKey, cuisinesLiked.toList());
    await _saveTasteInterests();
  }

  /// Im Onboarding erst nach der Erklärung nach dem Standort fragen.
  bool deferLocation = false;

  /// Eigener Standort live (Belal 13.12.: hing ein paar km daneben).
  /// Solange die App offen ist, folgt die Position dem GPS; nach ~400 m
  /// wird die Umgebung neu geladen.
  StreamSubscription<Position>? _posSub;
  (double, double)? _loadedAt;
  DateTime _lastReload = DateTime(2000);

  void startTracking() {
    // Nur mit echtem GPS (Tests geben einen eigenen Locator mit).
    if (_posSub != null || !identical(_locator, deviceLocation)) return;
    _loadedAt ??= (lat, lng);
    try {
      _posSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 30),
      ).listen(_onPosition, onError: (_) {});
    } catch (_) {}
  }

  void _onPosition(Position p) {
    final wasOutside = outsideRegion;
    final wasPreview = inPreview;
    _setDevice(p.latitude, p.longitude);
    // Jetzt im Gebiet angekommen: Vorschau aus, ab hier echter Standort.
    if (wasPreview && !awayFromRegion) unawaited(setPreview(false));
    if (outsideRegion || inPreview) {
      if (wasOutside != outsideRegion) notifyListeners();
      return;
    }
    if (wasOutside || wasPreview) _loadedAt = null;
    for (final s in _spots.values) {
      if (s.lat != null) s.distanceKm = distanceKm(lat, lng, s.lat!, s.lng!);
    }
    final from = _loadedAt;
    final t = DateTime.now();
    if (from == null || (distanceKm(from.$1, from.$2, lat, lng) > 0.4 && t.difference(_lastReload).inSeconds > 60)) {
      _loadedAt = (lat, lng);
      _lastReload = t;
      unawaited(refreshNearby().catchError((_) {}));
    }
    notifyListeners();
  }

  /// Standort (erneut) holen und die Umgebung neu laden.
  Future<bool> relocate() async {
    deferLocation = false;
    final loc = await _locator();
    if (loc != null) {
      _setDevice(loc.$1, loc.$2);
      _loadedAt = (lat, lng);
    }
    notifyListeners();
    // Ohne Standort wie bisher München zeigen; außerhalb lädt nichts.
    try {
      await refreshNearby();
    } catch (_) {}
    if (loc == null) return false;
    startTracking();
    notifyListeners();
    return true;
  }

  /// Belal 14.12. (Build 65): Nach der Anmeldung blieben Karte und Momente
  /// leer ("In der Nähe" statt Namen), weil die Umgebung vorher ohne Login
  /// geladen wurde (401) und die Namenssuche 5 Min pausierte. Jetzt wird
  /// nach dem Anmelden alles frisch geladen.
  bool _wasSignedIn = false;
  Future<void> _onAuthChanged() async {
    final now = signedIn;
    if (now && !_wasSignedIn) {
      _infoPauseUntil = null;
      _infoAsked.clear();
      _coverAsked.clear();
      try {
        await refreshNearby();
      } catch (e) {
        debugPrint('LoclStore: nach Login laden: $e');
      }
    }
    _wasSignedIn = now;
    await _loadUser();
  }

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    await _restorePrefs();
    await Regions.restore();
    unawaited(_refreshRegions());
    await _dropDemoSwitch();
    await loadSeen();
    if (signedIn) unawaited(pullTaste().catchError((_) {}));
    // Vor dem Abo setzen: sonst lädt das erste Anmelde-Ereignis alles doppelt.
    _wasSignedIn = signedIn;
    _authSub ??= api.authChanges.listen((_) => _onAuthChanged());
    final loc = deferLocation ? null : await _locator();
    if (loc != null) {
      _setDevice(loc.$1, loc.$2);
      _loadedAt = (lat, lng);
      startTracking();
    }
    _wasSignedIn = signedIn;
    // Performance (Belal 14.12.): Spots und eigene Daten gleichzeitig laden.
    await Future.wait([
      refreshNearby().catchError((Object e) {
        error = 'Laden hat nicht geklappt. Zieh nach unten, um es nochmal zu versuchen.';
        debugPrint('LoclStore.load: $e');
      }),
      _loadUser(),
    ]);
    loading = false;
    notifyListeners();
  }

  /// Senior-Check 14.12.: Beim Start lief das hier 4x gleichzeitig (load,
  /// Anmelde-Ereignis, Standort). Jetzt teilen sich alle denselben Lauf.
  Future<void>? _nearbyRun;
  Future<void> refreshNearby() => _nearbyRun ??= _refreshNearby().whenComplete(() => _nearbyRun = null);

  Future<void> _refreshNearby() async {
    // Ohne Anmeldung lehnt der Server ab (401): gar nicht erst fragen.
    if (!signedIn) return;
    // Belal 15.12.: außerhalb von München nichts laden (Warteliste, keine
    // Google-Kosten). Im Einstieg vor der Standortfrage ebenfalls warten:
    // relocate() lädt danach.
    if (outsideRegion || deferLocation) return;
    CachedClient.fresh();
    // Schnell zuerst: Spots direkt aus unserer Datenbank (ca. 0,3 s). Der
    // Abgleich mit Google über die Edge Function (1–2 s) läuft danach still
    // und ergänzt neue Spots. Nur wenn hier noch gar nichts bekannt ist,
    // warten wir auf die Funktion.
    final la = lat, ln = lng;
    var spots = await api.spotsInBox(la, ln, radius: 2000);
    if (spots.length < 10) {
      spots = await api.spotsNearby(la, ln, radius: 2000);
    } else {
      unawaited(_syncNearby(la, ln));
    }
    for (final s in spots) {
      s.distanceKm = s.lat == null ? null : distanceKm(lat, lng, s.lat!, s.lng!);
      _remember(s);
    }
    spots.sort((a, b) => (a.distanceKm ?? 99).compareTo(b.distanceKm ?? 99));
    _nearbyIds = [for (final s in spots) s.id];
    // Andrang alle 10 Min. nachladen (nur Zahlen + Gesichter), damit "Wird voll" ehrlich bleibt.
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      _liveTimer ??= Timer.periodic(const Duration(minutes: 10), (_) async {
        await _loadLive();
        notifyListeners();
      });
    }
    // Performance (Belal 14.12.): alles parallel statt erst Namen, dann den Rest.
    // Google-Kosten (Belal 14.12.): beim Start nur die 30 nächsten Spots, der
    // Rest kommt beim Scrollen oder auf der Karte.
    await Future.wait([
      ensureInfo(spots.take(20).toList(), prefetch: true).then(
            // Titelbilder der nächsten Orte gleich mitladen (kein Nachspringen).
            (_) => ensureCovers(spots.where((s) => s.hasName).take(12).toList()).timeout(const Duration(seconds: 4), onTimeout: () {}),
          ),
      _loadMoments(),
      _loadEvents(),
      _loadLive(),
      loadMeetups(),
      loadStats().catchError((_) {}),
    ]);
    unawaited(cityTopRun = loadCityTop());
    notifyListeners();
    unawaited(HomeWidgetSync.push(this));
    unawaited(PushService.touch());
    unawaited(HereService.sync(this));
    unawaited(syncFriendLocations());
    unawaited(loadActivity());
  }

  /// Google-Abgleich nach dem schnellen Start: neue Spots dazunehmen.
  Future<void> _syncNearby(double la, double ln) async {
    try {
      final fresh = await api.spotsNearby(la, ln, radius: 2000);
      final known = _nearbyIds.toSet();
      final added = [for (final s in fresh) if (!known.contains(s.id)) s];
      if (added.isEmpty) return;
      for (final s in added) {
        s.distanceKm = s.lat == null ? null : distanceKm(lat, lng, s.lat!, s.lng!);
        _remember(s);
      }
      final all = [for (final id in [..._nearbyIds, for (final s in added) s.id]) if (_spots[id] != null) _spots[id]!]
        ..sort((a, b) => (a.distanceKm ?? 99).compareTo(b.distanceKm ?? 99));
      _nearbyIds = [for (final s in all) s.id];
      await ensureInfo(added.take(10).toList());
      notifyListeners();
    } catch (e) {
      debugPrint('LoclStore._syncNearby: $e');
    }
  }

  /// "Gerade hier": Check-ins der letzten 2 Stunden pro Spot.
  Map<String, int> _live = {};
  /// Check-ins kennen wir nur als Zahl: im Test-Modus "leer" zählen sie nicht.
  Map<String, int> get live => demoHidden ? const {} : _live;
  set live(Map<String, int> v) => _live = v;

  /// Gesichter der Eingecheckten pro Spot (Belal 13.12.: wie im Mock).
  Map<String, List<LoclPerson>> _liveFaces = {};
  Map<String, List<LoclPerson>> get liveFaces => demoHidden
      ? {for (final e in _liveFaces.entries) e.key: [for (final p in e.value) if (!p.isDemo) p]}
      : _liveFaces;

  /// Echte Leute gerade da: Check-ins ohne dale-Team-Profile (Belal 15.12.:
  /// Zähler und Live-Effekte auf der Karte nur mit echten Signalen). Die
  /// Team-Profile kennen wir über ihre Gesichter (max. 5 pro Ort), das reicht,
  /// weil das Team pro Ort höchstens 1-2 Leute schickt.
  int realLive(String spotId) {
    final n = live[spotId] ?? 0;
    if (n == 0) return 0;
    final team = _liveFaces[spotId]?.where((p) => p.isDemo).length ?? 0;
    return n > team ? n - team : 0;
  }

  /// Check-ins (ohne Team) der letzten 30 Min. und der 90 Min. davor, vom
  /// Server. Grundlage für "wird gerade beliebter" gleich beim App-Start,
  /// auch ohne Verlauf in dieser Sitzung. Leer, solange die Funktion fehlt.
  Map<String, (int, int)> liveTrend = {};

  /// Frühere Check-in-Zahlen (Zeit, Zahlen) dieser Sitzung, für "Wird voll".
  /// Seit 15.12. ohne dale-Team (siehe [realLive]).
  final List<(DateTime, Map<String, int>)> _liveHistory = [];
  Timer? _liveTimer;

  /// Check-in-Zahl von vor 10–45 Minuten (älteste passende), sonst null.
  int? liveBefore(String spotId) {
    if (demoHidden) return null;
    final t = now;
    for (final (at, m) in _liveHistory) {
      final age = t.difference(at).inMinutes;
      if (age >= 10 && age <= 45) return m[spotId] ?? 0;
    }
    return null;
  }

  Future<void> _loadLive() async {
    final ids = _nearbyIds.take(100).toList();
    try {
      live = await api.liveCounts(ids);
    } catch (e) {
      debugPrint('LoclStore: Live: $e');
    }
    try {
      _liveFaces = await api.liveFaces(ids);
    } catch (e) {
      debugPrint('LoclStore: Gesichter: $e');
    }
    // Verlauf erst nach den Gesichtern: er merkt sich echte Leute ohne Team.
    _liveHistory
      ..add((now, {for (final id in _live.keys) id: realLive(id)}))
      ..removeWhere((e) => now.difference(e.$1).inMinutes > 50);
    try {
      liveTrend = await api.liveTrend(ids);
    } catch (e) {
      debugPrint('LoclStore: Trend: $e');
    }
  }

  /// Reihenfolge "Für dich": Freunde waren da > gerade was los
  /// (Momente, Check-ins) > Google-Bewertung, leicht nach Nähe gewichtet.
  /// Aktivität pro Spot für die Heatmap: aktive Momente + Check-ins der letzten 2 h.
  Map<String, int> get heat {
    final out = <String, int>{};
    momentsBySpot.forEach((id, m) => out[id] = m.length);
    live.forEach((id, n) => out[id] = (out[id] ?? 0) + n);
    return out;
  }

  /// Eigenes dale-Ranking. Google-Sterne nur als kleiner Startwert im
  /// Hintergrund, angezeigt werden sie nicht.
  double daleScore(LoclSpot s) {
    final bySpot = momentsBySpot;
    final moments = (bySpot[s.id] ?? const []).length;
    final friendMoments = (bySpot[s.id] ?? const []).where((m) => following.contains(m.author.id)).length;
    final rating = s.info?.rating ?? 0;
    final votes = s.info?.ratingCount ?? 0;
    final google = rating >= 4.6 && votes > 200 ? 1.5 : rating >= 4.3 ? 0.8 : 0.0;
    return moments * 3 + friendMoments * 4 + (live[s.id] ?? 0) * 2 + (visited.contains(s.id) ? 1 : 0)
        + (saved.contains(s.id) ? 1 : 0) + google;
  }


  List<LoclSpot> get forYou {
    final bySpot = momentsBySpot;
    double score(LoclSpot s) {
      final friendMoments = (bySpot[s.id] ?? const []).where((m) => following.contains(m.author.id)).length;
      final moments = (bySpot[s.id] ?? const []).length;
      final rating = s.info?.rating ?? 0;
      final dist = s.distanceKm ?? 3;
      return friendMoments * 6 + (visited.contains(s.id) ? -1 : 0) + moments * 3 + (live[s.id] ?? 0) * 2
          + (rating >= 4.5 ? 1.5 : rating >= 4.2 ? 0.8 : 0) - dist * 0.8;
    }
    final list = namedNearby;
    list.sort((a, b) => score(b).compareTo(score(a)));
    return list;
  }

  Future<void> _loadMoments() async {
    try {
      final list = await api.momentsNear(lat, lng, 3);
      await _attachMedia(list);
      final missing = list.map((m) => m.spotId).where((id) => !_spots.containsKey(id)).toSet().toList();
      await fetchSpots(missing);
      await ensureInfo([for (final m in moments) if (_spots[m.spotId] != null) _spots[m.spotId]!]);
    } catch (e) {
      debugPrint('LoclStore: Momente: $e');
    }
  }

  Future<void> _attachMedia(List<LoclMoment> list) async {
    Map<String, String> urls = {};
    try {
      urls = await api.mediaUrls(list.map((m) => m.mediaPath).toList());
    } catch (_) {}
    moments = [for (final m in list) m.withUrl(urls[m.mediaPath])];
  }

  /// Die Events sind einmal geladen (oder der Versuch ist vorbei). Für
  /// Bildschirme, die beim Start Events zeigen und bis dahin einen
  /// Platzhalter brauchen (Onboarding, Belal 15.12.).
  bool eventsLoaded = false;
  final Completer<void> _eventsDone = Completer<void>();
  Future<void> get eventsReady => _eventsDone.future;

  Future<void> _loadEvents() async {
    try {
      events = await api.eventsNear(lat, lng, 10);
      await fetchSpots(events.map((e) => e.spotId).where((id) => !_spots.containsKey(id)).toSet().toList());
      await ensureInfo([for (final e in events) if (_spots[e.spotId] != null) _spots[e.spotId]!]);
    } catch (e) {
      debugPrint('LoclStore: Events: $e');
    } finally {
      eventsLoaded = true;
      if (!_eventsDone.isCompleted) _eventsDone.complete();
    }
  }

  Future<void> _loadUser() async {
    await _loadAge();
    try {
      gender = api.userId == null ? null : await api.myGender();
    } catch (_) {}
    final uid = api.userId;
    if (uid == null) {
      me = null;
      following = {};
      saved = {};
      myEventIds = {};
      myInterestedEventIds = {};
      visited = {};
      myLists = [];
      followedLists = [];
      myGroups = [];
    } else {
      try {
        final results = await Future.wait([
          api.profile(uid),
          api.followingIds(),
          api.savedSpotIds(),
          api.myEventIds(),
          api.visitedSpotIds(uid),
          api.listsOf(uid),
          api.followedLists(),
          api.myGroups(),
        ]);
        me = results[0] as LoclPerson?;
        following = results[1] as Set<String>;
        saved = results[2] as Set<String>;
        myEventIds = results[3] as Set<String>;
        try {
          myInterestedEventIds = await api.myInterestedEventIds();
        } catch (_) {}
        visited = (results[4] as List<String>).toSet();
        myLists = results[5] as List<LoclList>;
        followedLists = results[6] as List<LoclList>;
        myGroups = results[7] as List<LoclGroup>;
      } catch (e) {
        debugPrint('LoclStore: Nutzerdaten: $e');
      }
    }
    try {
      // Senior-Check 14.12.: 44 öffentliche Listen, bei 30 fehlten 14.
      final lists = api.publicLists(limit: 80);
      final groups = api.publicGroups();
      forYouLists = await lists;
      publicGroups = await groups;
    } catch (e) {
      debugPrint('LoclStore: Listen/Gruppen: $e');
    }
    if (uid != null) {
      unawaited(loadTaste());
    } else {
      taste = Taste.empty;
    }
    _syncOnline();
    notifyListeners();
  }

  // ---------- Wer ist gerade online (Belal 17.12.) ----------
  /// Ids aller, die gerade in der App sind (Supabase Presence, ohne
  /// Datenbank). Eigener Notifier, damit Kommen und Gehen nicht die ganze
  /// App neu baut.
  final onlineNow = ValueNotifier<Set<String>>(const {});
  OnlineRoom? _online;
  StreamSubscription<Set<String>>? _onlineSub;
  String? _onlineFor;

  void _syncOnline() {
    final uid = api.userId;
    if (uid == _onlineFor && (_online != null || uid == null)) return;
    _onlineSub?.cancel();
    _online?.dispose();
    _online = null;
    _onlineFor = uid;
    onlineNow.value = const {};
    if (uid == null) return;
    try {
      _online = api.onlineRoom();
      _onlineSub = _online!.online.listen((ids) => onlineNow.value = ids);
    } catch (e) {
      debugPrint('LoclStore: Online-Status: $e');
    }
  }

  /// Grüner Punkt: gerade in der App oder vor kurzem aktiv (Standort mit
  /// Connections in den letzten 20 Minuten geteilt).
  bool isOnline(String personId) {
    if (onlineNow.value.contains(personId)) return true;
    final now = DateTime.now();
    return friendLocations.any((f) => f.person.id == personId && now.difference(f.updatedAt).inMinutes < 20);
  }

  void _remember(LoclSpot s) {
    final top = _top[s.id];
    if (top != null) {
      s.topRank = top.$1;
      s.topCategory = top.$2;
    }
    final known = _spots[s.id];
    if (known != null) {
      s.info ??= known.info;
      s.distanceKm ??= known.distanceKm;
      s.photo ??= known.photo;
    }
    s.info ??= _info[s.placeId];
    if (s.distanceKm == null && s.lat != null) s.distanceKm = distanceKm(lat, lng, s.lat!, s.lng!);
    _spots[s.id] = s;
  }

  /// Lädt fehlende Spots aus der Datenbank (z. B. für Listen oder Momente).
  Future<List<LoclSpot>> fetchSpots(List<String> ids) async {
    final missing = ids.where((id) => !_spots.containsKey(id)).toSet().toList();
    if (missing.isNotEmpty) {
      try {
        for (final s in await api.spotsByIds(missing)) {
          _remember(s);
        }
      } catch (e) {
        debugPrint('LoclStore.fetchSpots: $e');
      }
    }
    final out = [for (final id in ids) if (_spots[id] != null && !_spots[id]!.isBlocked) _spots[id]!];
    await ensureInfo(out, max: 60);
    return out;
  }

  /// Holt Name und Art von Google für Spots, die noch keinen haben.
  /// Jeder Ort wird pro Sitzung nur einmal bei Google abgefragt (13.12.:
  /// wiederholte Abfragen für dieselben Orte rissen das Tageslimit). Nach
  /// einem Fehler 5 Minuten Pause, dann erneut.
  ///
  /// Google-Kosten (15.12.: 7.661 Ortsabfragen an einem Tag bei 3 Konten):
  /// Jede Ortsabfrage kostet ca. 2 Cent, und Google erlaubt nicht, Namen
  /// oder Bewertungen auf dem Gerät zu speichern (nur place_id und lat/lng).
  /// Darum: höchstens [max] Orte pro Aufruf, und Vorab-Ladungen ([prefetch],
  /// also Orte, die gerade niemand sieht) haben pro Sitzung ein festes
  /// Kontingent. Was auf dem Schirm steht (Pins, Kacheln, geöffnete Seiten),
  /// lädt weiter immer.
  static const infoPrefetchBudget = 120;
  final Set<String> _infoAsked = {};
  int _infoPrefetched = 0;
  DateTime? _infoPauseUntil;

  /// Wie viele Orte diese Sitzung schon bei Google abgefragt hat (Debug/Tests).
  int get infoRequested => _infoAsked.length;

  Future<void> ensureInfo(List<LoclSpot> spots, {int max = 30, bool prefetch = false}) async {
    // Ohne Login liefert place-details 401: dann nichts merken, nicht pausieren.
    if (!signedIn) return;
    if (_infoPauseUntil != null && DateTime.now().isBefore(_infoPauseUntil!)) return;
    for (final s in spots) {
      if (s.info == null && _info[s.placeId] != null) s.info = _info[s.placeId];
    }
    var take = max;
    if (prefetch) take = math.min(take, infoPrefetchBudget - _infoPrefetched);
    if (take <= 0) return;
    final missing = spots
        .where((s) => s.info == null && _info[s.placeId] == null)
        .map((s) => s.placeId)
        .where((id) => !_infoAsked.contains(id))
        .toSet()
        .take(take)
        .toList();
    if (missing.isEmpty) return;
    _infoAsked.addAll(missing);
    if (prefetch) _infoPrefetched += missing.length;
    try {
      final cards = await api.placeCards(missing);
      _info.addAll(cards);
      for (final s in _spots.values) {
        s.info ??= cards[s.placeId];
      }
      notifyListeners();
    } catch (e) {
      _infoAsked.removeAll(missing);
      if (prefetch) _infoPrefetched -= missing.length;
      _infoPauseUntil = DateTime.now().add(const Duration(minutes: 5));
      debugPrint('LoclStore.ensureInfo: $e');
    }
  }

  /// Wetter für "Passt gerade" (Belal 14.12.). Höchstens alle 30 Min. neu,
  /// Fehler stören nicht (dann zählt nur die Uhrzeit).
  Weather? weather;
  DateTime? _weatherAt;
  Future<void> loadWeather() async {
    if (!signedIn || !hasLocation) return;
    final t = DateTime.now();
    if (_weatherAt != null && t.difference(_weatherAt!).inMinutes < 30) return;
    _weatherAt = t;
    try {
      final j = await api.weather(lat, lng);
      if (j == null) return;
      weather = Weather.fromJson(j);
      notifyListeners();
    } catch (e) {
      _weatherAt = t.subtract(const Duration(minutes: 25)); // in 5 Min. nochmal
      debugPrint('LoclStore.loadWeather: $e');
    }
  }

  final Map<String, String> _covers = {};
  final Set<String> _coverAsked = {};
  final Set<String> _coverPending = {};
  final Map<String, LoclSpot> _coverQueue = {};
  /// Titelbild eines Ortes: zuerst unser eigenes Foto (gespeichert, kostet
  /// nichts), sonst das Google-Foto dieser Sitzung.
  String? coverFor(LoclSpot s) => s.photo?.url ?? _covers[s.placeId];

  /// Titelbild ist angefragt, aber noch nicht da: Kachel zeigt den
  /// Lade-Schimmer statt der Ersatzfläche (Belal 15.12.).
  bool coverLoading(LoclSpot s) => _coverPending.contains(s.placeId) || _coverQueue.containsKey(s.placeId);

  /// Eine Kachel braucht das Titelbild ihres Ortes. Wünsche aus einem Bild
  /// werden gesammelt und in einem Aufruf geholt (je Ort einmal pro Sitzung).
  /// Nur für gebaute, also sichtbare Kacheln: keine Massenabfragen.
  void wantCover(LoclSpot s) {
    if (!signedIn || s.photo != null || _covers.containsKey(s.placeId) || _coverAsked.contains(s.placeId) || _coverQueue.containsKey(s.placeId)) return;
    final first = _coverQueue.isEmpty;
    _coverQueue[s.placeId] = s;
    if (!first) return;
    Future.microtask(() async {
      while (_coverQueue.isNotEmpty) {
        final batch = _coverQueue.values.take(12).toList();
        for (final b in batch) {
          _coverQueue.remove(b.placeId);
        }
        await ensureCovers(batch);
      }
    });
  }

  /// Lädt Titelbilder nur für sichtbare Kacheln, einmal pro Sitzung.
  Future<void> ensureCovers(List<LoclSpot> spots) async {
    if (!signedIn) return;
    // Orte mit eigenem Foto brauchen Google nicht.
    final ids = spots.where((s) => s.photo == null).map((s) => s.placeId).where((id) => !_coverAsked.contains(id)).take(12).toList();
    if (ids.isEmpty) return;
    _coverAsked.addAll(ids);
    _coverPending.addAll(ids);
    try {
      _covers.addAll(await api.placeCovers(ids));
    } catch (e) {
      debugPrint('LoclStore.ensureCovers: $e');
    } finally {
      _coverPending.removeAll(ids);
      notifyListeners();
    }
  }

  Future<PlaceInfo?> loadFullInfo(LoclSpot s) async {
    if (_fullInfo[s.placeId] != null) return _fullInfo[s.placeId];
    try {
      final info = await api.placeFull(s.placeId);
      if (info != null) {
        _fullInfo[s.placeId] = info;
        // OSM-Name und -Art bleiben (Karte/Pins zeigen keine Google-Inhalte).
        if (s.info?.fromOsm != true) s.info = info;
        notifyListeners();
      }
      return info;
    } catch (e) {
      debugPrint('LoclStore.loadFullInfo: $e');
      return null;
    }
  }

  /// Suchbegriffe, die eine Kategorie meinen ("Bar", "Kaffee" ...).
  static String? categoryFor(String q) {
    final t = q.toLowerCase().trim();
    if (RegExp(r'^(bar|bars|kneipe|pub|cocktail|drinks?|wein)').hasMatch(t)) return 'bar';
    if (RegExp(r'^(caf[eé]s?|kaffee|coffee|frühstück|brunch)').hasMatch(t)) return 'cafe';
    if (RegExp(r'^(essen|restaurant|pizza|burger|sushi|döner|food)').hasMatch(t)) return 'food';
    if (RegExp(r'^(club|clubs|feiern|tanzen|nachtleben)').hasMatch(t)) return 'nightlife';
    if (RegExp(r'^(park|parks|see|seen|natur|biergarten|draußen)').hasMatch(t)) return 'outdoor';
    if (RegExp(r'^(museum|museen|galerie|kunst)').hasMatch(t)) return 'culture';
    return null;
  }

  /// Google-Treffer plus unsere eigenen Spots in der Nähe, die passen
  /// (die kosten nichts und bringen bei Kategorien deutlich mehr Treffer).
  Future<List<LoclSpot>> search(String q) async {
    final results = await api.searchPlaces(q, lat, lng);
    for (final s in results) {
      _info[s.placeId] = s.info!;
      _remember(s);
    }
    final google = [for (final s in results) _spots[s.id]!];
    final cat = categoryFor(q);
    final term = q.toLowerCase().trim();
    final local = located.where((s) {
      if (!s.hasName) return false;
      if (cat != null) return s.category == cat || (cat == 'bar' && s.category == 'nightlife');
      return term.length >= 3 && s.name.toLowerCase().contains(term);
    }).toList()
      ..sort((a, b) => (daleScore(b) + mapBoost(b) - (b.distanceKm ?? 0) * 0.3).compareTo(daleScore(a) + mapBoost(a) - (a.distanceKm ?? 0) * 0.3));
    final seen = <String>{};
    return [...google, ...local].where((s) => !s.isBlocked && seen.add(s.id)).take(40).toList();
  }

  Future<List<LoclMoment>> momentsForSpot(String spotId) async {
    final list = await api.momentsForSpot(spotId);
    Map<String, String> urls = {};
    try {
      urls = await api.mediaUrls(list.map((m) => m.mediaPath).toList());
    } catch (_) {}
    return [for (final m in list) if (!hideBot(m.author)) m.withUrl(urls[m.mediaPath])];
  }

  /// Spots im Umkreis von 200 m, an denen man gerade posten darf.
  Future<List<LoclSpot>> spotsHere() async {
    final loc = await _locator();
    if (loc == null) return [];
    _setDevice(loc.$1, loc.$2);
    // Posten geht nur vor Ort, und vor Ort heißt im Gebiet.
    if (awayFromRegion) return [];
    final spots = await api.spotsNearby(lat, lng, radius: 300);
    final here = <LoclSpot>[];
    for (final s in spots) {
      if (s.lat == null) continue;
      s.distanceKm = distanceKm(lat, lng, s.lat!, s.lng!);
      _remember(s);
      if (s.distanceKm! <= 0.2 && !_spots[s.id]!.isBlocked) here.add(_spots[s.id]!);
    }
    here.sort((a, b) => a.distanceKm!.compareTo(b.distanceKm!));
    await ensureInfo(here);
    return here;
  }

  // ---------- Ändern ----------
  Future<void> postMoment({required LoclSpot spot, String? eventId, required Uint8List bytes, required bool isVideo, required String extension, String? caption}) async {
    await api.postMoment(
      spotId: spot.id, eventId: eventId, bytes: bytes, isVideo: isVideo,
      extension: extension, caption: caption, lat: lat, lng: lng,
    );
    if (!visited.contains(spot.id)) {
      visited.add(spot.id);
      unawaited(api.setVisited(spot.id, true).catchError((_) {}));
    }
    await _loadMoments();
    refreshMyStats();
    notifyListeners();
  }


  Future<void> toggleVisited(String spotId, {String? quote}) async {
    final now = !visited.contains(spotId);
    now ? visited.add(spotId) : visited.remove(spotId);
    notifyListeners();
    await api.setVisited(spotId, now, quote: quote);
    tasteChanged();
  }

  Future<void> refreshFollowing() async {
    following = await api.followingIds();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // People (Belal 16.12.): High Five 🙌, beidseitig = verbunden. Vorschläge
  // dezent (3 pro Tag, um 9 Uhr neu). Kein Tageslimit für High Fives
  // (Belal: nicht wie Swipen bei Dating-Apps).
  List<PeopleSuggestion> peopleToday = [];
  bool peopleLoaded = false;


  Future<void> loadPeopleToday({bool force = false}) async {
    if (peopleLoaded && !force) return;
    peopleToday = await api.peopleSuggestions();
    peopleLoaded = true;
    notifyListeners();
  }

  /// High Five geben (oder zurücknehmen). Wirft bei Fehlern, Zustand wird dann zurückgesetzt.
  Future<void> highFive(String personId, {bool give = true}) async {
    final before = following.contains(personId);
    give ? following.add(personId) : following.remove(personId);
    notifyListeners();
    try {
      await api.setFollow(personId, give);
    } catch (_) {
      before ? following.add(personId) : following.remove(personId);
      notifyListeners();
      rethrow;
    }
    if (give) Analytics.capture('high_five');
  }

  /// Eigene Lieblingsspots (Onboarding "War ich schon / Will ich hin"): id -> kind.
  Map<String, String> favSpots = {};

  Future<void> loadFavSpots() async {
    favSpots = await api.favSpots();
    notifyListeners();
  }

  /// Tippen wechselt: nichts -> war ich schon -> will ich hin -> nichts.
  Future<void> cycleFavSpot(String spotId) async {
    final before = favSpots[spotId];
    final next = switch (before) { null => 'been', 'been' => 'want', _ => null };
    next == null ? favSpots.remove(spotId) : favSpots[spotId] = next;
    notifyListeners();
    unawaited(_saveTasteInterests());
    try {
      await api.setFavSpot(spotId, next);
      tasteChanged();
    } catch (_) {
      before == null ? favSpots.remove(spotId) : favSpots[spotId] = before;
      notifyListeners();
      rethrow;
    }
  }

  // ---------------------------------------------------------------------
  // Personalisierung (Belal 16.12.), siehe scoring.dart.

  /// Geschmacksprofil. Leer = neutral (neu, ohne Login, Schalter aus).
  Taste taste = Taste.empty;

  /// Schalter "Für dich anpassen" in den Einstellungen.
  bool personalize = true;

  /// "Nicht mein Ding" (sofort lokal, Server folgt).
  Set<String> _dismissedLocal = {};

  /// Orte angeschaut: id -> (Tage, letzter Tag). Bleibt nur auf dem Handy.
  Map<String, (int, String)> _views = {};
  static const _viewsKey = 'taste_views_v1';
  static const _dismissKey = 'taste_dismissed_v1';

  /// Vom Home gesetzt: Orte, die gerade als "Mal was Neues" im Blatt stehen.
  Set<String> tasteNovel = {};

  Set<String> get dismissedIds => {..._dismissedLocal, ...taste.dismissed};

  bool isDismissed(String spotId) => _dismissedLocal.contains(spotId) || taste.dismissed.contains(spotId);

  /// Profil laden (beim Start und nach Handlungen, [force] rechnet neu).
  Future<void> loadTaste({bool force = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _dismissedLocal = {...?prefs.getStringList(_dismissKey)};
      final raw = prefs.getStringList(_viewsKey) ?? const [];
      _views = {
        for (final r in raw)
          if (r.split('|') case [final id, final n, final d]) id: (int.tryParse(n) ?? 1, d),
      };
    } catch (_) {}
    final on = await api.personalizeOn().catchError((_) => null);
    if (on != null) personalize = on;
    if (!personalize) {
      taste = Taste(off: true);
      notifyListeners();
      return;
    }
    final j = await api.myTaste(force: force).catchError((_) => null);
    taste = Taste.fromJson(j,
        interests: {...myInterests, ...interests, ...tasteInterests},
        views: {for (final e in _views.entries) e.key: e.value.$1},
        dismissed: _dismissedLocal,
        hiddenEventKinds: hiddenEventKinds,
        cuisines: cuisinesLiked);
    notifyListeners();
  }

  /// Nach einer Handlung (Speichern, Zusagen, Besuch …) das Profil neu
  /// rechnen lassen. Läuft schon eine Rechnung, folgt genau eine weitere.
  void tasteChanged() {
    if (!personalize || !signedIn) return;
    if (_tasteRun != null) {
      _tasteAgain = true;
      return;
    }
    _tasteRun = loadTaste(force: true).whenComplete(() {
      _tasteRun = null;
      if (_tasteAgain) {
        _tasteAgain = false;
        tasteChanged();
      }
    });
  }

  Future<void>? _tasteRun;
  bool _tasteAgain = false;

  /// Ort angeschaut: höchstens einmal am Tag gezählt, nur lokal.
  void noteSpotView(String spotId) {
    if (!personalize) return;
    final n = DateTime.now();
    final day = '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
    final v = _views[spotId];
    if (v != null && v.$2 == day) return;
    _views[spotId] = ((v?.$1 ?? 0) + 1, day);
    if (_views.length > 300) {
      final old = _views.entries.toList()..sort((a, b) => a.value.$2.compareTo(b.value.$2));
      for (final e in old.take(_views.length - 300)) {
        _views.remove(e.key);
      }
    }
    SharedPreferences.getInstance()
        .then((p) => p.setStringList(_viewsKey, [for (final e in _views.entries) '${e.key}|${e.value.$1}|${e.value.$2}']))
        .catchError((_) => true);
  }

  /// "Nicht mein Ding": Ort verschwindet aus Home, Listen-Vorschlägen und
  /// Entdecken; die Art zählt weniger. [on] false nimmt es zurück.
  Future<void> dismissSpot(String spotId, {bool on = true}) async {
    on ? _dismissedLocal.add(spotId) : _dismissedLocal.remove(spotId);
    if (!on) taste.dismissed.remove(spotId);
    notifyListeners();
    unawaited(SharedPreferences.getInstance().then((p) => p.setStringList(_dismissKey, _dismissedLocal.toList())).catchError((_) => true));
    if (signedIn) {
      await api.setDismissed(spotId, on).catchError((_) {});
      tasteChanged();
    }
  }

  Future<void> setPersonalize(bool on) async {
    personalize = on;
    if (!on) taste = Taste(off: true);
    notifyListeners();
    await api.setPersonalize(on);
    if (on) await loadTaste(force: true);
  }

  /// Alles vergessen, was dale über deinen Geschmack weiß.
  Future<void> resetTaste() async {
    _dismissedLocal = {};
    _views = {};
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_dismissKey);
      await p.remove(_viewsKey);
    } catch (_) {}
    await api.resetTaste();
    await loadTaste(force: true);
  }

  // ------------------------------------------------ Kennzahlen (Belal 16.12.)
  /// 'spot:<id>' / 'event:<id>' -> (gespeichert, empfohlen), vom Server alle
  /// 30 Min. gezählt (item_stats). Jede Person zählt einmal.
  Map<String, (int, int)> _itemStats = const {};
  DateTime? _statsAt;

  /// Ab dieser Zahl wird sie angezeigt (darunter wirkt sie leer).
  static const statsMin = 10;

  Future<void> loadStats() async {
    if (_statsAt != null && DateTime.now().difference(_statsAt!) < const Duration(minutes: 10)) return;
    _statsAt = DateTime.now();
    final m = await api.itemStats();
    if (m.isEmpty && _itemStats.isEmpty) return;
    _itemStats = m;
    notifyListeners();
  }

  (int, int) itemStatsOf(String kind, String id) => _itemStats['$kind:$id'] ?? (0, 0);

  /// "42× gespeichert · 9× empfohlen", jede Zahl erst ab [statsMin], sonst null.
  String? statsText(String kind, String id) {
    final (saves, recs) = itemStatsOf(kind, id);
    final parts = [
      if (saves >= statsMin) '$saves× gespeichert',
      if (recs >= statsMin) '$recs× empfohlen',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// Fürs Scoring: wie oft gespeichert und empfohlen, gedämpft (log) und
  /// gedeckelt, damit wenige Leute nichts umwerfen. Empfehlen wiegt mehr.
  double socialScore(String kind, String id) {
    final (saves, recs) = itemStatsOf(kind, id);
    if (saves == 0 && recs == 0) return 0;
    return math.min(3.0, math.log(1 + saves) * 0.5 + math.log(1 + recs) * 0.8);
  }

  /// Über das Teilen-Blatt geteilt: zählt als "empfohlen".
  void noteShared(String kind, String id) => unawaited(api.logShare(kind, id).catchError((_) {}));

  /// Lieblingsspots fürs Onboarding nach feinen Abschnitten (siehe taste.dart):
  /// zuerst kuratierte Top Spots, dann Bestenliste der Viertel, dann Bekanntheit.
  Map<String, List<LoclSpot>> tasteGroups = {};
  final Map<String, String> _tasteSectionById = {};

  Future<void> loadTasteGroups({int per = 6}) async {
    await loadTopSpots();
    final pool = await api.tasteSpotPool(tasteKinds);
    for (final p in pool) {
      _remember(p);
    }
    final order = <String, double>{};
    for (var i = 0; i < pool.length; i++) {
      order.putIfAbsent(pool[i].id, () => 1000.0 + i);
    }
    for (final e in _top.entries) {
      order[e.key] = (_curatedTop.contains(e.key) ? 0 : 100) + e.value.$1.toDouble();
    }
    final candidates = <LoclSpot>[
      for (final id in order.keys)
        if (_spots[id] case final sp? when sp.hasName && !sp.hidden) sp,
    ]..sort((a, b) => order[a.id]!.compareTo(order[b.id]!));
    final out = <String, List<LoclSpot>>{};
    final seenNames = <String>{};
    for (final sp in candidates) {
      final sec = tasteSectionOf(sp, curatedSight: _curatedTop.contains(sp.id) && _top[sp.id]?.$2 == 'culture');
      if (sec == null) continue;
      final list = out[sec] ??= [];
      if (list.length >= per) continue;
      if (!seenNames.add(sp.name.toLowerCase().trim())) continue;
      list.add(sp);
      _tasteSectionById[sp.id] = sec;
    }
    tasteGroups = out;
    notifyListeners();
  }

  Future<void> _saveTasteInterests() async {
    final t = <String>{};
    for (final id in favSpots.keys) {
      final sec = _tasteSectionById[id];
      if (sec != null) t.addAll(tasteInterestsOf(sec));
    }
    if (cuisinesLiked.isNotEmpty) t.add('Essen gehen');
    tasteInterests = t;
    (await SharedPreferences.getInstance()).setStringList(_tasteKey, t.toList());
    _syncTaste();
  }

  Future<void> toggleFollow(String personId) async {
    final now = !following.contains(personId);
    now ? following.add(personId) : following.remove(personId);
    notifyListeners();
    await api.setFollow(personId, now);
  }

  Future<void> toggleGoing(LoclEvent e) => setEventStatus(e, isGoing(e.id) ? null : 'going');

  Future<void> toggleInterested(LoclEvent e) => setEventStatus(e, isInterested(e.id) ? null : 'interested');

  /// 'going', 'interested' oder null. Beides schließt sich aus.
  Future<void> setEventStatus(LoclEvent e, String? status) async {
    myEventIds.remove(e.id);
    myInterestedEventIds.remove(e.id);
    if (status == 'going') myEventIds.add(e.id);
    if (status == 'interested') myInterestedEventIds.add(e.id);
    notifyListeners();
    await api.setEventStatus(e.id, status);
    tasteChanged();
    final fresh = await api.event(e.id);
    if (fresh != null) {
      events = [for (final x in events) x.id == e.id ? fresh : x];
      notifyListeners();
    }
  }

  Future<LoclEvent> createEvent({required LoclSpot spot, required String title, required DateTime start, String? description, String? groupId, bool isPublic = true}) async {
    final e = await api.createEvent(spotId: spot.id, title: title, start: start, description: description, groupId: groupId, isPublic: isPublic);
    myEventIds.add(e.id);
    events = [...events, e]..sort((a, b) => a.start.compareTo(b.start));
    notifyListeners();
    return e;
  }

  Future<LoclList> createList(String title, {bool isPublic = false}) async {
    final l = await api.createList(title, isPublic: isPublic);
    myLists = [l, ...myLists];
    notifyListeners();
    return l;
  }

  // ---------- Glocke (Aktivität) ----------
  List<ActivityItem> _activity = [];
  List<ActivityItem> get activity => demoHidden ? [for (final a in _activity) if (!_isBot(a.actor)) a] : _activity;
  set activity(List<ActivityItem> v) => _activity = v;
  DateTime? _activitySeen;
  /// Neue Einträge seit dem letzten Öffnen des Aktivität-Tabs.
  int get newActivity => activity.where((a) => _activitySeen == null || a.at.isAfter(_activitySeen!)).length;

  /// Belal 14.12.: Zahl nur, wo man handeln muss.
  int unreadChats = 0;
  int openRequests = 0;
  int get attention => unreadChats + openRequests;

  Future<void> loadBadge() async {
    if (!signedIn) return;
    try {
      final (c, r) = await api.myBadge();
      if (c != unreadChats || r != openRequests) {
        unreadChats = c;
        openRequests = r;
        notifyListeners();
      }
      unawaited(PushService.setBadge(attention));
    } catch (e) {
      debugPrint('LoclStore: Zahl: $e');
    }
  }

  Future<void> loadActivity() async {
    unawaited(loadBadge());
    if (!signedIn) return;
    try {
      _activitySeen ??= DateTime.tryParse((await SharedPreferences.getInstance()).getString('activity.seen') ?? '');
      activity = await api.myActivity();
      notifyListeners();
    } catch (e) {
      debugPrint('LoclStore: Aktivität: $e');
    }
  }

  Future<void> markActivitySeen() async {
    _activitySeen = DateTime.now();
    notifyListeners();
    (await SharedPreferences.getInstance()).setString('activity.seen', _activitySeen!.toIso8601String());
  }

  /// Eigene Listen neu laden (nach Bearbeiten, Sortieren, Hinzufügen).
  Future<void> refreshMyLists() async {
    if (userId == null) return;
    try {
      myLists = await api.listsOf(userId!);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> addToList(LoclList list, String spotId) async {
    await api.addToList(list.id, spotId);
    if (userId != null) myLists = await api.listsOf(userId!);
    notifyListeners();
  }

  Future<void> toggleListFollow(LoclList list) async {
    final follow = !followsList(list.id);
    await api.setListFollow(list.id, follow);
    tasteChanged();
    followedLists = follow ? [...followedLists, list] : followedLists.where((l) => l.id != list.id).toList();
    notifyListeners();
  }

  Future<LoclGroup> createGroup(String name, {String? about}) async {
    final g = await api.createGroup(name, about: about, city: '');
    myGroups = [...myGroups, g];
    publicGroups = [g, ...publicGroups];
    notifyListeners();
    return g;
  }

  Future<void> refreshGroups() async {
    try {
      myGroups = await api.myGroups();
      publicGroups = await api.publicGroups();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> toggleMember(LoclGroup g) async {
    final join = !isMember(g.id);
    await api.setMember(g.id, join);
    myGroups = join ? [...myGroups, g] : myGroups.where((x) => x.id != g.id).toList();
    notifyListeners();
  }

  Future<void> updateProfile({String? displayName, String? username, String? bio, int? figure}) async {
    await api.updateProfile(displayName: displayName, username: username, bio: bio, figure: figure);
    if (userId != null) me = await api.profile(userId!);
    notifyListeners();
  }

  Future<void> uploadAvatar(List<int> bytes, String ext) async {
    await api.uploadAvatar(bytes, ext);
    if (userId != null) me = await api.profile(userId!);
    notifyListeners();
  }

  void setInterests(Set<String> value) {
    interests = value;
    SharedPreferences.getInstance().then((p) => p.setStringList('locl_interests', value.toList())).catchError((_) => true);
    if (signedIn) unawaited(api.updateProfile(interests: value.toList()).catchError((_) {}));
    notifyListeners();
  }

  Future<void> _restorePrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final i = prefs.getStringList('locl_interests');
      if (i != null) interests = normalizeInterests(i);
      sharingLocation = prefs.getBool('share.loc') ?? false;
      previewOn = prefs.getBool(_previewKey) ?? false;
    } catch (_) {}
  }

  // ---------- Standort mit Freunden teilen (freiwillig) ----------
  /// Aus, bis man es selbst einschaltet. Geteilt wird nur grob (~1 km),
  /// nur mit Freunden (gegenseitig folgen), und es läuft nach 3 h ab.
  bool sharingLocation = false;
  List<FriendLocation> _friendLocations = [];
  List<FriendLocation> get friendLocations => demoHidden ? [for (final f in _friendLocations) if (!_isBot(f.person)) f] : _friendLocations;
  set friendLocations(List<FriendLocation> v) => _friendLocations = v;
  DateTime? _lastShared;

  Future<void> setSharingLocation(bool on) async {
    sharingLocation = on;
    _lastShared = null;
    notifyListeners();
    (await SharedPreferences.getInstance()).setBool('share.loc', on);
    if (!signedIn) return;
    on ? await syncFriendLocations() : await api.stopSharingLocation();
  }

  Future<void> syncFriendLocations() async {
    if (!signedIn) return;
    try {
      final t = DateTime.now();
      if (sharingLocation && hasLocation && (_lastShared == null || t.difference(_lastShared!).inMinutes >= 10)) {
        await api.shareLocation(lat, lng);
        _lastShared = t;
      }
      friendLocations = await api.friendLocations();
      notifyListeners();
    } catch (e) {
      debugPrint('LoclStore: Standort teilen: $e');
    }
  }

  /// Orte im Umkreis um den Standort für "Plan mir den Tag" (Belal 14.12.).
  List<LoclSpot> spotsWithin(double km) => [
        for (final s in _spots.values)
          if (s.hasName && !s.isBlocked && !s.isJunk && !s.isVenue && (s.distanceKm ?? 99) <= km) s,
      ];

  /// Lädt für größere Umkreise Orte je Kategorie nach (wie Top Spots).
  Future<void> loadTripPool(double km) async {
    if (spotsWithin(km).length >= 40 || km <= 2) return;
    await Future.wait([
      for (final c in const ['cafe', 'food', 'outdoor', 'bar', 'culture', 'sport', 'nightlife']) loadTopList(c, km),
    ]).timeout(const Duration(seconds: 12), onTimeout: () => const []);
  }

  Future<TripPlan> planTrip(
    String prompt, {
    double km = 2,
    Set<String> focus = const {},
    double? from,
    double? to,
    List<String> likes = const [],
    Map<String, int> fine = const {},
    String mode = 'Zu Fuß',
    DateTime? day,
  }) async {
    await loadTripPool(km);
    lastTrip = await TripPlanner(this)
        .plan(prompt, km: km, focus: focus, from: from, to: to, likes: likes, fine: fine, mode: mode, day: day);
    notifyListeners();
    return lastTrip!;
  }

  Future<LoclList> saveTripAsList(TripPlan plan) async {
    final l = await api.createList(plan.title);
    for (final s in plan.stops) {
      if (s.spotId != null) await api.addToList(l.id, s.spotId!);
    }
    if (userId != null) myLists = await api.listsOf(userId!);
    notifyListeners();
    return l;
  }

  /// Nach An- oder Abmelden: Nutzerdaten neu laden und Moment-Fotos
  /// (die nur Angemeldete sehen) neu signieren.
  Future<void> signedInChanged() async {
    await _loadUser();
    if (moments.isNotEmpty) {
      await _attachMedia(moments);
      notifyListeners();
    }
    await loadMeetups();
  }

  Future<void> signOut() async {
    await api.signOut();
    await _loadUser();
  }

  Future<void> deleteAccount() async {
    await api.deleteAccount();
    await _loadUser();
  }

  @override
  void dispose() {
    _disposed = true;
    _liveTimer?.cancel();
    _authSub?.cancel();
    _posSub?.cancel();
    _onlineSub?.cancel();
    _online?.dispose();
    onlineNow.dispose();
    super.dispose();
  }
}

enum AgeStatus { unknown, needed, adult, minor }

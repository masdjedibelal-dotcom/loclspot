import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'analytics.dart';
import 'models.dart';
import 'levels.dart';
import 'regions.dart';
export 'regions.dart' show DaleRegion;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show WidgetsBinding, WidgetsBindingObserver, AppLifecycleState;

/// Alles, was die App vom Backend braucht. Die echte Umsetzung spricht mit
/// Supabase und den Edge Functions; Tests nutzen eine Attrappe.
abstract class LoclApi {
  String? get userId;
  Stream<void> get authChanges;

  // Spots
  Future<List<LoclSpot>> spotsNearby(double lat, double lng, {int radius = 1500});
  /// Nur aus unserer Datenbank, ohne Google-Abgleich (schnell, für den Start).
  Future<List<LoclSpot>> spotsInBox(double lat, double lng, {int radius = 1500});
  Future<List<LoclSpot>> spotsByIds(List<String> ids);
  /// Von Hand gewählte Top Spots: (spot_id, Rang, Kategorie).
  Future<List<(String, int, String)>> topSpots();
  /// Bestenliste je Viertel (local_top, monatlich aus Google-Bewertungen
  /// ausgewählt): (spot_id, Rang, Kategorie).
  Future<List<(String, int, String)>> localTop();
  /// Bekannte Spots aus der eigenen Datenbank im Umkreis (ohne Google-Kosten).
  Future<List<LoclSpot>> spotsInArea(double lat, double lng, double km);
  Future<Map<String, PlaceInfo>> placeCards(List<String> placeIds);
  /// Titelbild-URL pro Google-Place-ID (für Spot-Kacheln).
  Future<Map<String, String>> placeCovers(List<String> placeIds);
  Future<PlaceInfo?> placeFull(String placeId);
  Future<List<LoclSpot>> searchPlaces(String q, double lat, double lng, {double? radiusKm});

  /// Aktuelles Wetter (Edge Function "weather", DWD über Bright Sky), roh.
  Future<Map<String, dynamic>?> weather(double lat, double lng);

  // KI
  /// [replace]: nur einen Stopp ersetzen (time, kind, current, plan, dayPrompt);
  /// dann ist [prompt] der Wunsch dafür und es kommt genau ein Stopp zurück.
  Future<Map<String, dynamic>?> planDay({required String prompt, required String now, required List<Map<String, String>> spots, Map<String, String>? replace});

  // Momente
  Future<List<LoclMoment>> momentsNear(double lat, double lng, double radiusKm);
  Future<List<LoclMoment>> momentsForSpot(String spotId);
  Future<Map<String, String>> mediaUrls(List<String> paths);
  Future<void> postMoment({
    required String spotId,
    String? eventId,
    required Uint8List bytes,
    required bool isVideo,
    required String extension,
    String? caption,
    required double lat,
    required double lng,
  });

  // Events
  Future<List<LoclEvent>> eventsNear(double lat, double lng, double radiusKm);
  Future<List<LoclEvent>> eventsForSpot(String spotId);
  Future<List<LoclEvent>> eventsForGroup(String groupId);
  Future<LoclEvent?> event(String id);
  Future<LoclEvent> createEvent({required String spotId, required String title, required DateTime start, String? description, String? groupId, bool isPublic = true});
  /// Empfohlene Gruppen: (Gruppen-ID, Freunde darin), schon nach Punkten sortiert.
  Future<List<(String, int)>> recommendedGroups(double? lat, double? lng);
  Future<Set<String>> myEventIds();

  /// Events, bei denen ich "Interessiert" getippt habe.
  Future<Set<String>> myInterestedEventIds();

  /// status: 'going', 'interested' oder null (austragen).
  Future<void> setEventStatus(String eventId, String? status);

  /// status: 'going', 'interested' oder null (austragen).
  Future<void> setMeetupStatus(String meetupId, String? status);
  Future<void> setGoing(String eventId, bool going);
  Future<List<LoclPerson>> attendees(String eventId);

  // Listen
  Future<List<LoclList>> listsOf(String userId);
  Future<List<LoclList>> followedLists();
  Future<List<LoclList>> publicLists({int limit = 30});
  Future<LoclList?> list(String id);
  Future<LoclList> createList(String title, {String? description, bool isPublic = false});
  Future<void> addToList(String listId, String spotId);
  Future<void> updateList(String listId, {String? title, String? description, String? coverUrl, bool clearCover = false, bool? isPublic});
  Future<void> updateListEntry(String listId, String spotId, {String? note, List<MediaItem>? media});
  Future<String> uploadListMedia(List<int> bytes, String mime);
  Future<void> removeFromList(String listId, String spotId);
  /// Löscht eine eigene Liste samt Einträgen.
  Future<void> deleteList(String listId);
  /// Neue Reihenfolge der Spots (nur wer die Liste erstellt hat).
  Future<void> reorderList(String listId, List<String> spotIds);
  /// "Glocke": neue Follower, Zusagen, Reaktionen, neue Spots in gefolgten Listen.
  Future<List<ActivityItem>> myActivity();
  Future<void> setListFollow(String listId, bool follow);

  // Gruppen
  Future<List<LoclGroup>> myGroups();
  Future<List<LoclGroup>> publicGroups({int limit = 30});
  Future<LoclGroup?> group(String id);
  Future<LoclGroup> createGroup(String name, {String? about, String city = ''});
  Future<void> setMember(String groupId, bool member);

  // Leute
  Future<LoclPerson?> profile(String id);
  Future<void> updateProfile({String? displayName, String? username, List<String>? interests, String? bio, int? figure});
  Future<List<LoclPerson>> searchPeople(String q);
  Future<Set<String>> followingIds();
  /// Profile der Leute, denen ich folge (für "Freunde" im Postfach).
  Future<List<LoclPerson>> followingPeople();
  Future<void> setFollow(String personId, bool follow);
  Future<int> followerCount(String personId);
  /// People (Belal 16.12.): was ich mit jemandem gemeinsam habe, inkl. High-Five-Stand.
  Future<PeopleCommon?> peopleCommon(String personId) async => null;
  /// "Leute entdecken": 3 Vorschläge pro Tag (für den Tag fest).
  Future<List<PeopleSuggestion>> peopleSuggestions() async => [];
  /// Eigene Lieblingsspots (Onboarding), nur selbst lesbar.
  Future<Map<String, String>> favSpots() async => {};
  /// [kind] 'been' (war ich schon) oder 'want' (will ich hin); null entfernt.
  Future<void> setFavSpot(String spotId, String? kind) async {}
  /// Geschmacksprofil (RPC my_taste, Personalisierung 16.12.). null = nicht da
  /// (ohne Login, ohne Migration): dann rankt die App neutral.
  Future<Map<String, dynamic>?> myTaste({bool force = false}) async => null;
  /// "Nicht mein Ding" setzen oder zurücknehmen.
  Future<void> setDismissed(String spotId, bool on) async {}
  /// Personalisierung an/aus (user_settings.personalize). null = unbekannt.
  Future<bool?> personalizeOn() async => null;
  Future<void> setPersonalize(bool on) async {}
  /// Profil zurücksetzen (RPC reset_taste).
  Future<void> resetTaste() async {}
  /// Kennzahlen (Belal 16.12.): je Ort bzw. Event, wie viele Personen es
  /// gespeichert und empfohlen haben. Schlüssel 'spot:<id>' / 'event:<id>'.
  Future<Map<String, (int, int)>> itemStats() async => {};
  /// Über das Teilen-Blatt geteilt (zählt als "empfohlen").
  Future<void> logShare(String kind, String id) async {}
  /// Auswahl fürs Onboarding (Lieblingsspots nach feinen Arten), nach Bekanntheit sortiert.
  Future<List<LoclSpot>> tasteSpotPool(Set<String> kinds) async => [];
  /// Geschmack (abgewählte Event-Arten, Küchen, Interessen aus Lieblingsspots)
  /// in user_settings.taste sichern, damit er auf neuen Geräten und fürs Scoring da ist.
  Future<void> saveTaste(Map<String, dynamic> taste) async {}
  Future<Map<String, dynamic>?> savedTaste() async => null;
  /// Freunde · Momente · Aktivitäten (+ Besuche fürs Level), RPC profile_stats.
  Future<Map<String, ProfileStats>> profileStats(List<String> ids);
  Future<List<String>> visitedSpotIds(String userId);
  Future<List<SpotVisit>> visitsForSpot(String spotId, Set<String> people);
  Future<void> setVisited(String spotId, bool visited, {String? quote});
  /// "Ich bin hier": markiert den Besuch als gerade jetzt.
  Future<void> checkIn(String spotId);
  /// Wie viele Leute in den letzten 2 Stunden hier eingecheckt haben.
  Future<Map<String, int>> liveCounts(List<String> spotIds);
  /// Bis zu 5 Gesichter pro Spot von Leuten, die in den letzten 2 h eingecheckt haben.
  Future<Map<String, List<LoclPerson>>> liveFaces(List<String> spotIds) async => {};
  /// Check-ins ohne dale-Team: (letzte 30 Min., 30-120 Min. davor) pro Spot.
  Future<Map<String, (int, int)>> liveTrend(List<String> spotIds) async => {};
  /// (gerade da, kommen gleich) für einen Spot, nur Zahlen.
  Future<(int, int)> spotStats(String spotId);
  /// "Ich komm vorbei": geplante Ankunft an einem Spot.
  Future<void> planVisit(String spotId, DateTime arriveAt);
  Future<List<LoclMeetup>> meetups();
  /// Spots, an denen Mitglieder einer Community oft sind (ab 2 Mitgliedern).
  Future<List<(String, int)>> groupSpots(String groupId);
  /// Communities, deren Mitglieder oft an diesem Spot sind.
  Future<List<(String, int)>> spotGroups(String spotId);
  Future<void> createMeetup({String? spotId, DateTime? startsAt, String? note, String? activity, String? groupId, String? eventId, double? lat, double? lng, int? spotsNeeded, String? imageUrl, String kind = 'activity', String joinMode = 'open'});
  /// Ersteller ändert Text, Art, Plätze, Modus oder Spot.
  Future<void> updateMeetup(String id, {String? note, String? activity, int? spotsNeeded, bool clearSpotsNeeded = false, String? joinMode, String? spotId, bool clearSpot = false});
  /// "Erledigt": läuft sofort ab, Chat zu.
  Future<void> closeMeetup(String id);
  Future<void> deleteMeetup(String id);
  /// Ersteller nimmt an ('going') oder lehnt ab ('declined').
  Future<void> setJoinStatus(String meetupId, String userId, String status);
  /// Seitenweise (Admins zuerst, dann nach Beitritt): [offset] für "mehr laden".
  Future<List<LoclPerson>> groupMembers(String groupId, {int offset = 0, int limit = 50});
  /// Ids der Admins (Rolle host) einer Gruppe.
  Future<Set<String>> groupHosts(String groupId);
  /// Nur Admins: Name, Beschreibung, Titelbild, Kategorie.
  Future<void> updateGroup(String groupId, {String? name, String? about, String? coverUrl, String? category, bool? womenOnly});
  Future<void> deleteGroup(String groupId);
  Future<void> removeMember(String groupId, String userId);
  /// Admin machen oder wieder normales Mitglied (braucht Schema-Freigabe).
  Future<void> setMemberRole(String groupId, String userId, bool admin);

  /// Mini-Chat einer Aktivität (nur Ersteller + Zusagen).
  /// Neueste [chatPage] Nachrichten, alt nach neu. Mit [before]: die davor (ältere nachladen).
  Future<List<ChatMessage>> meetupMessages(String meetupId, {DateTime? before});
  Future<void> sendMeetupMessage(String meetupId, String body, {String? replyTo});
  /// Aktivitäts-Chat hat Fotos, Antworten, Bearbeiten, Reaktionen (Migration meetup_chat_v2).
  bool get meetupChatV2;
  /// Zahl am Icon/Postfach: (ungelesene Chats, offene Gesuch-Anfragen).
  Future<(int, int)> myBadge();
  /// Aktivitäts-/Gesuch-Chat als gelesen merken.
  Future<void> markMeetupRead(String meetupId);

  /// "Ich bin da" bei einer Aktivität.
  Future<void> setArrived(String meetupId);

  /// Eigene, private Angabe für Gruppen "nur Frauen": 'female', 'male', 'diverse' oder null.
  Future<String?> myGender();
  Future<void> setGender(String? gender);

  /// Gründer-Rolle an ein Mitglied übergeben.
  Future<void> transferGroup(String groupId, String userId);
  /// Einladen (Belal 14.12.): eigener Code für den Einladungslink.
  Future<String?> myInviteCode();
  /// Wer hat mit diesem Code eingeladen? null, wenn ungültig.
  Future<LoclPerson?> inviteInfo(String code);
  /// Einladung annehmen: beide folgen sich (= Freunde).
  Future<void> acceptInvite(String code);
  /// Live-Prüfung eines Nutzernamens: 'ok' oder Grund (invalid, reserved, blocked, taken, held).
  Future<String> usernameCheck(String name);
  /// Freunde = gegenseitig folgen.
  Future<List<LoclPerson>> friendPeople();
  /// Eigene Besuche mit Datum (neueste zuerst).
  Future<List<(String, DateTime)>> myVisits();
  /// Gespeicherte Spots mit Datum (neueste zuerst).
  Future<List<(String, DateTime)>> mySaves();
  Future<UserSettings> mySettings();
  Future<void> saveSettings(UserSettings s);
  Future<void> sendFeedback(String topic, String body, {String? appVersion, String? device});
  /// Gebiete, in denen dale läuft (Tabelle regions). Leer, wenn nicht erreichbar.
  Future<List<DaleRegion>> regions();
  /// Warteliste für Städte ohne dale (Belal 15.12.). Lage nur grob (~10 km).
  Future<void> joinWaitlist({required String city, String? email, bool push = false, double? lat, double? lng});
  Future<void> savePushDevice(String token, double lat, double lng);
  Future<void> setMeetupJoined(String meetupId, bool joined);
  Future<List<(LoclPerson, DateTime)>> plansForSpot(String spotId);
  // Chats
  /// [window]: Chat 6 Std., Schwarzes Brett 7 Tage (Belal 14.12.).
  Future<List<ChatMessage>> groupMessages(String groupId, {Duration window = const Duration(hours: 6), DateTime? before});
  Future<void> sendGroupMessage(String groupId, String body, {String? replyTo});
  /// Eine Zeile je Gesprächspartner, neueste zuerst. [offset] für "mehr laden".
  Future<List<Conversation>> inbox({int offset = 0});
  Future<List<ChatMessage>> conversation(String partnerId, {DateTime? before});
  Future<void> sendDm(String partnerId, String body, {String? replyTo});
  /// Löscht eine eigene Nachricht für alle (kind: group/dm).
  Future<void> deleteMessage(String messageId, String kind);
  /// Ändert den Text einer eigenen Nachricht (braucht Spalte edited_at).
  Future<void> editMessage(String messageId, String kind, String body);
  /// Ob Bearbeiten/Antworten schon im Schema stehen.
  bool get chatEditing;
  /// "schreibt gerade…": flüchtiger Kanal ohne Datenbank.
  TypingRoom typingRoom(String room);
  /// Wer gerade in der App ist: flüchtiger Kanal ohne Datenbank (Belal 17.12.).
  OnlineRoom onlineRoom();
  /// Letzte Nachricht je Gruppen- oder Aktivitäts-Chat (kind: group/meetup),
  /// für die Zeilen im Postfach.
  Future<Map<String, ChatMessage>> lastChatMessages(String kind, List<String> ids);
  /// Eigene Chat-Einstellungen (Partner-Id → Einstellung).
  Future<Map<String, ChatPref>> chatPrefs();
  Future<void> setChatPref(String partnerId, {bool? pinned, DateTime? mutedUntil, bool unmute = false, DateTime? hiddenBefore, bool? unread});
  /// Standort mit Freunden teilen (freiwillig, gerundet, läuft nach 3 h ab).
  Future<void> shareLocation(double lat, double lng);
  Future<void> stopSharingLocation();
  Future<List<FriendLocation>> friendLocations();
  /// IDs der Test-Bots (profiles.is_demo), für den Test-Schalter "App leer".
  Future<Set<String>> demoUserIds();
  Future<void> markRead(String partnerId);
  /// Reagiert auf eine Chat-Nachricht (kind: group/dm); null nimmt die Reaktion weg.
  Future<void> reactMessage(String messageId, String kind, String? emoji);
  /// Schickt ein Foto in eine Gruppe (groupId) oder an eine Person (partnerId).
  Future<void> sendChatImage({String? groupId, String? partnerId, String? meetupId, required List<int> bytes, required String mime});
  /// Fragen der letzten 3 h an einem Spot, mit Antworten.
  Future<List<SpotQuestion>> questionsForSpot(String spotId);
  Future<void> askQuestion(String spotId, String body);
  /// Klappt nur, wenn man in den letzten 2 h dort eingecheckt hat.
  Future<void> answerQuestion(String questionId, String body);
  /// Reaktionen auf Momente: Emoji → Anzahl, plus die eigene.
  Future<Map<String, (Map<String, int>, String?)>> reactions(List<String> momentIds);
  Future<void> react(String momentId, String? emoji);
  Future<Set<String>> savedSpotIds();
  Future<void> setSaved(String spotId, bool saved);

  // Moderation und Konto
  Future<void> report(String type, String id, String reason);
  Future<void> block(String userId);
  Future<void> unblock(String userId);
  Future<List<LoclPerson>> blockedPeople();
  /// Lädt ein Profilbild hoch und setzt avatar_url.
  Future<void> uploadAvatar(List<int> bytes, String ext);
  Future<void> signInWithAppleIdToken(String idToken, String rawNonce, {String? fullName});
  Future<void> signInWithGoogleIdToken(String idToken, String? accessToken, {String? fullName});
  /// Schickt einen 6-stelligen Code per E-Mail (legt das Konto bei Bedarf an).
  Future<void> sendEmailCode(String email);
  Future<void> verifyEmailCode(String email, String code);
  Future<void> signOut();
  Future<void> deleteAccount();

  // ---------- Alter (dale ist ab 18) ----------
  /// Gespeichertes Geburtsdatum. null = noch nicht angegeben.
  /// Wirft einen Fehler, wenn die Abfrage nicht geht (z. B. Tabelle noch nicht da).
  Future<DateTime?> birthdate();
  Future<void> setBirthdate(DateTime date);
}

/// Echte Umsetzung mit Supabase.
/// Chats: so viele neueste Nachrichten beim Öffnen, so viele je "ältere laden".
const chatPage = 100;
const chatOlderPage = 50;
/// Postfach: Unterhaltungen je Seite.
const inboxPage = 50;

class SupabaseLoclApi implements LoclApi {
  SupabaseLoclApi([SupabaseClient? client]) : _db = client ?? Supabase.instance.client;
  final SupabaseClient _db;

  static const _spotCols =
      'id, google_place_id, category, lat, lng, hidden, name, kind, kind_label, address, district, opening_hours, website, fame, chain, '
      'photo_url, photo_credit, photo_license, photo_page';
  static const _personCols = 'id, display_name, username, avatar_url, bio, is_creator, is_demo, interests, figure';
  static const _eventCols =
      'id, spot_id, title, description, starts_at, ends_at, capacity, group_id, host:profiles!events_host_id_fkey($_personCols), group:groups(name), event_attendees(status)';
  static const _listCols =
      'id, title, description, is_public, owner_id, cover_url, owner:profiles!lists_owner_id_fkey($_personCols), list_spots(spot_id, position, added_at, note, media, media_url, media_type, media_credit), list_follows(count)';
  /// Spalten für offizielle Events (Ticketmaster) kommen mit einer Schema-Änderung; bis dahin ohne.
  bool? _eventExt;
  bool? _eventAttr;
  bool? _eventHours;
  Future<String> _ec() async {
    if (_eventExt == null) {
      try {
        await _db.from('events').select('source').limit(1);
        _eventExt = true;
      } catch (_) {
        _eventExt = false;
      }
      try {
        await _db.from('events').select('attribution').limit(1);
        _eventAttr = true;
      } catch (_) {
        _eventAttr = false;
      }
      try {
        await _db.from('events').select('hours').limit(1);
        _eventHours = true;
      } catch (_) {
        _eventHours = false;
      }
    }
    if (!_eventExt!) return _eventCols;
    return '$_eventCols, source, ticket_url, image_url, category, price_text${_eventAttr == true ? ', attribution' : ''}${_eventHours == true ? ', hours' : ''}';
  }
  static const _groupColsBase = 'id, name, about, city, owner_id, cover_url, group_members(count)';
  /// Spalte category kommt mit einer Schema-Änderung; bis dahin ohne.
  bool? _groupCat;
  Future<String> _gc() async {
    if (_groupCat == null) {
      try {
        await _db.from('groups').select('category').limit(1);
        _groupCat = true;
      } catch (_) {
        _groupCat = false;
      }
    }
    return _groupCat! ? '$_groupColsBase, category, women_only' : _groupColsBase;
  }

  @override
  String? get userId => _db.auth.currentUser?.id;

  @override
  Stream<void> get authChanges => _db.auth.onAuthStateChange.map((_) {});

  String get _uid {
    final id = userId;
    if (id == null) throw StateError('Nicht angemeldet');
    return id;
  }

  List<Map<String, dynamic>> _rows(dynamic data) =>
      [for (final r in (data as List)) Map<String, dynamic>.from(r as Map)];

  ({double dLat, double dLng}) _box(double lat, double radiusKm) {
    final dLat = radiusKm / 111.0;
    final dLng = radiusKm / (111.0 * math.cos(lat * math.pi / 180).abs().clamp(0.3, 1.0));
    return (dLat: dLat, dLng: dLng);
  }

  // ---------- Spots ----------
  @override
  Future<List<LoclSpot>> spotsNearby(double lat, double lng, {int radius = 1500}) async {
    try {
      final balanced = _balanced(lat, lng, radius);
      final res = await _db.functions.invoke('spots-nearby', body: {'lat': lat, 'lng': lng, 'radius': radius});
      final data = res.data;
      if (data is Map && data['spots'] is List) {
        final out = {for (final r in data['spots'] as List) LoclSpot.fromJson(Map<String, dynamic>.from(r as Map))};
        final seen = {for (final s in out) s.id};
        return [...out, for (final s in await balanced) if (seen.add(s.id)) s];
      }
    } catch (_) {
      // Außerhalb Deutschlands oder Funktion nicht erreichbar: direkt aus der Tabelle lesen.
    }
    return spotsInBox(lat, lng, radius: radius);
  }

  @override
  Future<List<LoclSpot>> spotsInBox(double lat, double lng, {int radius = 1500}) async {
    final b = _box(lat, radius / 1000);
    final data = await _db.from('spots').select(_spotCols)
        .gte('lat', lat - b.dLat).lte('lat', lat + b.dLat)
        .gte('lng', lng - b.dLng).lte('lng', lng + b.dLng)
        .eq('hidden', false)
        .order('fame', ascending: false)
        .limit(200);
    return [for (final r in _rows(data)) LoclSpot.fromJson(r)];
  }

  @override
  Future<List<LoclSpot>> spotsInArea(double lat, double lng, double km) async {
    final dLat = km / 111.0, dLng = km / (111.0 * math.cos(lat * math.pi / 180));
    final data = await _db.from('spots').select(_spotCols)
        .gte('lat', lat - dLat).lte('lat', lat + dLat)
        .gte('lng', lng - dLng).lte('lng', lng + dLng)
        .order('fame', ascending: false)
        .limit(600);
    return [for (final r in _rows(data)) LoclSpot.fromJson(r)];
  }

  @override
  Future<List<(String, int, String)>> topSpots() async {
    final data = await _db.from('top_spots').select('spot_id, rank, category');
    return [for (final r in _rows(data)) ('${r['spot_id']}', (r['rank'] as num).toInt(), '${r['category']}')];
  }

  @override
  Future<List<(String, int, String)>> localTop() async {
    final data = await _db.from('local_top').select('spot_id, rank, category').limit(1000);
    return [for (final r in _rows(data)) ('${r['spot_id']}', (r['rank'] as num).toInt(), '${r['category']}')];
  }

  /// Je Kategorie genug Orte im Umkreis (Belal 15.12.): spots-nearby liefert
  /// nur die 200 "bekanntesten", das waren am Odeonsplatz fast nur Kirchen.
  Future<List<LoclSpot>> _balanced(double lat, double lng, int radius) async {
    try {
      final data = await _db.rpc('spots_balanced', params: {'p_lat': lat, 'p_lng': lng, 'p_m': radius});
      return [for (final r in _rows(data)) LoclSpot.fromJson(r)];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<LoclSpot>> spotsByIds(List<String> ids) async {
    if (ids.isEmpty) return [];
    final data = await _db.from('spots').select(_spotCols).inFilter('id', ids);
    return [for (final r in _rows(data)) LoclSpot.fromJson(r)];
  }

  @override
  Future<Map<String, PlaceInfo>> placeCards(List<String> placeIds) async {
    final out = <String, PlaceInfo>{};
    for (var i = 0; i < placeIds.length; i += 20) {
      final chunk = placeIds.sublist(i, i + 20 > placeIds.length ? placeIds.length : i + 20);
      final res = await _db.functions.invoke('place-details', body: {'ids': chunk, 'level': 'card'});
      final data = res.data;
      if (data is Map && data['places'] is List) {
        for (final p in data['places'] as List) {
          final m = Map<String, dynamic>.from(p as Map);
          if (m['error'] == null) out['${m['id']}'] = PlaceInfo.fromJson(m);
        }
      }
    }
    return out;
  }

  @override
  Future<Map<String, String>> placeCovers(List<String> placeIds) async {
    final out = <String, String>{};
    for (var i = 0; i < placeIds.length; i += 12) {
      final chunk = placeIds.sublist(i, i + 12 > placeIds.length ? placeIds.length : i + 12);
      final res = await _db.functions.invoke('place-details', body: {'ids': chunk, 'level': 'cover'});
      final data = res.data;
      if (data is Map && data['places'] is List) {
        for (final p in data['places'] as List) {
          if (p is Map && p['cover'] is String) out['${p['id']}'] = p['cover'] as String;
        }
      }
    }
    return out;
  }

  @override
  Future<PlaceInfo?> placeFull(String placeId) async {
    final res = await _db.functions.invoke('place-details', body: {'ids': [placeId], 'level': 'full'});
    final data = res.data;
    if (data is Map && data['places'] is List && (data['places'] as List).isNotEmpty) {
      final m = Map<String, dynamic>.from((data['places'] as List).first as Map);
      if (m['error'] == null) return PlaceInfo.fromJson(m);
    }
    return null;
  }

  @override
  Future<Map<String, dynamic>?> weather(double lat, double lng) async {
    final res = await _db.functions.invoke('weather', body: {'lat': lat, 'lng': lng}).timeout(const Duration(seconds: 8));
    final data = res.data;
    if (data is! Map || data['error'] != null) return null;
    return Map<String, dynamic>.from(data);
  }

  @override
  Future<Map<String, dynamic>?> planDay({required String prompt, required String now, required List<Map<String, String>> spots, Map<String, String>? replace}) async {
    Analytics.capture(replace == null ? 'day_plan_requested' : 'day_plan_swap_wish', {'spots': spots.length});
    final res = await _db.functions
        .invoke('plan-day', body: {'prompt': prompt, 'now': now, 'spots': spots, if (replace != null) 'replace': replace})
        .timeout(const Duration(seconds: 45));
    final data = res.data;
    Analytics.capture('day_plan_received', {'ok': data is Map && data['stops'] != null, 'stops': data is Map && data['stops'] is List ? (data['stops'] as List).length : 0});
    if (data is! Map || data['stops'] == null) return null;
    return Map<String, dynamic>.from(data);
  }

  @override
  Future<List<LoclSpot>> searchPlaces(String q, double lat, double lng, {double? radiusKm}) async {
    final res = await _db.functions.invoke('places-search', body: {'q': q, 'lat': lat, 'lng': lng, if (radiusKm != null) 'radiusKm': radiusKm});
    final data = res.data;
    if (data is! Map || data['results'] is! List) return [];
    return [
      for (final r in data['results'] as List)
        if (r is Map && r['spotId'] != null)
          LoclSpot(
            id: '${r['spotId']}',
            placeId: '${r['placeId']}',
            category: '${r['category'] ?? 'other'}',
            lat: (r['lat'] as num?)?.toDouble(),
            lng: (r['lng'] as num?)?.toDouble(),
            info: PlaceInfo.fromJson(Map<String, dynamic>.from(r)),
          ),
    ];
  }

  // ---------- Momente ----------
  static const _momentCols =
      'id, spot_id, event_id, author_id, media_path, media_type, caption, media_credit, created_at, expires_at, author:profiles!moments_author_id_fkey($_personCols)';

  @override
  Future<List<LoclMoment>> momentsNear(double lat, double lng, double radiusKm) async {
    final b = _box(lat, radiusKm);
    final data = await _db.from('moments')
        .select('$_momentCols, spot:spots!inner(lat, lng)')
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .gte('spot.lat', lat - b.dLat).lte('spot.lat', lat + b.dLat)
        .gte('spot.lng', lng - b.dLng).lte('spot.lng', lng + b.dLng)
        .order('created_at', ascending: false)
        .limit(100);
    return [for (final r in _rows(data)) LoclMoment.fromJson(r)];
  }

  @override
  Future<List<LoclMoment>> momentsForSpot(String spotId) async {
    final data = await _db.from('moments').select(_momentCols)
        .eq('spot_id', spotId)
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .order('created_at', ascending: false)
        .limit(60);
    return [for (final r in _rows(data)) LoclMoment.fromJson(r)];
  }

  @override
  Future<Map<String, String>> mediaUrls(List<String> paths) async {
    if (paths.isEmpty || userId == null) return {};
    // Test-Bots (is_demo) zeigen teils das Google-Foto des Orts: nur live
    // geladen, nie gespeichert ("gplace/<place_id>").
    final google = [for (final p in paths) if (p.startsWith('gplace/')) p];
    final files = [for (final p in paths) if (!p.startsWith('gplace/')) p];
    final out = <String, String>{};
    if (files.isNotEmpty) {
      final signed = await _db.storage.from('moments').createSignedUrls(files, 3600);
      for (final s in signed) {
        out[s.path] = s.signedUrl;
      }
    }
    if (google.isNotEmpty) {
      try {
        final covers = await placeCovers([for (final p in google) p.substring(7)]);
        for (final p in google) {
          if (covers[p.substring(7)] case final url?) out[p] = url;
        }
      } catch (_) {}
    }
    return out;
  }

  @override
  Future<void> postMoment({
    required String spotId,
    String? eventId,
    required Uint8List bytes,
    required bool isVideo,
    required String extension,
    String? caption,
    required double lat,
    required double lng,
  }) async {
    final uid = _uid;
    final ext = extension.toLowerCase();
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
    final mime = switch (ext) {
      'png' => 'image/png',
      'heic' => 'image/heic',
      'mp4' => 'video/mp4',
      'mov' => 'video/quicktime',
      _ => isVideo ? 'video/mp4' : 'image/jpeg',
    };
    await _db.storage.from('moments').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
    try {
      await _db.from('moments').insert({
        'author_id': uid,
        'spot_id': spotId,
        'event_id': eventId,
        'media_path': path,
        'media_type': isVideo ? 'video' : 'image',
        'caption': (caption ?? '').trim().isEmpty ? null : caption!.trim(),
        'posted_lat': lat,
        'posted_lng': lng,
      });
    } catch (e) {
      await _db.storage.from('moments').remove([path]);
      rethrow;
    }
    Analytics.capture('moment_posted', {'media': isVideo ? 'video' : 'photo', 'at_event': eventId != null, 'caption': (caption ?? '').trim().isNotEmpty});
  }

  // ---------- Events ----------
  @override
  Future<List<LoclEvent>> eventsNear(double lat, double lng, double radiusKm) async {
    final b = _box(lat, radiusKm);
    final since = DateTime.now().subtract(const Duration(hours: 4)).toUtc().toIso8601String();
    final data = await _db.from('events')
        .select('${await _ec()}, spot:spots!inner(lat, lng)')
        .or('starts_at.gte.$since,ends_at.gte.${DateTime.now().toUtc().toIso8601String()}')
        .gte('spot.lat', lat - b.dLat).lte('spot.lat', lat + b.dLat)
        .gte('spot.lng', lng - b.dLng).lte('spot.lng', lng + b.dLng)
        .order('starts_at')
        .limit(300);
    return [for (final r in _rows(data)) LoclEvent.fromJson(r)];
  }

  @override
  Future<List<LoclEvent>> eventsForSpot(String spotId) async {
    final since = DateTime.now().subtract(const Duration(hours: 4)).toUtc().toIso8601String();
    final data = await _db.from('events').select(await _ec()).eq('spot_id', spotId)
        .or('starts_at.gte.$since,ends_at.gte.${DateTime.now().toUtc().toIso8601String()}').order('starts_at').limit(30);
    return [for (final r in _rows(data)) LoclEvent.fromJson(r)];
  }

  @override
  Future<List<LoclEvent>> eventsForGroup(String groupId) async {
    final since = DateTime.now().subtract(const Duration(hours: 4)).toUtc().toIso8601String();
    final data = await _db.from('events').select(await _ec()).eq('group_id', groupId).gte('starts_at', since).order('starts_at').limit(50);
    return [for (final r in _rows(data)) LoclEvent.fromJson(r)];
  }

  @override
  Future<LoclEvent?> event(String id) async {
    final data = await _db.from('events').select(await _ec()).eq('id', id).maybeSingle();
    return data == null ? null : LoclEvent.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<LoclEvent> createEvent({required String spotId, required String title, required DateTime start, String? description, String? groupId, bool isPublic = true}) async {
    final uid = _uid;
    final data = await _db.from('events').insert({
      'spot_id': spotId,
      'host_id': uid,
      'title': title.trim(),
      'description': (description ?? '').trim().isEmpty ? null : description!.trim(),
      'starts_at': start.toUtc().toIso8601String(),
      'group_id': groupId,
      'is_public': isPublic,
    }).select(await _ec()).single();
    await _db.from('event_attendees').upsert({'event_id': data['id'], 'user_id': uid, 'status': 'going'});
    return LoclEvent.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<Set<String>> myEventIds() async {
    if (userId == null) return {};
    final data = await _db.from('event_attendees').select('event_id').eq('user_id', userId!).eq('status', 'going').order('created_at', ascending: false).limit(500);
    return {for (final r in _rows(data)) '${r['event_id']}'};
  }

  @override
  Future<Set<String>> myInterestedEventIds() async {
    if (userId == null) return {};
    final data = await _db.from('event_attendees').select('event_id').eq('user_id', userId!).eq('status', 'interested').order('created_at', ascending: false).limit(500);
    return {for (final r in _rows(data)) '${r['event_id']}'};
  }

  @override
  Future<void> setEventStatus(String eventId, String? status) async {
    final uid = _uid;
    if (status != null) {
      await _db.from('event_attendees').upsert({'event_id': eventId, 'user_id': uid, 'status': status});
    } else {
      await _db.from('event_attendees').delete().eq('event_id', eventId).eq('user_id', uid);
    }
  }

  @override
  Future<void> setGoing(String eventId, bool going) async {
    final uid = _uid;
    if (going) {
      await _db.from('event_attendees').upsert({'event_id': eventId, 'user_id': uid, 'status': 'going'});
      Analytics.capture('event_going');
    } else {
      await _db.from('event_attendees').delete().eq('event_id', eventId).eq('user_id', uid);
    }
  }

  @override
  Future<List<LoclPerson>> attendees(String eventId) async {
    final data = await _db.from('event_attendees').select('user:profiles!event_attendees_user_id_fkey($_personCols)').eq('event_id', eventId).limit(50);
    return [
      for (final r in _rows(data))
        if (r['user'] is Map) LoclPerson.fromJson(Map<String, dynamic>.from(r['user'] as Map)),
    ];
  }

  // ---------- Listen ----------
  @override
  Future<List<LoclList>> listsOf(String userId) async {
    final data = await _db.from('lists').select(_listCols).eq('owner_id', userId).order('updated_at', ascending: false).limit(100);
    return [for (final r in _rows(data)) LoclList.fromJson(r)];
  }

  @override
  Future<List<LoclList>> followedLists() async {
    if (userId == null) return [];
    final ids = await _db.from('list_follows').select('list_id').eq('user_id', userId!).order('created_at', ascending: false).limit(100);
    final listIds = [for (final r in _rows(ids)) '${r['list_id']}'];
    if (listIds.isEmpty) return [];
    final data = await _db.from('lists').select(_listCols).inFilter('id', listIds);
    return [for (final r in _rows(data)) LoclList.fromJson(r)];
  }

  @override
  Future<List<LoclList>> publicLists({int limit = 30}) async {
    var q = _db.from('lists').select(_listCols).eq('is_public', true);
    if (userId != null) q = q.neq('owner_id', userId!);
    final data = await q.order('updated_at', ascending: false).limit(limit * 3);
    // Leere oder fast leere Listen nicht zeigen (wirken wie Datenmüll).
    final lists = [for (final r in _rows(data)) LoclList.fromJson(r)].where((l) => l.spotIds.length >= 3).toList();
    return rankLists(lists).take(limit).toList();
  }

  @override
  Future<LoclList?> list(String id) async {
    final data = await _db.from('lists').select(_listCols).eq('id', id).maybeSingle();
    return data == null ? null : LoclList.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<LoclList> createList(String title, {String? description, bool isPublic = false}) async {
    // Belal 14.12.: neue Listen sind erst privat (Entwurf), bis man sie veröffentlicht.
    final data = await _db.from('lists').insert({
      'owner_id': _uid,
      'title': title.trim(),
      'description': description,
      'is_public': isPublic,
    }).select(_listCols).single();
    Analytics.capture('list_created', {'public': isPublic});
    return LoclList.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<void> updateList(String listId, {String? title, String? description, String? coverUrl, bool clearCover = false, bool? isPublic}) async {
    await _db.from('lists').update({
      if (isPublic != null) 'is_public': isPublic,
      if (title != null) 'title': title.trim(),
      if (description != null) 'description': description.trim().isEmpty ? null : description.trim(),
      if (coverUrl != null || clearCover) 'cover_url': clearCover ? null : coverUrl,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', listId);
  }

  @override
  Future<void> updateListEntry(String listId, String spotId, {String? note, List<MediaItem>? media}) async {
    final m = media?.take(ListEntry.maxMedia).toList();
    await _db.from('list_spots').update({
      if (note != null) 'note': note.trim().isEmpty ? null : note.trim().substring(0, math.min(note.trim().length, 280)),
      // Neue Spalte media (Liste) plus das erste Medium in den alten Feldern,
      // damit ältere App-Versionen weiter ein Bild sehen.
      if (m != null) 'media': [for (final x in m) x.toJson()],
      if (m != null) 'media_url': m.isEmpty ? null : m.first.url,
      if (m != null) 'media_type': m.isEmpty ? null : m.first.type,
      if (m != null) 'media_credit': m.isEmpty ? null : m.first.credit,
    }).eq('list_id', listId).eq('spot_id', spotId);
  }

  /// Lädt ein Foto oder Video für eine Liste in den öffentlichen Bucket.
  @override
  Future<String> uploadListMedia(List<int> bytes, String mime) async {
    final ext = mime.startsWith('video') ? 'mp4' : (mime.contains('png') ? 'png' : 'jpg');
    final path = '$_uid/lists/${DateTime.now().millisecondsSinceEpoch}-${bytes.length}.$ext';
    // Eigener Speicher "media" (Profilbilder-Speicher erlaubt nur Fotos bis 5 MB).
    await _db.storage.from('media').uploadBinary(path, Uint8List.fromList(bytes), fileOptions: FileOptions(contentType: mime));
    return _db.storage.from('media').getPublicUrl(path);
  }

  @override
  Future<void> addToList(String listId, String spotId) async {
    await _db.from('list_spots').upsert({'list_id': listId, 'spot_id': spotId, 'position': DateTime.now().millisecondsSinceEpoch ~/ 1000});
    Analytics.capture('spot_added_to_list');
    await _db.from('lists').update({'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', listId);
  }

  @override
  Future<void> deleteList(String listId) async {
    await _db.from('lists').delete().eq('id', listId).eq('owner_id', _uid);
  }

  @override
  Future<void> reorderList(String listId, List<String> spotIds) async {
    for (var i = 0; i < spotIds.length; i++) {
      await _db.from('list_spots').update({'position': i + 1}).eq('list_id', listId).eq('spot_id', spotIds[i]);
    }
    await _db.from('lists').update({'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', listId);
  }

  @override
  Future<List<ActivityItem>> myActivity() async {
    final rows = _rows(await _db.rpc('my_activity'));
    final ids = {for (final r in rows) '${r['actor_id']}'}.toList();
    final people = <String, LoclPerson>{};
    if (ids.isNotEmpty) {
      final data = await _db.from('profiles').select(_personCols).inFilter('id', ids);
      for (final p in _rows(data)) {
        people['${p['id']}'] = LoclPerson.fromJson(p);
      }
    }
    return [
      for (final r in rows)
        if (people['${r['actor_id']}'] != null)
          ActivityItem(
            kind: '${r['kind']}',
            at: DateTime.parse('${r['at']}').toLocal(),
            actor: people['${r['actor_id']}']!,
            refId: r['ref_id'] == null ? null : '${r['ref_id']}',
            spotId: r['spot_id'] == null ? null : '${r['spot_id']}',
            label: r['label'] as String?,
          ),
    ];
  }

  @override
  Future<void> removeFromList(String listId, String spotId) =>
      _db.from('list_spots').delete().eq('list_id', listId).eq('spot_id', spotId);

  @override
  Future<void> setListFollow(String listId, bool follow) async {
    final uid = _uid;
    if (follow) {
      await _db.from('list_follows').upsert({'list_id': listId, 'user_id': uid});
      Analytics.capture('list_followed');
    } else {
      await _db.from('list_follows').delete().eq('list_id', listId).eq('user_id', uid);
    }
  }

  // ---------- Gruppen ----------
  @override
  Future<List<LoclGroup>> myGroups() async {
    if (userId == null) return [];
    final ids = await _db.from('group_members').select('group_id').eq('user_id', userId!).limit(100);
    final groupIds = [for (final r in _rows(ids)) '${r['group_id']}'];
    if (groupIds.isEmpty) return [];
    final data = await _db.from('groups').select(await _gc()).inFilter('id', groupIds);
    return [for (final r in _rows(data)) LoclGroup.fromJson(r)];
  }

  @override
  Future<List<(String, int)>> recommendedGroups(double? lat, double? lng) async {
    if (userId == null) return [];
    final data = await _db.rpc('recommended_groups', params: {'p_lat': lat, 'p_lng': lng});
    return [for (final r in _rows(data)) ('${r['group_id']}', (r['friends'] as num?)?.toInt() ?? 0)];
  }

  @override
  Future<List<LoclGroup>> publicGroups({int limit = 30}) async {
    final data = await _db.from('groups').select(await _gc()).eq('is_public', true).order('created_at', ascending: false).limit(limit);
    return [for (final r in _rows(data)) LoclGroup.fromJson(r)];
  }

  @override
  Future<LoclGroup?> group(String id) async {
    final data = await _db.from('groups').select(await _gc()).eq('id', id).maybeSingle();
    return data == null ? null : LoclGroup.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<LoclGroup> createGroup(String name, {String? about, String city = ''}) async {
    final data = await _db.from('groups').insert({
      'owner_id': _uid,
      'name': name.trim(),
      'about': (about ?? '').trim().isEmpty ? null : about!.trim(),
      'city': city,
    }).select(await _gc()).single();
    return LoclGroup.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<void> setMember(String groupId, bool member) async {
    final uid = _uid;
    if (member) {
      await _db.from('group_members').upsert({'group_id': groupId, 'user_id': uid, 'role': 'member'});
      Analytics.capture('group_joined');
    } else {
      await _db.from('group_members').delete().eq('group_id', groupId).eq('user_id', uid);
      Analytics.capture('group_left');
    }
  }

  // ---------- Leute ----------
  @override
  Future<LoclPerson?> profile(String id) async {
    final data = await _db.from('profiles').select(_personCols).eq('id', id).maybeSingle();
    return data == null ? null : LoclPerson.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<void> updateProfile({String? displayName, String? username, List<String>? interests, String? bio, int? figure}) async {
    final patch = <String, dynamic>{
      if (displayName != null) 'display_name': displayName.trim(),
      if (username != null) 'username': username.trim().toLowerCase(),
      if (interests != null) 'interests': interests,
      if (bio != null) 'bio': bio.trim().isEmpty ? null : bio.trim(),
      if (figure != null) 'figure': figure.clamp(0, 7),
    };
    if (patch.isEmpty) return;
    await _db.from('profiles').update(patch).eq('id', _uid);
    if (username != null) Analytics.capture('username_set');
    if (interests != null) Analytics.capture('interests_set', {'count': interests.length, 'interests': interests});
  }

  @override
  Future<void> savePushDevice(String token, double lat, double lng) async {
    double round(double v) => (v * 100).round() / 100;
    await _db.from('push_devices').upsert({
      'token': token, 'user_id': _uid, 'platform': 'ios',
      'last_lat': round(lat), 'last_lng': round(lng), 'seen_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  @override
  Future<List<LoclPerson>> groupMembers(String groupId, {int offset = 0, int limit = 50}) async {
    final data = await _db.from('group_members').select('user:profiles!group_members_user_id_fkey($_personCols)').eq('group_id', groupId)
        .order('role').order('joined_at').order('user_id').range(offset, offset + limit - 1);
    return [
      for (final r in _rows(data))
        if (r['user'] is Map) LoclPerson.fromJson(Map<String, dynamic>.from(r['user'] as Map)),
    ];
  }

  @override
  Future<Set<String>> groupHosts(String groupId) async {
    final data = await _db.from('group_members').select('user_id').eq('group_id', groupId).eq('role', 'host').limit(50);
    return {for (final r in _rows(data)) '${r['user_id']}'};
  }

  @override
  Future<void> updateGroup(String groupId, {String? name, String? about, String? coverUrl, String? category, bool? womenOnly}) async {
    await _db.from('groups').update({
      if (womenOnly != null) 'women_only': womenOnly,
      if (name != null) 'name': name.trim(),
      if (about != null) 'about': about.trim().isEmpty ? null : about.trim(),
      if (coverUrl != null) 'cover_url': coverUrl,
      if (category != null) 'category': category,
    }).eq('id', groupId);
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    await _db.from('groups').delete().eq('id', groupId).eq('owner_id', _uid);
  }

  @override
  Future<void> removeMember(String groupId, String userId) async {
    await _db.from('group_members').delete().eq('group_id', groupId).eq('user_id', userId);
  }

  bool? _meetupV2;
  @override
  bool get meetupChatV2 => _meetupV2 == true;

  @override
  Future<List<ChatMessage>> meetupMessages(String meetupId, {DateTime? before}) async {
    // 15.12.: vorher aufsteigend + limit(300) = die ÄLTESTEN 300. Jetzt die neuesten, alt nach neu.
    Future<dynamic> q(String extra) {
      var f = _db.from('meetup_messages')
          .select('id, body, created_at$extra, sender:profiles!meetup_messages_user_id_fkey($_personCols)')
          .eq('meetup_id', meetupId);
      if (before != null) f = f.lt('created_at', before.toUtc().toIso8601String());
      return f.order('created_at', ascending: false).limit(before == null ? chatPage : chatOlderPage);
    }
    dynamic data;
    if (_meetupV2 != false) {
      try {
        data = await q(', image_path, edited_at, reply_to');
        _meetupV2 = true;
      } catch (e) {
        if (!_isSchemaError(e)) rethrow;
        _meetupV2 = false;
      }
    }
    data ??= await q('');
    final rows = [for (final r in _rows(data).reversed) if (r['sender'] is Map) r];
    if (_meetupV2 == true) return _withExtras(rows, 'meetup');
    return [for (final r in rows) _msg(r)];
  }

  @override
  Future<(int, int)> myBadge() async {
    if (userId == null) return (0, 0);
    final rows = _rows(await _db.rpc('my_badge'));
    if (rows.isEmpty) return (0, 0);
    return ((rows.first['chats'] as num?)?.toInt() ?? 0, (rows.first['requests'] as num?)?.toInt() ?? 0);
  }

  @override
  Future<void> markMeetupRead(String meetupId) async {
    if (userId == null) return;
    await _db.from('meetup_reads').upsert({'user_id': _uid, 'meetup_id': meetupId, 'read_at': DateTime.now().toUtc().toIso8601String()});
  }

  @override
  Future<void> sendMeetupMessage(String meetupId, String body, {String? replyTo}) async {
    await _db.from('meetup_messages').insert({'meetup_id': meetupId, 'user_id': _uid, 'body': body,
      if (replyTo != null && meetupChatV2) 'reply_to': replyTo});
    Analytics.capture('chat_message_sent', {'chat': 'activity', 'reply': replyTo != null});
  }

  @override
  Future<void> setArrived(String meetupId) async {
    await _db.from('meetup_joins').update({'arrived_at': DateTime.now().toUtc().toIso8601String()})
        .eq('meetup_id', meetupId).eq('user_id', _uid);
    Analytics.capture('activity_arrived');
  }

  @override
  Future<String?> myGender() async {
    if (userId == null) return null;
    final r = await _db.from('user_private').select('gender').eq('user_id', _uid).maybeSingle();
    return r?['gender'] as String?;
  }

  @override
  Future<void> setGender(String? gender) async {
    await _db.from('user_private').update({'gender': gender}).eq('user_id', _uid);
  }

  @override
  Future<void> transferGroup(String groupId, String userId) async {
    await _db.rpc('transfer_group', params: {'p_group': groupId, 'p_new': userId});
  }

  @override
  Future<String?> myInviteCode() async {
    try {
      return await _db.rpc('my_invite_code') as String?;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<LoclPerson?> inviteInfo(String code) async {
    final rows = _rows(await _db.rpc('invite_info', params: {'p_code': code}));
    return rows.isEmpty ? null : LoclPerson.fromJson(rows.first);
  }

  @override
  Future<void> acceptInvite(String code) async {
    await _db.rpc('accept_invite', params: {'p_code': code});
    Analytics.capture('invite_accepted');
  }

  @override
  Future<void> setMemberRole(String groupId, String userId, bool admin) async {
    await _db.from('group_members').update({'role': admin ? 'host' : 'member'}).eq('group_id', groupId).eq('user_id', userId);
  }

  @override
  Future<String> usernameCheck(String name) async {
    try {
      final r = await _db.rpc('username_check', params: {'p_name': name});
      return '$r';
    } catch (_) {
      // Funktion noch nicht eingespielt: alte Prüfung.
      final n = name.trim().toLowerCase();
      if (!RegExp(r'^[a-z0-9_.]{3,24}$').hasMatch(n)) return 'invalid';
      final data = await _db.from('profiles').select('id').eq('username', n).neq('id', _uid).limit(1);
      return _rows(data).isEmpty ? 'ok' : 'taken';
    }
  }

  @override
  Future<List<LoclPerson>> friendPeople() async {
    if (userId == null) return [];
    final following = await followingPeople();
    if (following.isEmpty) return [];
    final data = await _db.from('follows').select('follower_id').eq('followee_id', _uid).inFilter('follower_id', [for (final p in following) p.id]);
    final back = {for (final r in _rows(data)) '${r['follower_id']}'};
    return [for (final p in following) if (back.contains(p.id)) p];
  }

  @override
  Future<List<(String, DateTime)>> myVisits() async {
    if (userId == null) return [];
    final data = await _db.from('spot_visits').select('spot_id, last_visit_at').eq('user_id', _uid).order('last_visit_at', ascending: false).limit(500);
    return [for (final r in _rows(data)) ('${r['spot_id']}', DateTime.tryParse('${r['last_visit_at']}')?.toLocal() ?? DateTime.now())];
  }

  @override
  Future<List<(String, DateTime)>> mySaves() async {
    if (userId == null) return [];
    try {
      final data = await _db.from('spot_saves').select('spot_id, created_at').eq('user_id', _uid).order('created_at', ascending: false).limit(500);
      return [for (final r in _rows(data)) ('${r['spot_id']}', DateTime.tryParse('${r['created_at']}')?.toLocal() ?? DateTime.now())];
    } catch (_) {
      final data = await _db.from('spot_saves').select('spot_id').eq('user_id', _uid).limit(500);
      return [for (final r in _rows(data)) ('${r['spot_id']}', DateTime.now())];
    }
  }

  @override
  Future<UserSettings> mySettings() async {
    if (userId == null) return const UserSettings();
    try {
      Map<String, dynamic>? r;
      try {
        r = await _db.from('user_settings')
            .select('dm_from, push_prefs, quiet_start, quiet_end, show_people, suggest_me, share_spots, show_age')
            .eq('user_id', _uid).maybeSingle();
      } catch (_) {
        // Datenbank noch ohne People-Spalten (Migration people): alte Auswahl.
        r = await _db.from('user_settings').select('dm_from, push_prefs, quiet_start, quiet_end').eq('user_id', _uid).maybeSingle();
      }
      return r == null ? const UserSettings() : UserSettings.fromJson(r);
    } catch (_) {
      return const UserSettings();
    }
  }

  @override
  Future<void> saveSettings(UserSettings s) async {
    final row = {'user_id': _uid, ...s.toJson(), 'updated_at': DateTime.now().toUtc().toIso8601String()};
    try {
      await _db.from('user_settings').upsert(row);
    } on PostgrestException catch (e) {
      // Datenbank noch ohne People-Spalten: ohne sie speichern.
      if (!'${e.message}'.contains('column')) rethrow;
      for (final k in const ['show_people', 'suggest_me', 'share_spots', 'show_age']) {
        row.remove(k);
      }
      await _db.from('user_settings').upsert(row);
    }
  }

  @override
  Future<PeopleCommon?> peopleCommon(String personId) async {
    if (userId == null || personId == userId) return null;
    try {
      final r = await _db.rpc('people_common', params: {'p_other': personId});
      return r is Map ? PeopleCommon.fromJson(Map<String, dynamic>.from(r)) : null;
    } catch (e) {
      debugPrint('people_common: $e');
      return null;
    }
  }

  @override
  Future<List<PeopleSuggestion>> peopleSuggestions() async {
    if (userId == null) return [];
    try {
      final r = await _db.rpc('people_suggestions');
      return [for (final j in (r as List? ?? const [])) PeopleSuggestion.fromJson(Map<String, dynamic>.from(j as Map))];
    } catch (e) {
      debugPrint('people_suggestions: $e');
      return [];
    }
  }

  @override
  Future<void> saveTaste(Map<String, dynamic> taste) async {
    if (userId == null) return;
    try {
      await _db.from('user_settings').upsert({'user_id': _uid, 'taste': taste});
    } catch (e) {
      // Ältere Datenbank ohne Spalte taste: bleibt lokal gespeichert.
      debugPrint('saveTaste: $e');
    }
  }

  @override
  Future<Map<String, dynamic>?> savedTaste() async {
    if (userId == null) return null;
    try {
      final r = await _db.from('user_settings').select('taste').eq('user_id', _uid).maybeSingle();
      final t = r?['taste'];
      return t is Map ? Map<String, dynamic>.from(t) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<LoclSpot>> tasteSpotPool(Set<String> kinds) async {
    final base = () => _db.from('spots').select(_spotCols).eq('hidden', false).not('name', 'is', null).eq('chain', false);
    final res = await Future.wait([
      base().inFilter('kind', kinds.toList()).order('fame', ascending: false, nullsFirst: false).limit(1200),
      // Bayerische Wirtshäuser stehen oft nur als "restaurant" mit Beschreibung.
      base().eq('kind', 'restaurant').or('kind_label.ilike.*bayer*,kind_label.ilike.*regional*,kind_label.ilike.*deutsch*')
          .order('fame', ascending: false, nullsFirst: false).limit(80),
      // Seen und Isar-Stellen haben oft keine Art.
      base().eq('category', 'outdoor').or('name.ilike.*see,name.ilike.*weiher,name.eq.Flaucher,name.eq.Eisbachwelle').limit(60),
    ]);
    return [for (final data in res) for (final r in _rows(data)) LoclSpot.fromJson(r)];
  }

  @override
  Future<Map<String, String>> favSpots() async {
    if (userId == null) return {};
    try {
      final data = await _db.from('fav_spots').select('spot_id, kind').eq('user_id', _uid).limit(200);
      return {for (final r in _rows(data)) '${r['spot_id']}': '${r['kind']}'};
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> setFavSpot(String spotId, String? kind) async {
    if (kind != null) {
      await _db.from('fav_spots').upsert({'user_id': _uid, 'spot_id': spotId, 'kind': kind});
    } else {
      await _db.from('fav_spots').delete().eq('user_id', _uid).eq('spot_id', spotId);
    }
  }

  @override
  Future<Map<String, dynamic>?> myTaste({bool force = false}) async {
    if (userId == null) return null;
    try {
      final r = await _db.rpc('my_taste', params: {'p_force': force});
      return r is Map ? Map<String, dynamic>.from(r) : null;
    } catch (e) {
      // Datenbank noch ohne Migration taste: neutral weiter.
      debugPrint('my_taste: $e');
      return null;
    }
  }

  @override
  Future<Map<String, (int, int)>> itemStats() async {
    try {
      final rows = await _db.from('item_stats').select('kind, ref, saves, recs').or('saves.gte.2,recs.gte.2').limit(10000);
      return {
        for (final r in rows) '${r['kind']}:${r['ref']}': ((r['saves'] as num?)?.toInt() ?? 0, (r['recs'] as num?)?.toInt() ?? 0),
      };
    } catch (e) {
      // Datenbank noch ohne Migration item_stats: ohne Zahlen weiter.
      debugPrint('item_stats: $e');
      return {};
    }
  }

  @override
  Future<void> logShare(String kind, String id) async {
    if (userId == null) return;
    try {
      await _db.from('share_log').insert({'kind': kind, 'ref': id});
    } catch (_) {}
  }

  @override
  Future<void> setDismissed(String spotId, bool on) async {
    if (userId == null) return;
    if (on) {
      await _db.from('spot_dismiss').upsert({'user_id': _uid, 'spot_id': spotId});
    } else {
      await _db.from('spot_dismiss').delete().eq('user_id', _uid).eq('spot_id', spotId);
    }
  }

  @override
  Future<bool?> personalizeOn() async {
    if (userId == null) return null;
    try {
      final r = await _db.from('user_settings').select('personalize').eq('user_id', _uid).maybeSingle();
      return r == null ? true : r['personalize'] != false;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> setPersonalize(bool on) async {
    await _db.from('user_settings').upsert({'user_id': _uid, 'personalize': on});
  }

  @override
  Future<void> resetTaste() async {
    await _db.rpc('reset_taste');
  }

  @override
  Future<void> sendFeedback(String topic, String body, {String? appVersion, String? device}) async {
    await _db.from('feedback').insert({'user_id': _uid, 'topic': topic, 'body': body.trim(), 'app_version': appVersion, 'device': device});
  }

  @override
  Future<List<DaleRegion>> regions() async {
    try {
      final data = await _db.from('regions').select('id,name,lat,lng,radius_km').eq('live', true).order('sort');
      return [for (final r in _rows(data)) DaleRegion.fromJson(r)];
    } catch (e) {
      debugPrint('regions: $e');
      return [];
    }
  }

  @override
  Future<void> joinWaitlist({required String city, String? email, bool push = false, double? lat, double? lng}) async {
    double? round(double? v) => v == null ? null : (v * 10).round() / 10;
    await _db.rpc('join_waitlist', params: {
      'p_city': city.trim(),
      'p_email': (email == null || email.trim().isEmpty) ? null : email.trim(),
      'p_push': push,
      'p_lat': round(lat),
      'p_lng': round(lng),
      'p_source': 'app',
    });
  }

  @override
  Future<List<LoclPerson>> followingPeople() async {
    if (userId == null) return [];
    final ids = await followingIds();
    if (ids.isEmpty) return [];
    final data = await _db.from('profiles').select(_personCols).inFilter('id', ids.toList()).limit(200);
    return [for (final r in _rows(data)) LoclPerson.fromJson(r)];
  }

  @override
  Future<List<LoclPerson>> searchPeople(String q) async {
    final term = q.trim().replaceAll(RegExp(r'[%,()]'), '');
    if (term.length < 2) return [];
    final data = await _db.from('profiles').select(_personCols)
        .or('username.ilike.$term%,display_name.ilike.%$term%')
        .limit(20);
    return [for (final r in _rows(data)) if (r['id'] != userId) LoclPerson.fromJson(r)];
  }

  @override
  Future<Set<String>> followingIds() async {
    if (userId == null) return {};
    final data = await _db.from('follows').select('followee_id').eq('follower_id', userId!).limit(2000);
    return {for (final r in _rows(data)) '${r['followee_id']}'};
  }

  @override
  Future<void> setFollow(String personId, bool follow) async {
    final uid = _uid;
    if (follow) {
      await _db.from('follows').upsert({'follower_id': uid, 'followee_id': personId});
      Analytics.capture('person_followed');
    } else {
      await _db.from('follows').delete().eq('follower_id', uid).eq('followee_id', personId);
    }
  }

  @override
  Future<Map<String, ProfileStats>> profileStats(List<String> ids) async {
    if (ids.isEmpty || userId == null) return {};
    final rows = _rows(await _db.rpc('profile_stats', params: {'p_ids': ids.take(100).toList()}));
    int n(Object? v) => (v as num?)?.toInt() ?? 0;
    return {
      for (final r in rows)
        '${r['user_id']}': ProfileStats(moments: n(r['moments']), activities: n(r['activities']), visits: n(r['visits']), friends: n(r['friends'])),
    };
  }

  @override
  Future<int> followerCount(String personId) async {
    // Nur zählen (HEAD), nicht alle Zeilen laden.
    return await _db.from('follows').count(CountOption.exact).eq('followee_id', personId);
  }

  @override
  Future<List<String>> visitedSpotIds(String userId) async {
    final data = await _db.from('spot_visits').select('spot_id').eq('user_id', userId).order('last_visit_at', ascending: false).limit(60);
    return [for (final r in _rows(data)) '${r['spot_id']}'];
  }

  @override
  Future<List<SpotVisit>> visitsForSpot(String spotId, Set<String> people) async {
    if (people.isEmpty || userId == null) return [];
    // Ohne Zeitpunkte: nur wer hier war bzw. was empfohlen hat.
    final rows = _rows(await _db.rpc('spot_recommendations', params: {'p_spot': spotId, 'p_people': people.take(200).toList()}));
    if (rows.isEmpty) return [];
    final ids = [for (final r in rows) '${r['user_id']}'];
    final profiles = _rows(await _db.from('profiles').select(_personCols).inFilter('id', ids));
    final byId = {for (final p in profiles) '${p['id']}': LoclPerson.fromJson(p)};
    return [
      for (final r in rows)
        if (byId['${r['user_id']}'] != null)
          SpotVisit(person: byId['${r['user_id']}']!, quote: r['quote'] as String?, recommended: r['recommended'] == true),
    ];
  }

  @override
  Future<void> planVisit(String spotId, DateTime arriveAt) async {
    await _db.from('spot_plans').upsert({'user_id': _uid, 'spot_id': spotId, 'arrive_at': arriveAt.toUtc().toIso8601String()});
  }

  @override
  Future<List<(LoclPerson, DateTime)>> plansForSpot(String spotId) async {
    final since = DateTime.now().toUtc().subtract(const Duration(minutes: 30)).toIso8601String();
    final data = await _db.from('spot_plans')
        .select('arrive_at, user:profiles!spot_plans_user_id_fkey($_personCols)')
        .eq('spot_id', spotId).gte('arrive_at', since).order('arrive_at').limit(20);
    return [
      for (final r in _rows(data))
        if (r['user'] is Map)
          (LoclPerson.fromJson(Map<String, dynamic>.from(r['user'] as Map)), DateTime.parse('${r['arrive_at']}').toLocal()),
    ];
  }

  @override
  Future<List<(String, int)>> groupSpots(String groupId) async {
    final data = await _db.rpc('group_spots', params: {'p_group': groupId});
    return [for (final r in _rows(data)) ('${r['spot_id']}', (r['members'] as num?)?.toInt() ?? 0)];
  }

  @override
  Future<List<(String, int)>> spotGroups(String spotId) async {
    final data = await _db.rpc('spot_groups', params: {'p_spot': spotId});
    return [for (final r in _rows(data)) ('${r['group_id']}', (r['members'] as num?)?.toInt() ?? 0)];
  }

  @override
  Future<List<LoclMeetup>> meetups() async {
    final now = DateTime.now().toUtc().toIso8601String();
    Future<dynamic> q(String extra) => _db.from('meetups')
        .select('id, spot_id, starts_at, note, activity, group_id, event_id, area_lat, area_lng, spots_needed, image_url$extra, host:profiles!meetups_host_id_fkey($_personCols), '
            'joins:meetup_joins(status, user:profiles!meetup_joins_user_id_fkey($_personCols))')
        .gt('expires_at', now).order('starts_at', nullsFirst: false).limit(80);
    dynamic data;
    try {
      data = await q(', kind, join_mode');
    } on PostgrestException {
      data = await q(''); // Schema ohne Gesuche (vor Migration gesuche)
    }
    List<LoclPerson> people(Map r, bool Function(String?) ok) => [
          for (final j in (r['joins'] as List? ?? const []))
            if (j is Map && j['user'] is Map && ok(j['status'] as String?)) LoclPerson.fromJson(Map<String, dynamic>.from(j['user'] as Map)),
        ];
    return [
      for (final r in _rows(data))
        if (r['host'] is Map)
          LoclMeetup(
            id: '${r['id']}',
            spotId: r['spot_id'] == null ? null : '${r['spot_id']}',
            startsAt: r['starts_at'] == null ? null : DateTime.parse('${r['starts_at']}').toLocal(),
            note: r['note'] as String?,
            activity: r['activity'] as String?,
            groupId: r['group_id'] == null ? null : '${r['group_id']}',
            eventId: r['event_id'] == null ? null : '${r['event_id']}',
            areaLat: (r['area_lat'] as num?)?.toDouble(),
            areaLng: (r['area_lng'] as num?)?.toDouble(),
            spotsNeeded: (r['spots_needed'] as num?)?.toInt(),
            imageUrl: r['image_url'] as String?,
            kind: (r['kind'] as String?) ?? 'activity',
            joinMode: (r['join_mode'] as String?) ?? 'open',
            host: LoclPerson.fromJson(Map<String, dynamic>.from(r['host'] as Map)),
            joiners: people(r, (st) => st == null || st == 'going'),
            interested: people(r, (st) => st == 'interested'),
            requested: people(r, (st) => st == 'requested'),
            declined: people(r, (st) => st == 'declined'),
          ),
    ];
  }

  @override
  Future<void> updateMeetup(String id, {String? note, String? activity, int? spotsNeeded, bool clearSpotsNeeded = false, String? joinMode, String? spotId, bool clearSpot = false}) async {
    await _db.from('meetups').update({
      if (note != null) 'note': note.trim(),
      if (activity != null) 'activity': activity,
      if (spotsNeeded != null) 'spots_needed': spotsNeeded,
      if (clearSpotsNeeded) 'spots_needed': null,
      if (joinMode != null) 'join_mode': joinMode,
      if (spotId != null) 'spot_id': spotId,
      if (clearSpot) 'spot_id': null,
    }).eq('id', id).eq('host_id', _uid);
  }

  @override
  Future<void> closeMeetup(String id) async {
    await _db.from('meetups').update({'expires_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id).eq('host_id', _uid);
  }

  @override
  Future<void> deleteMeetup(String id) async {
    await _db.from('meetups').delete().eq('id', id).eq('host_id', _uid);
  }

  @override
  Future<void> setJoinStatus(String meetupId, String userId, String status) async {
    await _db.from('meetup_joins').update({'status': status}).eq('meetup_id', meetupId).eq('user_id', userId);
  }

  @override
  Future<void> createMeetup({String? spotId, DateTime? startsAt, String? note, String? activity, String? groupId, String? eventId, double? lat, double? lng, int? spotsNeeded, String? imageUrl, String kind = 'activity', String joinMode = 'open'}) async {
    // Ohne Ort nur grob die Gegend speichern (auf ca. 1 km gerundet).
    double round(double v) => (v * 100).round() / 100;
    await _db.from('meetups').insert({
      'host_id': _uid,
      if (spotId != null) 'spot_id': spotId,
      if (startsAt != null) 'starts_at': startsAt.toUtc().toIso8601String(),
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      if (activity != null) 'activity': activity,
      if (groupId != null) 'group_id': groupId,
      if (eventId != null) 'event_id': eventId,
      if (spotsNeeded != null) 'spots_needed': spotsNeeded,
      if (imageUrl != null) 'image_url': imageUrl,
      if (kind != 'activity') 'kind': kind,
      if (joinMode != 'open') 'join_mode': joinMode,
      if (spotId == null && lat != null && lng != null) ...{'area_lat': round(lat), 'area_lng': round(lng)},
    });
    Analytics.capture('activity_started', {
      'kind': kind,
      'join_mode': joinMode,
      'has_spot': spotId != null,
      'has_time': startsAt != null,
      'in_group': groupId != null,
      'at_event': eventId != null,
      'activity': activity,
      'spots_needed': spotsNeeded,
    });
  }

  @override
  Future<void> setMeetupStatus(String meetupId, String? status) async {
    if (status != null) {
      await _db.from('meetup_joins').upsert({'meetup_id': meetupId, 'user_id': _uid, 'status': status});
      Analytics.capture(status == 'going' ? 'activity_joined' : 'activity_interested', {'status': status});
    } else {
      await _db.from('meetup_joins').delete().eq('meetup_id', meetupId).eq('user_id', _uid);
      Analytics.capture('activity_left');
    }
  }

  @override
  Future<void> setMeetupJoined(String meetupId, bool joined) async {
    if (joined) {
      await _db.from('meetup_joins').upsert({'meetup_id': meetupId, 'user_id': _uid});
      Analytics.capture('activity_joined');
    } else {
      await _db.from('meetup_joins').delete().eq('meetup_id', meetupId).eq('user_id', _uid);
      Analytics.capture('activity_left');
    }
  }

  // ---------- Chats ----------
  /// Hängt Fotos (signierte Links) und Reaktionen an. Fehlt das Schema noch, bleibt es bei Text.
  Future<List<ChatMessage>> _withExtras(List<Map<String, dynamic>> rows, String kind) async {
    final msgs = [for (final r in rows) _msg(r)];
    final paths = [for (final r in rows) if (r['image_path'] is String) r['image_path'] as String];
    final urls = <String, String>{};
    if (paths.isNotEmpty) {
      try {
        final signed = await _db.storage.from('chat').createSignedUrls(paths, 3600);
        for (final x in signed) { urls[x.path] = x.signedUrl; }
      } catch (_) {}
    }
    final counts = <String, Map<String, int>>{};
    final mine = <String, String>{};
    if (msgs.isNotEmpty) {
      try {
        final data = await _db.from('message_reactions').select('message_id, user_id, emoji')
            .eq('kind', kind).inFilter('message_id', [for (final m in msgs) m.id]);
        for (final r in _rows(data)) {
          final id = '${r['message_id']}', e = '${r['emoji']}';
          (counts[id] ??= {})[e] = (counts[id]![e] ?? 0) + 1;
          if (r['user_id'] == _uid) mine[id] = e;
        }
      } catch (_) {}
    }
    return [
      for (var i = 0; i < msgs.length; i++)
        msgs[i].withExtras(
          imageUrl: rows[i]['image_path'] is String ? urls[rows[i]['image_path']] : null,
          reactions: counts[msgs[i].id],
          myReaction: mine[msgs[i].id],
        ),
    ];
  }

  @override
  Future<void> reactMessage(String messageId, String kind, String? emoji) async {
    if (emoji == null) {
      await _db.from('message_reactions').delete().match({'message_id': messageId, 'kind': kind, 'user_id': _uid});
    } else {
      await _db.from('message_reactions').upsert({'message_id': messageId, 'kind': kind, 'user_id': _uid, 'emoji': emoji});
    }
  }

  @override
  Future<void> sendChatImage({String? groupId, String? partnerId, String? meetupId, required List<int> bytes, required String mime}) async {
    final ext = mime.contains('png') ? 'png' : 'jpg';
    final path = '$_uid/${DateTime.now().millisecondsSinceEpoch}-${bytes.length}.$ext';
    await _db.storage.from('chat').uploadBinary(path, Uint8List.fromList(bytes), fileOptions: FileOptions(contentType: mime));
    if (meetupId != null) {
      await _db.from('meetup_messages').insert({'meetup_id': meetupId, 'user_id': _uid, 'body': '📷 Foto', 'image_path': path});
    } else if (groupId != null) {
      await _db.from('group_messages').insert({'group_id': groupId, 'user_id': _uid, 'body': '📷 Foto', 'image_path': path});
    } else {
      await _db.from('direct_messages').insert({'sender_id': _uid, 'recipient_id': partnerId, 'body': '📷 Foto', 'image_path': path});
    }
    Analytics.capture('chat_message_sent', {'chat': meetupId != null ? 'activity' : groupId != null ? 'group' : 'dm', 'image': true});
  }
  ChatMessage _msg(Map<String, dynamic> r) => ChatMessage(
        id: '${r['id']}',
        sender: LoclPerson.fromJson(Map<String, dynamic>.from(r['sender'] as Map)),
        body: '${r['body']}',
        createdAt: DateTime.parse('${r['created_at']}').toLocal(),
        readAt: r['read_at'] == null ? null : DateTime.tryParse('${r['read_at']}')?.toLocal(),
        editedAt: r['edited_at'] == null ? null : DateTime.tryParse('${r['edited_at']}')?.toLocal(),
        replyTo: r['reply_to'] == null ? null : '${r['reply_to']}',
      );

  /// Fehlt eine Spalte oder Beziehung im Schema? (Nicht: Netz, Zeitüberschreitung.)
  static bool _isSchemaError(Object e) =>
      e is PostgrestException && const {'42703', 'PGRST204', 'PGRST200', '42P01'}.contains(e.code);

  /// null = noch nicht geprüft; danach, ob edited_at/reply_to existieren.
  bool? _chatV2;
  @override
  bool get chatEditing => _chatV2 == true;

  /// Lädt mit den neuesten Spalten und fällt auf ältere Schemata zurück.
  Future<dynamic> _chatQuery(Future<dynamic> Function(String extra) q) async {
    if (_chatV2 != false) {
      try {
        final d = await q(', image_path, edited_at, reply_to');
        _chatV2 = true;
        return d;
      } catch (e) {
        // Senior-Check 14.12.: nur bei fehlender Spalte zurückfallen. Ein
        // Netzfehler schaltete sonst Bilder/Bearbeiten bis zum Neustart ab.
        if (!_isSchemaError(e)) rethrow;
        _chatV2 = false;
      }
    }
    try {
      return await q(', image_path');
    } catch (e) {
      if (!_isSchemaError(e)) rethrow;
      return q('');
    }
  }

  @override
  Future<List<ChatMessage>> groupMessages(String groupId, {Duration window = const Duration(hours: 6), DateTime? before}) async {
    Future<dynamic> q(String extra) {
      var f = _db.from('group_messages')
          .select('id, body, created_at$extra, sender:profiles!group_messages_user_id_fkey($_personCols)')
          .eq('group_id', groupId)
          // Gruppen-Chats sind flüchtig: nur die letzten 6 Stunden.
          .gte('created_at', DateTime.now().toUtc().subtract(window).toIso8601String());
      if (before != null) f = f.lt('created_at', before.toUtc().toIso8601String());
      return f.order('created_at', ascending: false).limit(before == null ? chatPage : chatOlderPage);
    }
    final data = await _chatQuery(q);
    return _withExtras([for (final r in _rows(data).reversed) if (r['sender'] is Map) r], 'group');
  }

  @override
  Future<void> sendGroupMessage(String groupId, String body, {String? replyTo}) async {
    await _db.from('group_messages').insert({'group_id': groupId, 'user_id': _uid, 'body': body,
      if (replyTo != null && chatEditing) 'reply_to': replyTo});
    Analytics.capture('chat_message_sent', {'chat': 'group', 'reply': replyTo != null});
  }

  @override
  Future<void> deleteMessage(String messageId, String kind) async {
    final table = kind == 'dm' ? 'direct_messages' : kind == 'meetup' ? 'meetup_messages' : 'group_messages';
    await _db.from(table).delete()
        .eq('id', messageId).eq(kind == 'dm' ? 'sender_id' : 'user_id', _uid);
  }

  @override
  Future<void> editMessage(String messageId, String kind, String body) async {
    await _db.from(kind == 'dm' ? 'direct_messages' : kind == 'meetup' ? 'meetup_messages' : 'group_messages').update({'body': body})
        .eq('id', messageId).eq(kind == 'dm' ? 'sender_id' : 'user_id', _uid);
  }

  @override
  TypingRoom typingRoom(String room) {
    final me = _db.auth.currentUser?.id;
    if (me == null) return NoTypingRoom();
    final meta = _db.auth.currentUser?.userMetadata;
    final name = '${meta?['full_name'] ?? meta?['name'] ?? 'Jemand'}'.split(' ').first;
    return _SupabaseTypingRoom(_db, room, me, name);
  }

  @override
  OnlineRoom onlineRoom() {
    final me = _db.auth.currentUser?.id;
    if (me == null) return NoOnlineRoom();
    return _SupabaseOnlineRoom(_db, me);
  }

  @override
  Future<Map<String, ChatMessage>> lastChatMessages(String kind, List<String> ids) async {
    if (ids.isEmpty || userId == null) return {};
    final table = kind == 'meetup' ? 'meetup_messages' : 'group_messages';
    final key = kind == 'meetup' ? 'meetup_id' : 'group_id';
    var q = _db.from(table)
        .select('id, $key, body, created_at, sender:profiles!${table}_user_id_fkey($_personCols)')
        .inFilter(key, ids);
    // Gruppen-Chats sind flüchtig (6 Std.), ältere Nachrichten zeigen wir nicht.
    if (kind != 'meetup') q = q.gt('created_at', DateTime.now().toUtc().subtract(const Duration(hours: 6)).toIso8601String());
    final data = await q.order('created_at', ascending: false).limit(ids.length * 4 + 20);
    final out = <String, ChatMessage>{};
    for (final r in _rows(data)) {
      final id = '${r[key]}';
      if (out.containsKey(id) || r['sender'] is! Map) continue;
      out[id] = ChatMessage(
        id: '${r['id']}',
        sender: LoclPerson.fromJson(Map<String, dynamic>.from(r['sender'] as Map)),
        body: '${r['body'] ?? ''}',
        createdAt: DateTime.parse('${r['created_at']}').toLocal(),
      );
    }
    return out;
  }

  @override
  Future<Map<String, ChatPref>> chatPrefs() async {
    try {
      final data = await _db.from('chat_prefs').select('partner_id, pinned, muted_until, hidden_before, marked_unread').eq('user_id', _uid).limit(500);
      return {
        for (final r in _rows(data))
          '${r['partner_id']}': ChatPref(
            pinned: r['pinned'] == true,
            mutedUntil: DateTime.tryParse('${r['muted_until']}')?.toLocal(),
            hiddenBefore: DateTime.tryParse('${r['hidden_before']}')?.toLocal(),
            unread: r['marked_unread'] == true,
          ),
      };
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> setChatPref(String partnerId, {bool? pinned, DateTime? mutedUntil, bool unmute = false, DateTime? hiddenBefore, bool? unread}) async {
    await _db.from('chat_prefs').upsert({
      'user_id': _uid,
      'partner_id': partnerId,
      if (pinned != null) 'pinned': pinned,
      if (mutedUntil != null) 'muted_until': mutedUntil.toUtc().toIso8601String(),
      if (unmute) 'muted_until': null,
      if (hiddenBefore != null) 'hidden_before': hiddenBefore.toUtc().toIso8601String(),
      if (unread != null) 'marked_unread': unread,
    });
  }

  @override
  Future<void> shareLocation(double lat, double lng) async {
    // Die Datenbank rundet zusätzlich auf ~1 km und setzt das Ablaufdatum.
    await _db.from('friend_locations').upsert({'user_id': _uid, 'lat': lat, 'lng': lng});
  }

  @override
  Future<void> stopSharingLocation() async {
    await _db.from('friend_locations').delete().eq('user_id', _uid);
  }

  @override
  Future<Set<String>> demoUserIds() async {
    final data = await _db.from('profiles').select('id').eq('is_demo', true).limit(1000);
    return {for (final r in _rows(data)) r['id'] as String};
  }

  @override
  Future<List<FriendLocation>> friendLocations() async {
    try {
      final data = await _db.from('friend_locations')
          .select('lat, lng, updated_at, person:profiles!friend_locations_user_id_fkey($_personCols)')
          .neq('user_id', _uid).gt('expires_at', DateTime.now().toUtc().toIso8601String()).limit(200);
      return [
        for (final r in _rows(data))
          if (r['person'] is Map)
            FriendLocation(
              person: LoclPerson.fromJson(Map<String, dynamic>.from(r['person'] as Map)),
              lat: (r['lat'] as num).toDouble(),
              lng: (r['lng'] as num).toDouble(),
              updatedAt: DateTime.parse('${r['updated_at']}').toLocal(),
            ),
      ];
    } catch (_) {
      return [];
    }
  }

  bool? _convRpc;

  @override
  Future<List<Conversation>> inbox({int offset = 0}) async {
    final me = _uid;
    if (_convRpc != false) {
      try {
        final rows = _rows(await _db.rpc('my_conversations', params: {'p_offset': offset, 'p_limit': inboxPage}));
        _convRpc = true;
        final ids = {me, for (final r in rows) '${r['partner_id']}'};
        final people = {
          for (final p in _rows(await _db.from('profiles').select(_personCols).inFilter('id', ids.toList())))
            '${p['id']}': p,
        };
        return [
          for (final r in rows)
            if (people['${r['partner_id']}'] case final partner? when people['${r['sender_id']}'] != null)
              Conversation(
                partner: LoclPerson.fromJson(partner),
                last: _msg({...r, 'sender': people['${r['sender_id']}']}),
                unread: (r['unread'] as num?)?.toInt() ?? 0,
                iSent: r['i_sent'] == true,
              ),
        ];
      } catch (e) {
        if (!(e is PostgrestException && const {'PGRST202', '42883'}.contains(e.code))) rethrow;
        _convRpc = false; // Migration inbox_conversations noch nicht eingespielt.
      }
    }
    if (offset > 0) return [];
    final data = await _db.from('direct_messages')
        .select('id, body, created_at, read_at, sender_id, recipient_id, '
            'sender:profiles!direct_messages_sender_id_fkey($_personCols), '
            'recipient:profiles!direct_messages_recipient_id_fkey($_personCols)')
        .or('sender_id.eq.$me,recipient_id.eq.$me')
        .order('created_at', ascending: false).limit(300);
    final byPartner = <String, Conversation>{};
    final unread = <String, int>{};
    final sent = <String>{};
    for (final r in _rows(data)) {
      final mine = r['sender_id'] == me;
      final partner = r[mine ? 'recipient' : 'sender'];
      if (partner is! Map || r['sender'] is! Map) continue;
      final pid = '${r[mine ? 'recipient_id' : 'sender_id']}';
      if (mine) sent.add(pid);
      if (!mine && r['read_at'] == null) unread[pid] = (unread[pid] ?? 0) + 1;
      byPartner.putIfAbsent(pid, () => Conversation(partner: LoclPerson.fromJson(Map<String, dynamic>.from(partner)), last: _msg(r)));
    }
    return [
      for (final c in byPartner.entries)
        Conversation(partner: c.value.partner, last: c.value.last, unread: unread[c.key] ?? 0, iSent: sent.contains(c.key)),
    ];
  }

  @override
  Future<List<ChatMessage>> conversation(String partnerId, {DateTime? before}) async {
    final me = _uid;
    Future<dynamic> q(String extra) {
      var f = _db.from('direct_messages')
          .select('id, body, created_at, read_at$extra, sender:profiles!direct_messages_sender_id_fkey($_personCols)')
          .or('and(sender_id.eq.$me,recipient_id.eq.$partnerId),and(sender_id.eq.$partnerId,recipient_id.eq.$me)');
      if (before != null) f = f.lt('created_at', before.toUtc().toIso8601String());
      return f.order('created_at', ascending: false).limit(before == null ? chatPage : chatOlderPage);
    }
    final data = await _chatQuery(q);
    return _withExtras([for (final r in _rows(data).reversed) if (r['sender'] is Map) r], 'dm');
  }

  @override
  Future<void> sendDm(String partnerId, String body, {String? replyTo}) async {
    await _db.from('direct_messages').insert({'sender_id': _uid, 'recipient_id': partnerId, 'body': body,
      if (replyTo != null && chatEditing) 'reply_to': replyTo});
    Analytics.capture('chat_message_sent', {'chat': 'dm', 'reply': replyTo != null});
  }

  @override
  Future<void> markRead(String partnerId) async {
    await _db.from('direct_messages').update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('recipient_id', _uid).eq('sender_id', partnerId).isFilter('read_at', null);
  }

  @override
  Future<List<SpotQuestion>> questionsForSpot(String spotId) async {
    final since = DateTime.now().toUtc().subtract(const Duration(hours: 3)).toIso8601String();
    final data = await _db.from('spot_questions')
        .select('id, body, created_at, user:profiles!spot_questions_user_id_fkey($_personCols), '
            'answers:spot_answers(body, created_at, user:profiles!spot_answers_user_id_fkey($_personCols))')
        .eq('spot_id', spotId).gte('created_at', since).order('created_at', ascending: false).limit(10);
    return [
      for (final r in _rows(data))
        if (r['user'] is Map)
          SpotQuestion(
            id: '${r['id']}',
            person: LoclPerson.fromJson(Map<String, dynamic>.from(r['user'] as Map)),
            body: '${r['body']}',
            createdAt: DateTime.parse('${r['created_at']}').toLocal(),
            answers: [
              for (final a in (_rows(r['answers'])..sort((x, y) => '${x['created_at']}'.compareTo('${y['created_at']}'))))
                if (a['user'] is Map) (LoclPerson.fromJson(Map<String, dynamic>.from(a['user'] as Map)), '${a['body']}'),
            ],
          ),
    ];
  }

  @override
  Future<void> askQuestion(String spotId, String body) async {
    await _db.from('spot_questions').insert({'spot_id': spotId, 'user_id': _uid, 'body': body});
    Analytics.capture('spot_question_asked');
  }

  @override
  Future<void> answerQuestion(String questionId, String body) async {
    await _db.from('spot_answers').insert({'question_id': questionId, 'user_id': _uid, 'body': body});
  }

  @override
  Future<Map<String, (Map<String, int>, String?)>> reactions(List<String> momentIds) async {
    if (momentIds.isEmpty) return {};
    final data = await _db.from('moment_reactions').select('moment_id, user_id, emoji').inFilter('moment_id', momentIds.take(100).toList()).limit(3000);
    final out = <String, (Map<String, int>, String?)>{};
    for (final r in _rows(data)) {
      final id = '${r['moment_id']}';
      final cur = out[id] ?? (<String, int>{}, null);
      final e = '${r['emoji']}';
      cur.$1[e] = (cur.$1[e] ?? 0) + 1;
      out[id] = (cur.$1, r['user_id'] == userId ? e : cur.$2);
    }
    return out;
  }

  @override
  Future<void> react(String momentId, String? emoji) async {
    if (emoji == null) {
      await _db.from('moment_reactions').delete().eq('moment_id', momentId).eq('user_id', _uid);
    } else {
      await _db.from('moment_reactions').upsert({'moment_id': momentId, 'user_id': _uid, 'emoji': emoji});
      Analytics.capture('moment_reacted');
    }
  }

  @override
  Future<void> checkIn(String spotId) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await _db.from('spot_visits').upsert({'user_id': _uid, 'spot_id': spotId, 'last_visit_at': now, 'checked_in_at': now});
    Analytics.capture('spot_checked_in');
  }

  @override
  Future<Map<String, int>> liveCounts(List<String> spotIds) async {
    final stats = await _liveStats(spotIds);
    return {for (final e in stats.entries) if (e.value.$1 > 0) e.key: e.value.$1};
  }

  @override
  Future<Map<String, List<LoclPerson>>> liveFaces(List<String> spotIds) async {
    if (spotIds.isEmpty) return {};
    final rows = _rows(await _db.rpc('spot_live_faces', params: {'p_spot_ids': spotIds.take(100).toList()}));
    if (rows.isEmpty) return {};
    final ids = {for (final r in rows) '${r['user_id']}'}.toList();
    final people = <String, LoclPerson>{};
    for (final p in _rows(await _db.from('profiles').select(_personCols).inFilter('id', ids))) {
      people['${p['id']}'] = LoclPerson.fromJson(p);
    }
    final out = <String, List<LoclPerson>>{};
    for (final r in rows) {
      final p = people['${r['user_id']}'];
      if (p != null) (out['${r['spot_id']}'] ??= []).add(p);
    }
    return out;
  }

  @override
  Future<Map<String, (int, int)>> liveTrend(List<String> spotIds) async {
    if (spotIds.isEmpty) return {};
    try {
      final rows = _rows(await _db.rpc('spot_live_trend', params: {'p_spot_ids': spotIds.take(100).toList()}));
      return {
        for (final r in rows)
          if (((r['recent'] as num?) ?? 0) > 0 || ((r['earlier'] as num?) ?? 0) > 0)
            '${r['spot_id']}': ((r['recent'] as num?)?.toInt() ?? 0, (r['earlier'] as num?)?.toInt() ?? 0),
      };
    } catch (e) {
      // Funktion noch nicht eingespielt: ohne Server-Trend weiter (nur Verlauf der Sitzung).
      return {};
    }
  }

  @override
  Future<(int, int)> spotStats(String spotId) async => (await _liveStats([spotId]))[spotId] ?? (0, 0);

  /// Nur Zahlen (gerade da, kommen gleich), keine Namen: läuft über eine Datenbankfunktion,
  /// weil fremde Check-ins nicht mehr direkt lesbar sind.
  Future<Map<String, (int, int)>> _liveStats(List<String> spotIds) async {
    if (spotIds.isEmpty) return {};
    final data = await _db.rpc('spot_live_stats', params: {'p_spot_ids': spotIds.take(100).toList()});
    return {
      for (final r in _rows(data))
        '${r['spot_id']}': ((r['live'] as num?)?.toInt() ?? 0, (r['coming'] as num?)?.toInt() ?? 0),
    };
  }

  @override
  Future<void> setVisited(String spotId, bool visited, {String? quote}) async {
    final uid = _uid;
    if (visited) {
      await _db.from('spot_visits').upsert({
        'user_id': uid,
        'spot_id': spotId,
        'last_visit_at': DateTime.now().toUtc().toIso8601String(),
        if (quote != null) 'quote': quote.trim().isEmpty ? null : quote.trim(),
        if (quote != null) 'recommended': quote.trim().isNotEmpty,
      });
      Analytics.capture('spot_visited', {'recommended': quote != null && quote.trim().isNotEmpty});
    } else {
      await _db.from('spot_visits').delete().eq('user_id', uid).eq('spot_id', spotId);
    }
  }

  @override
  Future<Set<String>> savedSpotIds() async {
    if (userId == null) return {};
    final data = await _db.from('spot_saves').select('spot_id').eq('user_id', userId!).order('created_at', ascending: false).limit(500);
    return {for (final r in _rows(data)) '${r['spot_id']}'};
  }

  @override
  Future<void> setSaved(String spotId, bool saved) async {
    final uid = _uid;
    if (saved) {
      await _db.from('spot_saves').upsert({'user_id': uid, 'spot_id': spotId});
      Analytics.capture('spot_saved');
    } else {
      await _db.from('spot_saves').delete().eq('user_id', uid).eq('spot_id', spotId);
    }
  }

  // ---------- Moderation, Konto ----------
  @override
  Future<void> report(String type, String id, String reason) async {
    await _db.from('reports').insert({'reporter_id': _uid, 'target_type': type, 'target_id': id, 'reason': reason});
    Analytics.capture('report_sent', {'type': type});
  }

  @override
  Future<void> block(String userId) async {
    await _db.from('blocks').upsert({'blocker_id': _uid, 'blocked_id': userId});
    Analytics.capture('user_blocked');
  }

  @override
  Future<void> unblock(String userId) => _db.from('blocks').delete().eq('blocker_id', _uid).eq('blocked_id', userId);

  @override
  Future<List<LoclPerson>> blockedPeople() async {
    final rows = await _db.from('blocks').select('blocked_id').eq('blocker_id', _uid).limit(500);
    final ids = [for (final r in rows) '${r['blocked_id']}'];
    if (ids.isEmpty) return [];
    final data = await _db.from('profiles').select(_personCols).inFilter('id', ids);
    return [for (final r in data) LoclPerson.fromJson(Map<String, dynamic>.from(r))];
  }

  @override
  Future<void> uploadAvatar(List<int> bytes, String ext) async {
    final e = ext.toLowerCase() == 'png' ? 'png' : 'jpg';
    final path = '$_uid/avatar-${DateTime.now().millisecondsSinceEpoch}.$e';
    await _db.storage.from('avatars').uploadBinary(path, Uint8List.fromList(bytes),
        fileOptions: FileOptions(contentType: e == 'png' ? 'image/png' : 'image/jpeg'));
    final url = _db.storage.from('avatars').getPublicUrl(path);
    await _db.from('profiles').update({'avatar_url': url}).eq('id', _uid);
  }

  @override
  Future<void> signInWithAppleIdToken(String idToken, String rawNonce, {String? fullName}) async {
    await _db.auth.signInWithIdToken(provider: OAuthProvider.apple, idToken: idToken, nonce: rawNonce);
    _trackSignIn('apple');
    if (fullName != null && fullName.trim().isNotEmpty) {
      final me = await profile(_uid);
      if (me != null && me.name.trim().isEmpty) {
        await updateProfile(displayName: fullName);
      }
    }
  }

  @override
  Future<void> signInWithGoogleIdToken(String idToken, String? accessToken, {String? fullName}) async {
    await _db.auth.signInWithIdToken(provider: OAuthProvider.google, idToken: idToken, accessToken: accessToken);
    _trackSignIn('google');
    if (fullName != null && fullName.trim().isNotEmpty) {
      final me = await profile(_uid);
      if (me != null && me.name.trim().isEmpty) await updateProfile(displayName: fullName);
    }
  }

  @override
  Future<void> sendEmailCode(String email) => _db.auth.signInWithOtp(email: email, shouldCreateUser: true);

  @override
  Future<void> verifyEmailCode(String email, String code) async {
    try {
      await _db.auth.verifyOTP(email: email, token: code, type: OtpType.email);
    } on AuthException {
      // Prüf-Zugang (App-Store-Prüfung): Konto mit festem Code, der als
      // Passwort hinterlegt ist, weil der Prüfer keine Mail empfangen kann.
      try {
        await _db.auth.signInWithPassword(email: email, password: code);
      } catch (_) {
        rethrow;
      }
    }
    _trackSignIn('email');
  }

  /// Login-Ereignis. signed_up = Konto in den letzten 10 Minuten angelegt (Funnel).
  void _trackSignIn(String method) {
    final u = _db.auth.currentUser;
    Analytics.identify(u?.id);
    final created = DateTime.tryParse(u?.createdAt ?? '');
    final isNew = created != null && DateTime.now().toUtc().difference(created.toUtc()).inMinutes < 10;
    Analytics.capture(isNew ? 'signed_up' : 'signed_in', {'method': method});
  }

  @override
  Future<void> signOut() async {
    Analytics.capture('signed_out');
    await Analytics.flush();
    await _db.auth.signOut();
  }

  @override
  @override
  Future<DateTime?> birthdate() async {
    final r = await _db.from('user_private').select('birthdate').eq('user_id', _uid).maybeSingle();
    return r == null ? null : DateTime.tryParse('${r['birthdate']}');
  }

  @override
  Future<void> setBirthdate(DateTime date) async {
    final d = '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    await _db.from('user_private').insert({'user_id': _uid, 'birthdate': d});
    Analytics.capture('age_confirmed');
  }

  Future<void> deleteAccount() async {
    await _db.functions.invoke('delete-account');
    Analytics.capture('account_deleted');
    await Analytics.flush();
    await _db.auth.signOut();
  }
}


/// Kanal für "schreibt gerade…". [typing] liefert die Vornamen, die gerade tippen.
abstract class TypingRoom {
  Stream<Set<String>> get typing;
  void ping();
  void dispose();
}

class NoTypingRoom implements TypingRoom {
  @override
  Stream<Set<String>> get typing => const Stream.empty();
  @override
  void ping() {}
  @override
  void dispose() {}
}

/// Online-Status über Supabase Presence: jedes angemeldete Handy meldet sich
/// mit seiner Id im Kanal "online", solange die App im Vordergrund ist.
/// Kein Speichern in der Datenbank.
abstract class OnlineRoom {
  Stream<Set<String>> get online;
  void dispose();
}

class NoOnlineRoom implements OnlineRoom {
  @override
  Stream<Set<String>> get online => const Stream.empty();
  @override
  void dispose() {}
}

class _SupabaseOnlineRoom with WidgetsBindingObserver implements OnlineRoom {
  _SupabaseOnlineRoom(this._db, this._me) {
    _ch = _db.channel('online', opts: RealtimeChannelConfig(key: _me));
    _ch
        .onPresenceSync((_) => _emit())
        .onPresenceJoin((_) => _emit())
        .onPresenceLeave((_) => _emit())
        .subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        _joined = true;
        if (_foreground) _track();
      }
    });
    WidgetsBinding.instance.addObserver(this);
  }
  final SupabaseClient _db;
  final String _me;
  late final RealtimeChannel _ch;
  final _out = StreamController<Set<String>>.broadcast();
  bool _joined = false;
  bool _foreground = true;

  void _track() => _ch.track({'on': true}).catchError((_) => ChannelResponse.error);

  void _emit() {
    if (_out.isClosed) return;
    _out.add({for (final s in _ch.presenceState()) if (s.key != _me) s.key});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (fg == _foreground) return;
    _foreground = fg;
    if (!_joined) return;
    fg ? _track() : _ch.untrack().catchError((_) => ChannelResponse.error);
  }

  @override
  Stream<Set<String>> get online => _out.stream;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _out.close();
    _db.removeChannel(_ch);
  }
}

class _SupabaseTypingRoom implements TypingRoom {
  _SupabaseTypingRoom(this._db, String room, this._me, this._name) {
    _ch = _db.channel('typing:$room', opts: const RealtimeChannelConfig(self: false));
    _ch.onBroadcast(event: 'typing', callback: (payload) {
      final id = '${payload['id']}';
      if (id == _me) return;
      _seen[id] = ('${payload['name']}', DateTime.now());
      _emit();
      Timer(const Duration(seconds: 4), _emit);
    }).subscribe();
  }
  final SupabaseClient _db;
  final String _me, _name;
  late final RealtimeChannel _ch;
  final _seen = <String, (String, DateTime)>{};
  final _out = StreamController<Set<String>>.broadcast();
  DateTime _last = DateTime(2000);

  void _emit() {
    if (_out.isClosed) return;
    final now = DateTime.now();
    _seen.removeWhere((_, v) => now.difference(v.$2).inMilliseconds > 3500);
    _out.add({for (final v in _seen.values) v.$1});
  }

  @override
  Stream<Set<String>> get typing => _out.stream;

  @override
  void ping() {
    final now = DateTime.now();
    if (now.difference(_last).inMilliseconds < 2000) return;
    _last = now;
    _ch.sendBroadcastMessage(event: 'typing', payload: {'id': _me, 'name': _name}).catchError((_) => ChannelResponse.error);
  }

  @override
  void dispose() {
    _out.close();
    _db.removeChannel(_ch);
  }
}

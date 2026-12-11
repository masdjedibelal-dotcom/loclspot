import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/place_repository.dart';
import '../../design/locl_colors.dart';
import '../../services/supabase_collabs_repository.dart';
import '../../services/supabase_gate.dart';
import 'demo_data.dart';
import 'models.dart';
import 'trip_planner.dart';

/// Zentrale Datenquelle der neuen App.
///
/// Spots und Creator-Listen kommen aus Supabase, wenn verfügbar.
/// Freunde, Gruppen und Treffen kommen aus [DemoData], bis die
/// Social-Tabellen eingespielt sind. Gespeichertes, Gefolgtes und
/// Zusagen merkt sich die App lokal.
class LoclStore extends ChangeNotifier {
  LoclStore({PlaceRepository? places, SupabaseCollabsRepository? collabs, DateTime Function()? clock})
      : _places = places ?? PlaceRepository(),
        _collabs = collabs ?? SupabaseCollabsRepository(),
        _clock = clock ?? DateTime.now {
    _spots = {for (final s in DemoData.spots) s.id: s};
    _lists = {for (final l in DemoData.lists) l.id: l};
    _meetups = DemoData.meetups(_clock());
  }

  static final LoclStore instance = LoclStore();

  final PlaceRepository _places;
  final SupabaseCollabsRepository _collabs;
  final DateTime Function() _clock;

  late Map<String, LoclSpot> _spots;
  late Map<String, LoclList> _lists;
  late List<LoclMeetup> _meetups;
  List<String> _feedOrder = DemoData.spots.map((s) => s.id).toList();

  final Set<String> savedSpots = {};
  final Set<String> likedSpots = {};
  final Set<String> followedCreators = {'mia'};
  final Set<String> joinedMeetups = {};
  final Set<String> joinedGroups = {...DemoData.myGroupIds};
  final Set<String> visitedSpots = {'demo-frischhut', 'demo-zephyr', 'demo-isar', 'demo-elisabeth', 'demo-monopteros', 'demo-kueche-nord'};
  Set<String> interests = {'Kaffee', 'Natur', 'Neue Leute'};
  String city = 'München';
  bool loading = false;
  bool usingLiveData = false;
  TripPlan? lastTrip;

  // ---------- Lesen ----------
  List<LoclSpot> get feed => _feedOrder.map((id) => _spots[id]).whereType<LoclSpot>().toList();
  List<LoclSpot> get nearby {
    final l = _spots.values.toList()
      ..sort((a, b) => (a.distanceKm ?? 99).compareTo(b.distanceKm ?? 99));
    return l;
  }
  LoclSpot? spot(String id) => _spots[id];
  List<LoclSpot> spotsFor(LoclList list) => list.spotIds.map(spot).whereType<LoclSpot>().toList();

  List<LoclList> get allLists => _lists.values.toList();
  List<LoclList> get myLists => _lists.values.where((l) => l.mine).toList();
  List<LoclList> get creatorLists => _lists.values.where((l) => !l.mine).toList();
  LoclList? list(String id) => _lists[id];
  List<LoclList> listsContaining(String spotId) => _lists.values.where((l) => l.spotIds.contains(spotId)).toList();
  List<LoclList> listsBy(String personId) => _lists.values.where((l) => l.owner.id == personId).toList();

  List<LoclPerson> get friends => DemoData.friends;
  List<LoclPerson> get creators {
    final byId = <String, LoclPerson>{for (final c in DemoData.creators) c.id: c};
    for (final l in _lists.values) {
      if (!l.mine && l.owner.isCreator) byId.putIfAbsent(l.owner.id, () => l.owner);
    }
    return byId.values.toList();
  }
  LoclPerson? person(String id) {
    for (final p in [...creators, ...friends, DemoData.me]) {
      if (p.id == id) return p;
    }
    return null;
  }

  List<LoclGroup> get groups => DemoData.groups;
  List<LoclGroup> get myGroups => groups.where((g) => joinedGroups.contains(g.id)).toList();
  List<LoclGroup> get suggestedGroups => groups.where((g) => !joinedGroups.contains(g.id)).toList();
  LoclGroup? group(String id) => groups.where((g) => g.id == id).firstOrNull;
  LoclGroup? groupForList(LoclList l) => l.groupId == null ? null : group(l.groupId!);

  List<LoclMeetup> get upcomingMeetups {
    final now = _clock();
    final l = _meetups.where((m) => m.start.isAfter(now)).toList()..sort((a, b) => a.start.compareTo(b.start));
    return l;
  }
  LoclMeetup? meetup(String id) => _meetups.where((m) => m.id == id).firstOrNull;
  LoclMeetup? nextMeetupFor(String groupId) => upcomingMeetups.where((m) => m.groupId == groupId).firstOrNull;

  int attendeeCount(LoclMeetup m) => m.attendees.length + (joinedMeetups.contains(m.id) ? 1 : 0);
  int friendsAttending(LoclMeetup m) => m.attendees.where((a) => DemoData.friends.any((f) => f.id == a.id)).length;

  bool isSaved(String spotId) => savedSpots.contains(spotId);
  bool isFollowing(String personId) => followedCreators.contains(personId);
  bool isJoined(String meetupId) => joinedMeetups.contains(meetupId);
  int likes(LoclSpot s) => s.likes + (likedSpots.contains(s.id) ? 1 : 0);
  int followers(LoclPerson p) => p.followers + (isFollowing(p.id) ? 1 : 0);

  // ---------- Ändern ----------
  void toggleSave(String spotId) => _toggle(savedSpots, spotId, 'saved');
  void toggleLike(String spotId) => _toggle(likedSpots, spotId, 'liked');
  void toggleFollow(String personId) => _toggle(followedCreators, personId, 'follow');
  void toggleJoin(String meetupId) => _toggle(joinedMeetups, meetupId, 'joined');
  void toggleGroup(String groupId) => _toggle(joinedGroups, groupId, 'groups');

  void setInterests(Set<String> value) {
    interests = value;
    _persist('interests', value);
    notifyListeners();
  }

  void addToList(String listId, String spotId) {
    final l = _lists[listId];
    if (l == null) return;
    savedSpots.add(spotId);
    _persist('saved', savedSpots);
    if (l.spotIds.contains(spotId)) {
      notifyListeners();
      return;
    }
    _lists[listId] = LoclList(id: l.id, title: l.title, owner: l.owner, color: l.color,
        spotIds: [...l.spotIds, spotId], description: l.description, notes: l.notes,
        groupId: l.groupId, mine: l.mine);
    notifyListeners();
  }

  LoclList createList(String title, {List<String> spotIds = const []}) {
    const colors = [LoclColors.sun, LoclColors.violet, LoclColors.mint, LoclColors.sky, LoclColors.hotPink];
    final id = 'mine-${_clock().microsecondsSinceEpoch}';
    final l = LoclList(id: id, title: title, owner: DemoData.me,
        color: colors[_lists.length % colors.length], spotIds: spotIds, mine: true);
    _lists[id] = l;
    notifyListeners();
    return l;
  }

  Future<TripPlan> planTrip(String prompt) async {
    lastTrip = await TripPlanner(this).plan(prompt);
    notifyListeners();
    return lastTrip!;
  }

  LoclList saveTripAsList(TripPlan plan) =>
      createList(plan.title, spotIds: plan.stops.map((s) => s.spotId).whereType<String>().toList());

  void _toggle(Set<String> set, String id, String key) {
    set.contains(id) ? set.remove(id) : set.add(id);
    _persist(key, set);
    notifyListeners();
  }

  Future<void> _persist(String key, Set<String> value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('locl_$key', value.toList());
    } catch (_) {}
  }

  // ---------- Laden ----------
  Future<void> load() async {
    loading = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      void restore(Set<String> set, String key) {
        final v = prefs.getStringList('locl_$key');
        if (v != null) set..clear()..addAll(v);
      }
      restore(savedSpots, 'saved');
      restore(likedSpots, 'liked');
      restore(followedCreators, 'follow');
      restore(joinedMeetups, 'joined');
      restore(joinedGroups, 'groups');
      final i = prefs.getStringList('locl_interests');
      if (i != null) interests = i.toSet();
    } catch (_) {}

    if (SupabaseGate.isEnabled) {
      await _loadLive();
    }
    loading = false;
    notifyListeners();
  }

  Future<void> _loadLive() async {
    try {
      final places = await _places.fetchPlacesPage(offset: 0, limit: 60);
      if (places.isEmpty) return;
      final live = places.map(LoclSpot.fromPlace).toList();
      // Bis echte Freundesdaten da sind: Beispiel-Empfehlungen an die ersten Spots hängen.
      final demoNotes = DemoData.spots.map((s) => s.friendNotes).where((n) => n.isNotEmpty).toList();
      for (var i = 0; i < min(demoNotes.length, live.length); i++) {
        live[i] = live[i].withFriendNotes(demoNotes[i]);
      }
      for (final s in live) {
        _spots[s.id] = s;
      }
      _feedOrder = [...live.map((s) => s.id), ..._feedOrder];
      usingLiveData = true;
    } catch (e) {
      debugPrint('LoclStore: Spots konnten nicht geladen werden: $e');
    }
    try {
      final collabs = await _collabs.fetchPublicCollabs();
      const colors = [LoclColors.violet, LoclColors.sun, LoclColors.mint, LoclColors.sky, LoclColors.hotPink];
      var i = 0;
      for (final c in collabs.take(12)) {
        final ids = await _collabs.fetchCollabPlaceIds(collabId: c.id);
        final known = ids.where(_spots.containsKey).toList();
        if (known.isEmpty) continue;
        final name = c.creatorDisplayName ?? c.creatorUsername ?? 'Creator';
        _lists[c.id] = LoclList(
          id: c.id, title: c.title, description: c.description,
          color: colors[i++ % colors.length], spotIds: known,
          owner: LoclPerson(id: c.ownerId, name: name, handle: c.creatorUsername,
              avatarUrl: c.creatorAvatarUrl, color: LoclColors.lavender, isCreator: true),
        );
      }
    } catch (e) {
      debugPrint('LoclStore: Listen konnten nicht geladen werden: $e');
    }
  }
}

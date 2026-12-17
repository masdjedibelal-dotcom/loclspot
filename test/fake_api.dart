import 'dart:async';
import 'dart:typed_data';
import 'package:mingalive/app/data/locl_api.dart';
import 'package:mingalive/app/data/models.dart';
import 'package:mingalive/app/data/levels.dart';

/// Backend-Attrappe für Widget-Tests.
class FakeLoclApi implements LoclApi {
  FakeLoclApi({this.uid});
  String? uid;
  final _auth = StreamController<void>.broadcast();

  static final me = const LoclPerson(id: 'u1', name: 'Belal', username: 'belal');
  static final lena = const LoclPerson(id: 'u2', name: 'Lena', username: 'lena');

  final spots = [
    LoclSpot(id: 's1', placeId: 'p1', category: 'cafe', lat: 48.1375, lng: 11.5756),
    LoclSpot(id: 's2', placeId: 'p2', category: 'bar', lat: 48.139, lng: 11.578),
    LoclSpot(id: 's3', placeId: 'p3', category: 'outdoor', lat: 48.14, lng: 11.58),
  ];
  final names = {'p1': 'Café Frischhut', 'p2': 'Schumann’s Bar', 'p3': 'Englischer Garten'};
  final Set<String> going = {};
  final Set<String> follows = {};
  final List<LoclList> lists = [];
  final List<LoclGroup> groups = [const LoclGroup(id: 'g1', name: 'Isarläufer', ownerId: 'u2', memberCount: 12, about: 'Laufen am Fluss')];
  final Set<String> members = {};
  int momentsPosted = 0;

  DateTime get _now => DateTime(2026, 12, 10, 12);

  late final events = [
    LoclEvent(id: 'e1', spotId: 's2', title: 'Feierabend-Drinks', start: _now.add(const Duration(hours: 6)), host: lena, going: 3),
  ];
  late final moments = [
    LoclMoment(
      id: 'm1', spotId: 's1', author: lena, mediaPath: 'u2/1.jpg', isVideo: false,
      createdAt: _now.subtract(const Duration(minutes: 20)), expiresAt: _now.add(const Duration(hours: 23)), caption: 'Sonne!',
    ),
  ];

  @override
  String? get userId => uid;
  @override
  Stream<void> get authChanges => _auth.stream;

  @override
  Future<List<LoclSpot>> spotsInBox(double lat, double lng, {int radius = 1500}) => spotsNearby(lat, lng, radius: radius);
  @override
  Future<List<LoclSpot>> spotsNearby(double lat, double lng, {int radius = 1500}) async =>
      [for (final s in spots) LoclSpot(id: s.id, placeId: s.placeId, category: s.category, lat: s.lat, lng: s.lng)];
  @override
  Future<List<LoclSpot>> spotsInArea(double lat, double lng, double km) async => spots;
  @override
  Future<List<(String, int, String)>> topSpots() async => [];
  @override
  Future<List<(String, int, String)>> localTop() async => [];
  @override
  Future<List<LoclSpot>> spotsByIds(List<String> ids) async => spots.where((s) => ids.contains(s.id)).toList();
  @override
  Future<Map<String, String>> placeCovers(List<String> placeIds) async => {};
  @override
  Future<Map<String, PlaceInfo>> placeCards(List<String> placeIds) async =>
      {for (final p in placeIds) if (names[p] != null) p: PlaceInfo(name: names[p]!, typeLabel: 'Café', shortAddress: 'Altstadt, München', rating: 4.6, ratingCount: 820)};
  @override
  Future<PlaceInfo?> placeFull(String placeId) async =>
      PlaceInfo(name: names[placeId] ?? '?', typeLabel: 'Café', shortAddress: 'Altstadt, München', rating: 4.6, ratingCount: 820, openNow: true);
  @override
  Future<List<LoclSpot>> searchPlaces(String q, double lat, double lng, {double? radiusKm}) async =>
      spots.where((s) => names[s.placeId]!.toLowerCase().contains(q.toLowerCase())).toList();
  @override
  Future<void> checkIn(String spotId) async {}
  @override
  Future<void> planVisit(String spotId, DateTime arriveAt) async {}
  @override
  Future<List<LoclMeetup>> meetups() async => [];
  @override
  Future<void> createMeetup({String? spotId, DateTime? startsAt, String? note, String? activity, String? groupId, String? eventId, double? lat, double? lng, int? spotsNeeded, String? imageUrl, String kind = 'activity', String joinMode = 'open'}) async {}
  @override
  Future<void> updateMeetup(String id, {String? note, String? activity, int? spotsNeeded, bool clearSpotsNeeded = false, String? joinMode, String? spotId, bool clearSpot = false}) async {}
  @override
  Future<void> closeMeetup(String id) async {}
  @override
  Future<void> deleteMeetup(String id) async {}
  @override
  Future<void> setJoinStatus(String meetupId, String userId, String status) async {}
  @override
  Future<List<LoclPerson>> groupMembers(String groupId, {int offset = 0, int limit = 50}) async => const [];
  @override
  Future<Set<String>> groupHosts(String groupId) async => {};
  @override
  Future<void> updateGroup(String groupId, {String? name, String? about, String? coverUrl, String? category, bool? womenOnly}) async {}
  @override
  Future<void> deleteGroup(String groupId) async {}
  @override
  Future<void> removeMember(String groupId, String userId) async {}
  @override
  Future<void> setMemberRole(String groupId, String userId, bool admin) async {}
  @override
  Future<void> transferGroup(String groupId, String userId) async {}
  @override
  Future<String?> myInviteCode() async => 'abc123';
  @override
  Future<LoclPerson?> inviteInfo(String code) async => null;
  @override
  Future<void> acceptInvite(String code) async {}
  @override
  Future<List<ChatMessage>> meetupMessages(String meetupId, {DateTime? before}) async => [];
  @override
  Future<void> sendMeetupMessage(String meetupId, String body, {String? replyTo}) async {}
  @override
  bool get meetupChatV2 => true;
  @override
  Future<(int, int)> myBadge() async => (0, 0);
  @override
  Future<void> markMeetupRead(String meetupId) async {}
  @override
  Future<void> setArrived(String meetupId) async {}
  @override
  Future<String?> myGender() async => null;
  @override
  Future<void> setGender(String? gender) async {}
  @override
  Future<String> usernameCheck(String name) async => name == 'lena' ? 'taken' : 'ok';
  @override
  Future<List<LoclPerson>> friendPeople() async => [lena];
  @override
  Future<List<(String, DateTime)>> myVisits() async => [('s1', DateTime(2026, 12, 1))];
  @override
  Future<List<(String, DateTime)>> mySaves() async => [];
  @override
  Future<UserSettings> mySettings() async => const UserSettings();
  @override
  Future<void> saveSettings(UserSettings s) async {}
  @override
  Future<void> sendFeedback(String topic, String body, {String? appVersion, String? device}) async {}
  @override
  Future<List<DaleRegion>> regions() async => [];
  final List<String> waitlist = [];
  @override
  Future<void> joinWaitlist({required String city, String? email, bool push = false, double? lat, double? lng}) async => waitlist.add(city);
  @override
  Future<void> savePushDevice(String token, double lat, double lng) async {}
  @override
  Future<void> setMeetupJoined(String meetupId, bool joined) async {}
  @override
  Future<void> setMeetupStatus(String meetupId, String? status) async {}
  @override
  Future<Set<String>> myInterestedEventIds() async => {};
  @override
  Future<void> setEventStatus(String eventId, String? status) async {
    status == 'going' ? going.add(eventId) : going.remove(eventId);
  }
  @override
  Future<List<(LoclPerson, DateTime)>> plansForSpot(String spotId) async => [];
  @override
  Future<List<SpotQuestion>> questionsForSpot(String spotId) async => [];
  @override
  Future<void> askQuestion(String spotId, String body) async {}
  @override
  Future<void> answerQuestion(String questionId, String body) async {}
  @override
  Future<Map<String, (Map<String, int>, String?)>> reactions(List<String> momentIds) async => {};
  @override
  Future<void> react(String momentId, String? emoji) async {}
  @override
  Future<Map<String, int>> liveCounts(List<String> spotIds) async => {for (final id in spotIds.take(1)) id: 3};
  @override
  Future<Map<String, List<LoclPerson>>> liveFaces(List<String> spotIds) async => {};
  @override
  Future<Map<String, (int, int)>> liveTrend(List<String> spotIds) async => {};
  @override
  Future<(int, int)> spotStats(String spotId) async => (3, 1);
  @override
  Future<Map<String, dynamic>?> weather(double lat, double lng) async => null;
  @override
  Future<Map<String, dynamic>?> planDay({required String prompt, required String now, required List<Map<String, String>> spots, Map<String, String>? replace}) async => null;

  @override
  Future<List<LoclMoment>> momentsNear(double lat, double lng, double radiusKm) async => moments;
  @override
  Future<List<LoclMoment>> momentsForSpot(String spotId) async => moments.where((m) => m.spotId == spotId).toList();
  @override
  Future<Map<String, String>> mediaUrls(List<String> paths) async => {};
  @override
  Future<void> postMoment({required String spotId, String? eventId, required Uint8List bytes, required bool isVideo, required String extension, String? caption, required double lat, required double lng}) async =>
      momentsPosted++;

  @override
  Future<List<LoclEvent>> eventsNear(double lat, double lng, double radiusKm) async => events;
  @override
  Future<List<LoclEvent>> eventsForSpot(String spotId) async => events.where((e) => e.spotId == spotId).toList();
  @override
  Future<List<LoclEvent>> eventsForGroup(String groupId) async => events.where((e) => e.groupId == groupId).toList();
  @override
  Future<LoclEvent?> event(String id) async => events.where((e) => e.id == id).firstOrNull;
  @override
  Future<LoclEvent> createEvent({required String spotId, required String title, required DateTime start, String? description, String? groupId, bool isPublic = true}) async {
    final e = LoclEvent(id: 'e${events.length + 1}', spotId: spotId, title: title, start: start, host: me, going: 1, groupId: groupId);
    events.add(e);
    going.add(e.id);
    return e;
  }
  @override
  Future<Set<String>> myEventIds() async => {...going};
  @override
  Future<void> setGoing(String eventId, bool g) async => g ? going.add(eventId) : going.remove(eventId);
  @override
  Future<List<LoclPerson>> attendees(String eventId) async => [lena, if (going.contains(eventId)) me];

  @override
  Future<List<LoclList>> listsOf(String userId) async => lists.where((l) => l.owner.id == userId).toList();
  @override
  Future<List<LoclList>> followedLists() async => [];
  @override
  Future<List<LoclList>> publicLists({int limit = 30}) async => [];
  @override
  Future<LoclList?> list(String id) async => lists.where((l) => l.id == id).firstOrNull;
  @override
  Future<LoclList> createList(String title, {String? description, bool isPublic = false}) async {
    final l = LoclList(id: 'l${lists.length + 1}', title: title, owner: me, isPublic: isPublic);
    lists.add(l);
    return l;
  }
  @override
  Future<void> addToList(String listId, String spotId) async {
    final i = lists.indexWhere((l) => l.id == listId);
    final l = lists[i];
    lists[i] = LoclList(id: l.id, title: l.title, owner: l.owner, spotIds: [...l.spotIds, spotId]);
  }
  @override
  Future<void> removeFromList(String listId, String spotId) async {}
  @override
  Future<void> deleteList(String listId) async {}
  @override
  Future<void> reorderList(String listId, List<String> spotIds) async {}
  @override
  Future<List<ActivityItem>> myActivity() async => [];
  @override
  Future<void> setListFollow(String listId, bool follow) async {}

  @override
  Future<List<LoclGroup>> myGroups() async => groups.where((g) => members.contains(g.id)).toList();
  @override
  Future<List<LoclGroup>> publicGroups({int limit = 30}) async => groups;
  @override
  Future<List<(String, int)>> recommendedGroups(double? lat, double? lng) async => [for (final g in groups) (g.id, 1)];
  @override
  Future<LoclGroup?> group(String id) async => groups.where((g) => g.id == id).firstOrNull;
  @override
  Future<LoclGroup> createGroup(String name, {String? about, String city = ''}) async {
    final g = LoclGroup(id: 'g${groups.length + 1}', name: name, ownerId: 'u1', about: about, memberCount: 1);
    groups.add(g);
    members.add(g.id);
    return g;
  }
  @override
  Future<void> setMember(String groupId, bool member) async => member ? members.add(groupId) : members.remove(groupId);

  @override
  Future<LoclPerson?> profile(String id) async => id == 'u1' ? me : id == 'u2' ? lena : null;
  @override
  Future<void> updateProfile({String? displayName, String? username, List<String>? interests, String? bio, int? figure}) async {}
  @override
  Future<List<LoclPerson>> searchPeople(String q) async => [lena, me].where((p) => p.username!.startsWith(q)).toList();
  @override
  Future<List<LoclPerson>> followingPeople() async => const [];

  @override
  Future<Set<String>> followingIds() async => {...follows};
  @override
  Future<void> setFollow(String personId, bool follow) async => follow ? follows.add(personId) : follows.remove(personId);
  @override
  Future<PeopleCommon?> peopleCommon(String personId) async => common;
  PeopleCommon? common;
  @override
  Future<List<PeopleSuggestion>> peopleSuggestions() async => [];
  final Map<String, String> favs = {};
  @override
  Future<Map<String, String>> favSpots() async => {...favs};
  List<LoclSpot> tastePool = [];
  Map<String, dynamic>? taste;
  @override
  Future<void> saveTaste(Map<String, dynamic> t) async => taste = t;
  @override
  Future<Map<String, dynamic>?> savedTaste() async => taste;
  @override
  Future<List<LoclSpot>> tasteSpotPool(Set<String> kinds) async => tastePool;
  @override
  Future<void> setFavSpot(String spotId, String? kind) async => kind == null ? favs.remove(spotId) : favs[spotId] = kind;
  /// Geschmacksprofil für Tests (null = Migration fehlt, neutral).
  Map<String, dynamic>? tasteProfile;
  final Set<String> dismissed = {};
  bool personalize = true;
  @override
  Future<Map<String, dynamic>?> myTaste({bool force = false}) async => personalize ? tasteProfile : {'off': true};
  @override
  Future<void> setDismissed(String spotId, bool on) async => on ? dismissed.add(spotId) : dismissed.remove(spotId);
  @override
  Future<bool?> personalizeOn() async => personalize;
  @override
  Future<void> setPersonalize(bool on) async => personalize = on;
  @override
  Future<void> resetTaste() async {
    tasteProfile = null;
    dismissed.clear();
  }
  /// Kennzahlen (gespeichert, empfohlen) je 'spot:<id>' / 'event:<id>'.
  Map<String, (int, int)> stats = {};
  final List<String> shared = [];
  @override
  Future<Map<String, (int, int)>> itemStats() async => stats;
  @override
  Future<void> logShare(String kind, String id) async => shared.add('$kind:$id');
  @override
  Future<int> followerCount(String personId) async => 4;
  @override
  Future<Map<String, ProfileStats>> profileStats(List<String> ids) async =>
      {for (final id in ids) id: const ProfileStats(moments: 3, activities: 2, visits: 4, friends: 5)};
  @override
  Future<List<String>> visitedSpotIds(String userId) async => ['s1'];
  @override
  Future<List<SpotVisit>> visitsForSpot(String spotId, Set<String> people) async => [];
  @override
  Future<void> setVisited(String spotId, bool visited, {String? quote}) async {}
  @override
  Future<Set<String>> savedSpotIds() async => {};
  @override
  Future<void> setSaved(String spotId, bool saved) async {}

  @override
  Future<void> report(String type, String id, String reason) async {}
  @override
  Future<void> block(String userId) async {}
  @override
  Future<void> unblock(String userId) async {}
  @override
  Future<List<LoclPerson>> blockedPeople() async => [];
  @override
  Future<void> uploadAvatar(List<int> bytes, String ext) async {}
  @override
  Future<void> signInWithAppleIdToken(String idToken, String rawNonce, {String? fullName}) async {
    uid = 'u1';
    _auth.add(null);
  }
  @override
  Future<void> signOut() async {
    uid = null;
    _auth.add(null);
  }
  @override
  Future<void> deleteAccount() async => signOut();
  DateTime? storedBirthdate = DateTime(1995, 5, 1);
  @override
  Future<DateTime?> birthdate() async => storedBirthdate;
  @override
  Future<void> setBirthdate(DateTime date) async => storedBirthdate = date;
  @override
  Future<void> signInWithGoogleIdToken(String idToken, String? accessToken, {String? fullName}) async {}
  @override
  Future<void> sendEmailCode(String email) async {}
  @override
  Future<void> verifyEmailCode(String email, String code) async {}
  @override
  Future<List<ChatMessage>> groupMessages(String groupId, {Duration window = const Duration(hours: 6), DateTime? before}) async => [];
  @override
  Future<void> sendGroupMessage(String groupId, String body, {String? replyTo}) async {}
  @override
  Future<void> deleteMessage(String messageId, String kind) async {}
  @override
  Future<void> editMessage(String messageId, String kind, String body) async {}
  @override
  bool get chatEditing => true;
  @override
  TypingRoom typingRoom(String room) => NoTypingRoom();
  @override
  OnlineRoom onlineRoom() => NoOnlineRoom();
  @override
  Future<Map<String, ChatMessage>> lastChatMessages(String kind, List<String> ids) async => {};
  @override
  Future<Map<String, ChatPref>> chatPrefs() async => {};
  @override
  Future<void> setChatPref(String partnerId, {bool? pinned, DateTime? mutedUntil, bool unmute = false, DateTime? hiddenBefore, bool? unread}) async {}
  @override
  Future<void> shareLocation(double lat, double lng) async {}
  @override
  Future<void> stopSharingLocation() async {}
  @override
  Future<List<FriendLocation>> friendLocations() async => [];
  @override
  Future<Set<String>> demoUserIds() async => {};
  @override
  Future<void> reactMessage(String messageId, String kind, String? emoji) async {}
  @override
  Future<void> sendChatImage({String? groupId, String? partnerId, String? meetupId, required List<int> bytes, required String mime}) async {}
  @override
  Future<List<Conversation>> inbox({int offset = 0}) async => [];
  @override
  Future<List<ChatMessage>> conversation(String partnerId, {DateTime? before}) async => [];
  @override
  Future<void> sendDm(String partnerId, String body, {String? replyTo}) async {}
  @override
  Future<void> markRead(String partnerId) async {}

  @override
  Future<void> updateList(String listId, {String? title, String? description, String? coverUrl, bool clearCover = false, bool? isPublic}) async {}
  @override
  Future<void> updateListEntry(String listId, String spotId, {String? note, List<MediaItem>? media}) async {}
  @override
  Future<String> uploadListMedia(List<int> bytes, String mime) async => 'https://example.com/x.jpg';
  @override
  Future<List<(String, int)>> groupSpots(String groupId) async => [];
  @override
  Future<List<(String, int)>> spotGroups(String spotId) async => [];
}

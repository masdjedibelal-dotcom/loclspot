import '../widgets/spot_map.dart';
import 'locl_store.dart';
import 'interests.dart';
import 'models.dart';

String hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Roter Faden: alles hängt am Spot. Sammelt pro Spot, was gerade dort los
/// ist: Freunde vor Ort (letzte 2 Stunden), Andrang, Bild des letzten
/// Moments und Uhrzeit des nächsten Events oder Treffens.
class LiveNow {
  LiveNow(this.store) {
    final now = store.now;
    final bySpot = store.momentsBySpot;
    for (final e in bySpot.entries) {
      final ms = [...e.value]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      photo[e.key] = ms.where((m) => !m.isVideo && m.mediaUrl != null).map((m) => m.mediaUrl!).firstOrNull;
      latest[e.key] = ms.first;
      // Alle, die dort gepostet haben (Freunde zuerst): für Avatare auf Karten.
      final ppl = <String, LoclPerson>{};
      for (final m in ms) {
        if (m.author.id != store.userId) ppl.putIfAbsent(m.author.id, () => m.author);
      }
      people[e.key] = [
        ...ppl.values.where((p) => store.following.contains(p.id)),
        ...ppl.values.where((p) => !store.following.contains(p.id)),
      ];
      final seen = <String>{};
      for (final m in ms) {
        if (store.following.contains(m.author.id) && now.difference(m.createdAt).inMinutes < 120 && seen.add(m.author.id)) {
          (friends[e.key] ??= []).add(m.author);
        }
      }
    }
    // Pro Spot genau EIN Pin. Was dort geplant ist, wird gesammelt und nach
    // Wichtigkeit sortiert: laufendes Event > Event in den nächsten 12 h >
    // Gesuch. Das wichtigste steht im Badge, der Rest als "+N". Ein Event
    // übernimmt den Fokus (Titel statt Spot-Name).
    final plans = <String, List<(int, DateTime, String, bool, String?)>>{};
    for (final m in store.meetups) {
      final sid = m.spotId;
      if (sid == null) continue; // Gesuche ohne Ort stehen nur im Feed.
      final t = m.startsAt;
      if (t != null && t.isBefore(now.subtract(const Duration(hours: 3)))) continue; // abgelaufen
      final label = t == null
          ? m.activity ?? 'Aktivität'
          : t.isAfter(now)
              ? '${hm(t)} · ${m.activity ?? 'Aktivität'}'
              : (m.activity ?? 'Aktivität');
      (plans[sid] ??= []).add((1, t ?? now.add(const Duration(days: 30)), label, true, null));
      for (final p in [m.host, ...m.joiners]) {
        if (store.following.contains(p.id) && !(friends[sid] ?? const []).any((x) => x.id == p.id)) {
          (friends[sid] ??= []).add(p);
        }
      }
    }
    for (final e in store.events) {
      if (e.isLive(now)) {
        (plans[e.spotId] ??= []).add((3, e.start, '★ LIVE', false, e.title));
      } else if (e.start.isAfter(now) && e.start.difference(now).inHours < 12) {
        (plans[e.spotId] ??= []).add((2, e.start, '★ ${hm(e.start)}', false, e.title));
      }
    }
    for (final entry in plans.entries) {
      final list = entry.value..sort((a, b) => a.$1 != b.$1 ? b.$1.compareTo(a.$1) : a.$2.compareTo(b.$2));
      final top = list.first;
      badge[entry.key] = list.length > 1 ? '${top.$3} +${list.length - 1}' : top.$3;
      badgeLive[entry.key] = top.$4;
      if (top.$5 != null) focus[entry.key] = top.$5!;
      if (top.$1 >= 2) eventPrio[entry.key] = top.$1;
    }
  }

  final LoclStore store;
  final Map<String, List<LoclPerson>> friends = {};

  /// Wer dort gerade Momente hat (Freunde zuerst), ohne mich.
  final Map<String, List<LoclPerson>> people = {};
  final Map<String, String?> photo = {};
  final Map<String, LoclMoment> latest = {};
  final Map<String, String> badge = {};
  final Map<String, bool> badgeLive = {};

  /// Event-Titel, der den Spot-Namen auf dem Pin ersetzt (Event im Fokus).
  final Map<String, String> focus = {};
  final Map<String, int> eventPrio = {};

  /// Leute gerade dort: Check-ins plus Momente.
  int count(String spotId) => (store.live[spotId] ?? 0) + (store.momentsBySpot[spotId]?.length ?? 0);

  /// EIN Ranking für Feed, Karte, Storys und Aktivitäten (Belal 12.12.):
  /// Freunde dort > wie viel gerade los ist > Distanz > Frische > eigene
  /// Interessen und Gespeichertes. Ungesehenes bekommt einen kleinen Schub.
  double rank(LoclSpot s) {
    final now = store.now;
    final last = latest[s.id];
    final freshMin = last == null ? null : now.difference(last.createdAt).inMinutes;
    final unseen = (store.momentsBySpot[s.id] ?? const <LoclMoment>[]).where((m) => !store.isSeen(m.id)).length;
    return Ranking.score(
      friends: friends[s.id]?.length ?? 0,
      busy: count(s.id) + (badge.containsKey(s.id) ? 2 : 0) + (eventPrio[s.id] ?? 0) * 2,
      km: s.distanceKm,
      freshMinutes: freshMin,
      personal: (store.isSaved(s.id) ? 1 : 0) + (store.myInterests.contains(s.moodWord) ? 1 : 0),
      unseen: unseen > 0,
      base: store.daleScore(s),
    );
  }

  /// Gleiches Ranking für Aktivitäten (Gesuche).
  double rankMeetup(LoclMeetup m) {
    final now = store.now;
    final friendsIn = [m.host, ...m.joiners].where((p) => store.following.contains(p.id)).length;
    final start = m.startsAt;
    // "Frisch" = beginnt bald (bis 3 h) bzw. offen.
    final soonMin = start == null ? 240 : start.difference(now).inMinutes.abs();
    return Ranking.score(
      friends: friendsIn,
      busy: m.joiners.length,
      km: store.meetupDistance(m),
      freshMinutes: soonMin,
      personal: store.interestScore(meetupInterests(m)) + (store.myGroups.any((g) => g.id == m.groupId) ? 1 : 0),
    );
  }

  Map<String, SpotPinData> get pins => {
        for (final s in store.located)
          s.id: SpotPinData(
            // Ruhige Spots bleiben kleine Punkte, damit die Karte nicht zu voll wird.
            image: photo[s.id] ?? store.coverFor(s),
            moment: photo[s.id] != null,
            friends: friends[s.id] ?? const [],
            people: people[s.id] ?? const [],
            count: count(s.id),
            badge: badge[s.id],
            badgeLive: badgeLive[s.id] ?? false,
            title: focus[s.id],
          ),
      };
}

/// Gemeinsame Wertung. Die Gewichte sind so gewählt, dass die Reihenfolge der
/// Faktoren klar bleibt: ein Freund schlägt viel Andrang, Andrang schlägt Nähe.
class Ranking {
  static double score({
    int friends = 0,
    int busy = 0,
    double? km,
    int? freshMinutes,
    int personal = 0,
    bool unseen = false,
    double base = 0,
  }) {
    final d = (km ?? 5).clamp(0, 15).toDouble();
    final fresh = freshMinutes == null ? 0.0 : (1 - (freshMinutes.clamp(0, 240) / 240)) * 3;
    return friends * 40.0 + (busy.clamp(0, 12)) * 4.0 - d * 2.0 + fresh + personal * 1.5 + (unseen ? 2 : 0) + base * 0.3;
  }
}

import '../widgets/spot_map.dart';
import 'locl_store.dart';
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
          ? '${m.activity ?? 'Leute'} gesucht'
          : t.isAfter(now)
              ? '${hm(t)} · ${m.activity ?? 'Wer kommt mit?'}'
              : (m.activity ?? 'Wer kommt mit?');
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

  /// Reihenfolge: Freunde dort > Andrang > Event/Treffen > dale-Ranking > Nähe.
  double rank(LoclSpot s) =>
      (friends[s.id]?.length ?? 0) * 10 + count(s.id) * 2 + (badge.containsKey(s.id) ? 4 : 0) + (eventPrio[s.id] ?? 0) * 4 + store.daleScore(s) - (s.distanceKm ?? 0) * 0.3;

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

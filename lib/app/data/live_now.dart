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
      final seen = <String>{};
      for (final m in ms) {
        if (store.following.contains(m.author.id) && now.difference(m.createdAt).inMinutes < 120 && seen.add(m.author.id)) {
          (friends[e.key] ??= []).add(m.author);
        }
      }
    }
    for (final m in store.meetups) {
      final sid = m.spotId;
      if (sid == null) continue; // Gesuche ohne Ort stehen nur im Feed.
      final t = m.startsAt;
      if (t != null && t.isBefore(now.subtract(const Duration(hours: 3)))) continue;
      if (badge[sid] == null) {
        badge[sid] = t == null
            ? '${m.activity ?? 'Leute'} gesucht'
            : t.isAfter(now)
                ? '${hm(t)} · ${m.activity ?? 'sucht Leute'}'
                : 'Wer kommt mit?';
        badgeLive[sid] = true;
      }
      for (final p in [m.host, ...m.joiners]) {
        if (store.following.contains(p.id) && !(friends[sid] ?? const []).any((x) => x.id == p.id)) {
          (friends[sid] ??= []).add(p);
        }
      }
    }
    for (final e in store.events) {
      // Events (offiziell) schwarz mit Stern, Gesuche von Leuten pink.
      if (e.isLive(now)) {
        badge[e.spotId] = '★ LIVE';
        badgeLive[e.spotId] = false;
      } else if (e.start.isAfter(now) && e.start.difference(now).inHours < 12 && !badge.containsKey(e.spotId)) {
        badge[e.spotId] = '★ ${hm(e.start)}';
      }
    }
  }

  final LoclStore store;
  final Map<String, List<LoclPerson>> friends = {};
  final Map<String, String?> photo = {};
  final Map<String, LoclMoment> latest = {};
  final Map<String, String> badge = {};
  final Map<String, bool> badgeLive = {};

  /// Leute gerade dort: Check-ins plus Momente.
  int count(String spotId) => (store.live[spotId] ?? 0) + (store.momentsBySpot[spotId]?.length ?? 0);

  /// Reihenfolge: Freunde dort > Andrang > Event/Treffen > dale-Ranking > Nähe.
  double rank(LoclSpot s) =>
      (friends[s.id]?.length ?? 0) * 10 + count(s.id) * 2 + (badge.containsKey(s.id) ? 4 : 0) + store.daleScore(s) - (s.distanceKm ?? 0) * 0.3;

  Map<String, SpotPinData> get pins => {
        for (final s in store.located)
          s.id: SpotPinData(
            // Ruhige Spots bleiben kleine Punkte, damit die Karte nicht zu voll wird.
            image: photo[s.id] ?? (count(s.id) > 0 || friends.containsKey(s.id) || badge.containsKey(s.id) ? store.coverFor(s) : null),
            friends: friends[s.id] ?? const [],
            count: count(s.id),
            badge: badge[s.id],
            badgeLive: badgeLive[s.id] ?? false,
          ),
      };
}

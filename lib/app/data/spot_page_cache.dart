import 'dart:async';
import 'locl_store.dart';
import 'models.dart';

/// Was die Spot-Seite aus Supabase lädt (keine Google-Abfragen).
class SpotPageData {
  const SpotPageData({required this.moments, required this.events, required this.visits, required this.stats, required this.plans});
  final List<LoclMoment> moments;
  final List<LoclEvent> events;
  final List<SpotVisit> visits;
  final (int, int) stats;
  final List<(LoclPerson, DateTime)> plans;
}

/// Paket 1 (Belal 15.12.): Spot-Seiten sofort fertig zeigen.
/// - Merkt die Supabase-Teile einer Spot-Seite 2 Minuten. Beim zweiten Öffnen
///   ist alles sofort da, ohne Platzhalter und ohne neue Abfragen.
/// - [warm] startet das Laden schon beim Berühren einer Karte bzw. vor dem
///   Seitenwechsel. Google (Details, Fotos) startet weiterhin erst auf der
///   Seite selbst, damit Scroll-Berührungen nichts kosten.
class SpotPageCache {
  SpotPageCache._();
  static const ttl = Duration(minutes: 2);
  static final _pending = <String, (DateTime, Future<SpotPageData>)>{};
  static final _done = <String, (DateTime, SpotPageData)>{};

  /// Fertige, noch frische Daten (für den ersten Bildaufbau).
  static SpotPageData? peek(String spotId) {
    final d = _done[spotId];
    if (d == null || DateTime.now().difference(d.$1) > ttl) return null;
    return d.$2;
  }

  static Future<SpotPageData> load(LoclStore store, LoclSpot s, {bool fresh = false}) {
    final now = DateTime.now();
    if (!fresh) {
      final p = _pending[s.id];
      if (p != null && now.difference(p.$1) < ttl) return p.$2;
    }
    final f = _fetch(store, s);
    _pending[s.id] = (now, f);
    f.then((d) {
      _done[s.id] = (now, d);
    }, onError: (_) {
      _pending.remove(s.id);
    });
    // Nicht endlos wachsen.
    if (_pending.length > 60) _pending.removeWhere((_, v) => now.difference(v.$1) > ttl);
    if (_done.length > 60) _done.removeWhere((_, v) => now.difference(v.$1) > ttl);
    return f;
  }

  /// Vorladen ohne auf das Ergebnis zu warten.
  static void warm(LoclStore store, LoclSpot s) => unawaited(load(store, s).then((_) {}, onError: (_) {}));

  /// Nach eigenem Posten/Einchecken an diesem Ort neu laden.
  static void forget(String spotId) {
    _pending.remove(spotId);
    _done.remove(spotId);
  }

  static Future<SpotPageData> _fetch(LoclStore store, LoclSpot s) async {
    final r = await Future.wait<Object?>([
      store.momentsForSpot(s.id).catchError((_) => <LoclMoment>[]),
      store.api.eventsForSpot(s.id).catchError((_) => <LoclEvent>[]),
      store.api.visitsForSpot(s.id, store.following).catchError((_) => <SpotVisit>[]),
      store.api.spotStats(s.id).catchError((_) => (0, 0)),
      store.signedIn ? store.api.plansForSpot(s.id).catchError((_) => <(LoclPerson, DateTime)>[]) : Future.value(<(LoclPerson, DateTime)>[]),
    ]);
    return SpotPageData(
      moments: r[0] as List<LoclMoment>,
      events: r[1] as List<LoclEvent>,
      visits: r[2] as List<SpotVisit>,
      stats: r[3] as (int, int),
      plans: r[4] as List<(LoclPerson, DateTime)>,
    );
  }
}

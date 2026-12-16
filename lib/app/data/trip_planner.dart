import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../design/locl_colors.dart';
import 'day_builder.dart';
import 'locl_store.dart';
import 'models.dart';

/// Erstellt einen Tagesplan aus den bekannten Spots.
/// Claude plant über die Edge Function `plan-day` (Key liegt nur auf dem
/// Server). Ohne Netz oder bei Fehlern gibt es einen einfachen Regelplan.
class TripPlanner {
  TripPlanner(this.store);
  final LoclStore store;

  final _rnd = Random();

  // ---------------------------------------------------------------- Vielfalt
  // Belal 15.12.: "der zeigt oft das gleiche". Ursachen: (1) der Pool war
  // im 2-km-Umkreis fast immer dieselbe Menge, (2) Claude nimmt bei gleicher
  // Liste gern dieselben bekannten Namen, (3) nichts merkte sich, was schon
  // gezeigt wurde. Jetzt: zuletzt gezeigte Orte (über Sitzungen gemerkt)
  // fallen aus dem Pool, solange genug gute übrig sind; gezogen wird
  // gewichtet nach Bewertung (gut bewertete Orte mit vielen Stimmen kommen
  // deutlich öfter), mit Zufall und höchstens 10 Orten je Kategorie.

  static const _seenKey = 'trip_seen_v1';
  static const _seenMax = 80;
  static List<String>? _seen;

  /// Zuletzt in Tagesplänen gezeigte Orte (neueste zuletzt).
  static Future<List<String>> _loadSeen() async {
    if (_seen != null) return _seen!;
    try {
      final prefs = await SharedPreferences.getInstance();
      _seen = prefs.getStringList(_seenKey) ?? [];
    } catch (_) {
      _seen = [];
    }
    return _seen!;
  }

  /// Merkt sich gezeigte Orte, damit der nächste Plan andere bringt.
  static Future<void> remember(Iterable<String?> ids) async {
    final seen = await _loadSeen();
    for (final id in ids) {
      if (id == null) continue;
      seen
        ..remove(id)
        ..add(id);
    }
    if (seen.length > _seenMax) seen.removeRange(0, seen.length - _seenMax);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_seenKey, seen);
    } catch (_) {}
  }

  /// Gewicht beim Ziehen: Bewertung zählt stark (Belal 15.12.: "das, was
  /// oft andere auch mögen"). Ein 4,7er mit 2.000 Stimmen (~7,4) kommt etwa
  /// 4-mal so oft wie ein 4,2er mit 100 Stimmen (~3,2); schon Gezeigtes
  /// zählt nur ein Fünftel.
  double _weight(LoclSpot s, Set<String> seen) {
    // Personalisierung (16.12.): was zu dir passt, kommt öfter (bis ~2x),
    // "Nicht mein Ding" gar nicht.
    if (store.isDismissed(s.id)) return 0.001;
    final q = spotQuality(s) + 0.5;
    final fit = 1 + store.taste.fitSpot(s) / 10;
    return q * q * fit * (seen.contains(s.id) ? 0.2 : 1.0);
  }

  /// Gewichtete Zufalls-Reihenfolge ohne Zurücklegen (Efraimidis-Spirakis).
  List<LoclSpot> _weightedOrder(List<LoclSpot> spots, Set<String> seen) {
    final keyed = [for (final s in spots) (pow(_rnd.nextDouble(), 1 / _weight(s, seen)).toDouble(), s)]
      ..sort((a, b) => b.$1.compareTo(a.$1));
    return [for (final k in keyed) k.$2];
  }

  /// Nur die besseren Orte: die oberen zwei Drittel nach Bewertung, aber
  /// mindestens [n]. Unbewertete stehen damit hinten.
  List<LoclSpot> _good(Iterable<LoclSpot> spots, int n) {
    final all = spots.toList()..sort((a, b) => spotQuality(b).compareTo(spotQuality(a)));
    return all.take(max(n, (all.length * 2 / 3).round())).toList();
  }

  /// Orte für Claude: gut bewertet, gemischt, ausgewogen über Kategorien,
  /// zuletzt Gezeigtes nur, wenn sonst zu wenig da ist.
  /// [focus]: Kategorien aus der gewählten Lust bekommen mehr Plätze
  /// (bis 18), die übrigen nur wenige (4), damit Claude genug Passendes hat.
  Future<List<LoclSpot>> _pool(double km, {int n = 40, Set<String> skip = const {}, Set<String> focus = const {}}) async {
    final seen = (await _loadSeen()).toSet();
    var good = _good(store.spotsWithin(km).where((s) => !skip.contains(s.id)), n);
    final fresh = good.where((s) => !seen.contains(s.id)).toList();
    if (fresh.length >= 24) good = fresh;
    final order = _weightedOrder(good, seen);
    final perCat = <String, int>{};
    final pool = <LoclSpot>[];
    for (final s in order) {
      if (pool.length >= n) break;
      final c = perCat[s.category] ?? 0;
      if (c >= (focus.isEmpty ? 10 : focus.contains(s.category) ? 18 : 4)) continue;
      perCat[s.category] = c + 1;
      pool.add(s);
    }
    for (final s in order) {
      if (pool.length >= n) break;
      if (!pool.contains(s)) pool.add(s);
    }
    return pool;
  }

  /// [from]/[to]: Zeitraum in Stunden. [likes]/[fine]/[mode]/[day] kommen
  /// aus dem TripScreen und steuern den Plan ohne KI (und den Mindest-Umfang).
  Future<TripPlan> plan(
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
    final pool = await _pool(km, n: 60, focus: focus);
    final rule = await ruleBasedFor(prompt, km: km, from: from, to: to, likes: likes, fine: fine, mode: mode, day: day);
    TripPlan? result;
    try {
      final ai = await _planWithAi(prompt, pool);
      // Belal 16.12.: "nur 3". Liefert Claude deutlich weniger Stopps als
      // der Regelplan schafft, ist der Regelplan besser.
      if (ai != null && ai.stops.length >= min(4, rule.stops.length)) result = ai;
    } catch (e) {
      debugPrint('TripPlanner: KI-Plan fehlgeschlagen, nutze Regelplan: $e');
    }
    result ??= rule.stops.isNotEmpty ? rule : ruleBased(prompt, pool, from, to);
    unawaited(remember(result.stops.map((s) => s.spotId)));
    return result;
  }

  /// Voller Tagesplan ohne KI aus allen guten Orten im Umkreis
  /// (siehe [DayBuilder]).
  Future<TripPlan> ruleBasedFor(
    String prompt, {
    double km = 2,
    double? from,
    double? to,
    List<String> likes = const [],
    Map<String, int> fine = const {},
    String mode = 'Zu Fuß',
    DateTime? day,
  }) async {
    final seen = (await _loadSeen()).toSet();
    final now = store.now;
    final start = from ?? (now.hour + (now.minute < 30 ? 0.5 : 1.0)).toDouble();
    final spots = [for (final s in store.spotsWithin(km)) if (!store.isDismissed(s.id)) s];
    final picks = DayBuilder(
      spots: spots,
      from: start,
      to: to ?? start + 6,
      likes: likes,
      fine: fine,
      mode: mode,
      day: day ?? now,
      fit: store.taste.isEmpty ? null : store.taste.fitSpot,
      hasPhoto: (s) => store.coverFor(s) != null,
      seen: seen,
      startLat: store.lat,
      startLng: store.lng,
      random: _rnd,
    ).build();
    final stops = [
      for (final p in picks)
        TripStop(time: p.time, kind: p.step.label, title: p.spot.name, spotId: p.spot.id, mood: p.spot.mood, note: _ruleNote(p.spot)),
    ];
    final areas = <String, int>{};
    for (final p in picks) {
      final a = p.spot.info?.area ?? '';
      if (a.isNotEmpty) areas[a] = (areas[a] ?? 0) + 1;
    }
    final top = areas.entries.where((e) => e.value >= 2).toList()..sort((a, b) => b.value.compareTo(a.value));
    final where = top.isEmpty ? 'München' : top.first.key;
    return TripPlan(title: 'Dein Tag in $where', prompt: prompt, stops: stops);
  }

  /// Kurzer, wahrer Hinweis ohne KI: Art, Viertel, Bewertung.
  String _ruleNote(LoclSpot s) {
    final r = s.info?.rating, v = s.info?.ratingCount ?? 0;
    return [
      if (s.isTop) 'Top Spot',
      s.categoryLabel,
      if ((s.info?.area ?? '').isNotEmpty) s.info!.area,
      if (r != null && v >= 20) '${r.toStringAsFixed(1).replaceAll('.', ',')} ★ ($v)',
    ].join(' · ');
  }

  /// Einen Stopp ersetzen (Belal 14.12.: einzelne Spots neu mischen;
  /// 15.12.: dazu kurz sagen, was man stattdessen sucht).
  /// Ohne [wish]: kostenlos auf dem Gerät, gleiche Art, gut bewertet,
  /// noch nicht gezeigt. Mit [wish]: Claude wählt aus guten Orten in der
  /// Nähe den passendsten (ein kurzer Aufruf, keine Google-Abfrage).
  /// [ai] ist false, wenn der Wunsch nicht berücksichtigt werden konnte.
  Future<({TripStop? stop, bool ai})> swap(TripPlan plan, int i, {double km = 2, String wish = ''}) async {
    final old = plan.stops[i];
    final cur = old.spotId == null ? null : store.spot(old.spotId!);
    final used = {for (final s in plan.stops) if (s.spotId != null) s.spotId!};
    wish = wish.trim();
    if (wish.isNotEmpty) {
      try {
        final ai = await _swapWithAi(plan, i, wish, km, used);
        if (ai != null) {
          unawaited(remember([ai.spotId]));
          return (stop: ai, ai: true);
        }
      } catch (e) {
        debugPrint('TripPlanner: KI-Tausch fehlgeschlagen, tausche lokal: $e');
      }
    }
    final seen = (await _loadSeen()).toSet();
    final good = _good(store.spotsWithin(km).where((s) => !used.contains(s.id)), 12);
    final order = _weightedOrder(good, seen);
    final pick = order.where((s) => cur != null && s.category == cur.category).firstOrNull ??
        order.where((s) => s.mood == old.mood).firstOrNull;
    if (pick == null) return (stop: null, ai: false);
    unawaited(remember([pick.id]));
    return (
      stop: TripStop(time: old.time, kind: old.kind, title: pick.name, spotId: pick.id, mood: pick.mood, note: pick.meta),
      ai: wish.isEmpty,
    );
  }

  Future<TripStop?> _swapWithAi(TripPlan plan, int i, String wish, double km, Set<String> used) async {
    final old = plan.stops[i];
    final pool = await _pool(km, n: 30, skip: used);
    if (pool.length < 2) return null;
    final json = await store.api.planDay(
      prompt: wish,
      now: _nowText(),
      spots: [for (final s in pool) _spotJson(s)],
      replace: {
        'time': old.time,
        'kind': old.kind,
        'current': old.title,
        'plan': plan.stops.map((s) => '${s.time} ${s.kind}: ${s.title}').join('; '),
        'dayPrompt': plan.prompt,
      },
    );
    final raw = (json?['stops'] as List?)?.firstOrNull;
    if (raw is! Map) return null;
    final s = store.spot('${raw['spotId']}');
    if (s == null || used.contains(s.id)) return null;
    final kind = '${raw['kind'] ?? ''}'.trim();
    return TripStop(
      time: old.time, kind: kind.isEmpty ? old.kind : kind, title: s.name,
      note: '${raw['note'] ?? ''}', spotId: s.id, mood: s.mood,
    );
  }

  /// Bewertung mitschicken, damit Claude beliebte Orte bevorzugt.
  Map<String, String> _spotJson(LoclSpot s) {
    final r = s.info?.rating, v = s.info?.ratingCount ?? 0;
    return {
      'id': s.id,
      'name': s.name,
      'category': s.categoryLabel,
      'area': s.info?.area ?? '',
      if (r != null && v > 0) 'rating': '${r.toStringAsFixed(1)} ($v)',
    };
  }

  String _nowText() {
    final now = DateTime.now();
    return '${_days[now.weekday - 1]} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }

  /// Plan ohne KI: Kaffee am Morgen, Natur mittags, Markt oder Sport
  /// am Nachmittag, Drinks am Abend.
  /// Mit Zeitraum [from]–[to] (Stunden): nur Zeitfenster darin; passt
  /// keins, Stopps alle 1,5 Std. ab [from].
  TripPlan ruleBased(String prompt, [List<LoclSpot>? pool, double? from, double? to]) {
    final spots = pool ?? store.namedNearby;
    final used = <String>{};
    LoclSpot? pick(List<LoclMood> moods) {
      for (final m in moods) {
        for (final s in spots) {
          if (s.mood == m && used.add(s.id)) return s;
        }
      }
      return null;
    }

    var slots = [
      ('10:00', 'Frühstück', [LoclMood.coffee, LoclMood.food]),
      ('12:30', 'Spaziergang', [LoclMood.nature, LoclMood.sport]),
      ('15:00', 'Nachmittag', [LoclMood.nature, LoclMood.sport, LoclMood.food]),
      ('19:30', 'Abends', [LoclMood.evening, LoclMood.food]),
    ];
    if (from != null && to != null) {
      double h(String t) => double.parse(t.split(':')[0]) + double.parse(t.split(':')[1]) / 60;
      final inside = slots.where((s) => h(s.$1) >= from - 0.01 && h(s.$1) <= to - 1).toList();
      if (inside.length >= 2) {
        slots = inside;
      } else {
        String hhmm(double x) => '${(x.floor() % 24).toString().padLeft(2, '0')}:${x - x.floor() >= 0.5 ? '30' : '00'}';
        final n = ((to - from) / 1.5).floor().clamp(1, 4);
        slots = [
          for (var i = 0; i < n; i++)
            (
              hhmm(from + i * 1.5),
              from + i * 1.5 >= 18 ? 'Abends' : from + i * 1.5 < 11.5 ? 'Frühstück' : 'Unterwegs',
              from + i * 1.5 >= 18
                  ? [LoclMood.evening, LoclMood.food]
                  : from + i * 1.5 < 11.5
                      ? [LoclMood.coffee, LoclMood.food]
                      : [LoclMood.food, LoclMood.nature, LoclMood.coffee, LoclMood.sport],
            ),
        ];
      }
    }
    final stops = <TripStop>[];
    for (final (time, kind, moods) in slots) {
      final s = pick(moods);
      if (s == null) continue;
      stops.add(TripStop(
        time: time, kind: kind, title: s.name, spotId: s.id, mood: s.mood,
        note: s.meta,
      ));
    }
    final area = spots.isNotEmpty ? (spots.first.info?.area ?? '') : '';
    return TripPlan(title: area.isEmpty ? 'Dein Tag' : 'Dein Tag in $area', prompt: prompt, stops: stops);
  }

  static const _days = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

  Future<TripPlan?> _planWithAi(String prompt, List<LoclSpot> spots) async {
    if (spots.length < 2) return null;
    // Personalisierung (16.12.): Claude bekommt deine Lieblings-Arten mit.
    final likes = store.taste.isEmpty ? const <String>[] : store.taste.topSubs(n: 5);
    final json = await store.api.planDay(
      prompt: likes.isEmpty ? prompt : '$prompt (Ich mag besonders: ${likes.join(', ')})',
      now: _nowText(),
      spots: [for (final s in spots) _spotJson(s)],
    );
    if (json == null) return null;
    final stops = <TripStop>[];
    for (final raw in (json['stops'] as List? ?? [])) {
      final m = Map<String, dynamic>.from(raw as Map);
      final s = store.spot('${m['spotId']}');
      if (s == null) continue;
      stops.add(TripStop(
        time: '${m['time'] ?? ''}', kind: '${m['kind'] ?? ''}', title: s.name,
        note: '${m['note'] ?? ''}', spotId: s.id, mood: s.mood,
      ));
    }
    return TripPlan(title: '${json['title'] ?? 'Dein Tagesplan'}', prompt: prompt, stops: stops);
  }
}


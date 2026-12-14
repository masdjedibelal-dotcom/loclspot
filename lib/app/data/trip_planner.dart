import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Color;
import '../../design/locl_colors.dart';
import 'locl_store.dart';
import 'models.dart';

/// Erstellt einen Tagesplan aus den bekannten Spots.
/// Claude plant über die Edge Function `plan-day` (Key liegt nur auf dem
/// Server). Ohne Netz oder bei Fehlern gibt es einen einfachen Regelplan.
class TripPlanner {
  TripPlanner(this.store);
  final LoclStore store;

  final _rnd = Random();

  /// Orte im Umkreis, bei jedem Aufruf neu gemischt (Belal 14.12.): aus den
  /// besseren zwei Dritteln zufällig gezogen, damit jeder Plan anders wird.
  List<LoclSpot> _pool(double km, {int n = 45}) {
    final all = store.spotsWithin(km)..sort((a, b) => spotQuality(b).compareTo(spotQuality(a)));
    final good = all.take(max(n, (all.length * 2 / 3).round())).toList()..shuffle(_rnd);
    return good.take(n).toList();
  }

  Future<TripPlan> plan(String prompt, {double km = 2}) async {
    final pool = _pool(km);
    try {
      final ai = await _planWithAi(prompt, pool);
      if (ai != null && ai.stops.isNotEmpty) return ai;
    } catch (e) {
      debugPrint('TripPlanner: KI-Plan fehlgeschlagen, nutze Regelplan: $e');
    }
    return ruleBased(prompt, pool);
  }

  /// Einen Stopp durch einen anderen Ort der gleichen Art ersetzen
  /// (Belal 14.12.: einzelne Spots neu mischen). Null, wenn es keinen gibt.
  TripStop? swap(TripPlan plan, int i, {double km = 2}) {
    final old = plan.stops[i];
    final cur = old.spotId == null ? null : store.spot(old.spotId!);
    final used = {for (final s in plan.stops) s.spotId};
    final all = store.spotsWithin(km).where((s) => !used.contains(s.id)).toList()..shuffle(_rnd);
    final pick = all.where((s) => cur != null && s.category == cur.category).firstOrNull ??
        all.where((s) => s.mood == old.mood).firstOrNull;
    if (pick == null) return null;
    return TripStop(time: old.time, kind: old.kind, title: pick.name, spotId: pick.id, mood: pick.mood, note: pick.meta);
  }

  /// Plan ohne KI: Kaffee am Morgen, Natur mittags, Markt oder Sport
  /// am Nachmittag, Drinks am Abend.
  TripPlan ruleBased(String prompt, [List<LoclSpot>? pool]) {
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

    final slots = [
      ('10:00', 'Frühstück', [LoclMood.coffee, LoclMood.food]),
      ('12:30', 'Spaziergang', [LoclMood.nature, LoclMood.sport]),
      ('15:00', 'Nachmittag', [LoclMood.nature, LoclMood.sport, LoclMood.food]),
      ('19:30', 'Abends', [LoclMood.evening, LoclMood.food]),
    ];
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
    final now = DateTime.now();
    final json = await store.api.planDay(
      prompt: prompt,
      now: '${_days[now.weekday - 1]} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
      spots: [
        for (final s in spots)
          {'id': s.id, 'name': s.name, 'category': s.categoryLabel, 'area': s.info?.area ?? ''},
      ],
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

/// Farbe für einen Stopp in der Zeitleiste.
Color tripColor(TripStop s) => s.mood.color;

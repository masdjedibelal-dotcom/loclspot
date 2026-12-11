import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Color;
import 'package:google_generative_ai/google_generative_ai.dart';
import '../../design/locl_colors.dart';
import 'locl_store.dart';
import 'models.dart';

/// Erstellt einen Tagesplan aus den bekannten Spots.
/// Mit `GEMINI_API_KEY` plant die KI, sonst ein einfacher Regelplan.
class TripPlanner {
  TripPlanner(this.store);
  final LoclStore store;

  static const _apiKey = String.fromEnvironment('GEMINI_API_KEY');

  Future<TripPlan> plan(String prompt) async {
    if (_apiKey.isNotEmpty) {
      try {
        final ai = await _planWithAi(prompt);
        if (ai != null && ai.stops.isNotEmpty) return ai;
      } catch (e) {
        debugPrint('TripPlanner: KI-Plan fehlgeschlagen, nutze Regelplan: $e');
      }
    }
    return ruleBased(prompt);
  }

  /// Plan ohne KI: Kaffee am Morgen, Natur mittags, Markt oder Sport
  /// am Nachmittag, Drinks am Abend.
  TripPlan ruleBased(String prompt) {
    final spots = store.nearby;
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
        note: s.friendLine ?? (s.ratingText.isEmpty ? s.meta : '${s.ratingText} bei Google'),
      ));
    }
    final area = spots.isNotEmpty && spots.first.area.isNotEmpty ? spots.first.area : store.city;
    return TripPlan(title: 'Dein Tag in $area', prompt: prompt, stops: stops);
  }

  Future<TripPlan?> _planWithAi(String prompt) async {
    final spots = store.nearby.take(40).toList();
    final index = spots.map((s) => '${s.id} | ${s.name} | ${s.category} | ${s.area}').join('\n');
    final model = GenerativeModel(
      model: 'gemini-2.5-flash',
      apiKey: _apiKey,
      generationConfig: GenerationConfig(temperature: 0.4, responseMimeType: 'application/json'),
    );
    final res = await model.generateContent([
      Content.text('''
Du planst einen Tag in ${store.city} für die App locl. Wunsch: "$prompt".
Wähle 3 bis 5 Stopps NUR aus dieser Liste (id | name | kategorie | viertel):
$index

Antworte nur mit JSON:
{"title": "Dein ... in ...", "stops": [{"time": "10:00", "kind": "Frühstück", "spotId": "<id>", "note": "kurzer Tipp"}]}
'''),
    ]).timeout(const Duration(seconds: 20));
    final text = res.text;
    if (text == null) return null;
    final json = jsonDecode(text) as Map<String, dynamic>;
    final stops = <TripStop>[];
    for (final raw in (json['stops'] as List? ?? [])) {
      final m = raw as Map<String, dynamic>;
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

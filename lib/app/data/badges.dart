import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';

/// Badges im Stil von Local Guides, aber nur für Dinge, die man vor Ort tut.
class BadgeDef {
  const BadgeDef(this.id, this.emoji, this.name, this.what, this.tiers);
  final String id;
  final String emoji;
  final String name;
  final String what;
  final List<int> tiers;
}

const badgeDefs = [
  BadgeDef('kenner', '🗺️', 'Viertelkenner', 'Spots besucht', [5, 20, 50]),
  BadgeDef('allround', '🎯', 'Allrounder', 'Kategorien ausprobiert', [3, 5, 6]),
  BadgeDef('moment', '📸', 'Erste:r vor Ort', 'Momente gepostet', [1, 10, 50]),
  BadgeDef('streak', '🔥', 'Dranbleiber', 'Tage in Folge unterwegs', [3, 7, 30]),
  BadgeDef('kurator', '📋', 'Kurator:in', 'eigene Listen', [1, 3, 10]),
  BadgeDef('mitnehmer', '🤝', 'Mitnehmer:in', 'Aktivitäten gestartet oder mitgemacht', [1, 5, 20]),
];

const tierNames = ['Bronze', 'Silber', 'Beere'];

class EarnedBadge {
  EarnedBadge(this.def, this.value);
  final BadgeDef def;
  final int value;
  int get tier => def.tiers.where((t) => value >= t).length; // 0 = noch nicht
  int? get next => tier < def.tiers.length ? def.tiers[tier] : null;
  double get progress => next == null ? 1 : (value / next!).clamp(0, 1).toDouble();
}

List<EarnedBadge> computeBadges(Map<String, int> stats) =>
    [for (final d in badgeDefs) EarnedBadge(d, stats[d.id] ?? 0)];

/// Name statt Zahl (Belal 12.12.): steht neben dem Namen.
const levelNames = ['Neu hier', 'Entdecker', 'Unterwegs', 'Stammgast', 'Kiezkenner', 'Szenekenner', 'Stadtkenner', 'Insider', 'Local', 'Legende'];
String levelName(int level) => levelNames[(level - 1).clamp(0, levelNames.length - 1)];

int levelOf(List<EarnedBadge> b) => 1 + b.fold<int>(0, (s, e) => s + e.tier).clamp(0, 9);

/// Für Leute, deren Zahlen wir nicht kennen (Demo-Leute): stabile Werte aus der ID.
Map<String, int> pseudoStats(LoclPerson p) {
  final h = p.id.codeUnits.fold<int>(7, (a, c) => (a * 31 + c) & 0x7fffffff);
  return {
    'kenner': 3 + h % 45, 'allround': 2 + h % 5, 'moment': h % 30, 'streak': h % 12,
    'kurator': h % 4, 'mitnehmer': h % 9,
  };
}

/// Streak: Tage in Folge mit Check-in oder Moment. Lokal gespeichert.
class Streak {
  static const _key = 'dale_streak_days';

  static Future<List<String>> _days() async => (await SharedPreferences.getInstance()).getStringList(_key) ?? [];

  static String _d(DateTime t) => '${t.year}-${t.month}-${t.day}';

  static Future<void> markToday(DateTime now) async {
    final p = await SharedPreferences.getInstance();
    final days = {...(p.getStringList(_key) ?? []), _d(now)}.toList();
    await p.setStringList(_key, days.length > 60 ? days.sublist(days.length - 60) : days);
  }

  static Future<int> current(DateTime now) async {
    final days = (await _days()).toSet();
    var n = 0;
    var t = now;
    if (!days.contains(_d(t))) t = t.subtract(const Duration(days: 1));
    while (days.contains(_d(t))) {
      n++;
      t = t.subtract(const Duration(days: 1));
    }
    return n;
  }
}

/// Öffnungszeiten im OpenStreetMap-Format ("Mo-Fr 08:00-18:00; Sa 09:00-14:00").
///
/// Seit 15.12. kommen Namen, Art und Öffnungszeiten der Spots aus
/// OpenStreetMap statt live von Google (Kosten). Dieser Leser versteht die
/// häufigen Formen: Wochentage und Bereiche (auch über Sonntag hinweg),
/// mehrere Zeitfenster, über Mitternacht ("18:00-02:00"), "24/7",
/// "off"/"closed" und Feiertage ("PH", werden übergangen). Alles andere
/// (Monate, Wochennummern, Sonnenaufgang, "+") gilt als unbekannt: dann
/// liefert [OsmHours.parse] null und die App nutzt ihre Faustregel.
class OsmHours {
  OsmHours._(this._week);

  /// Zeitfenster in Minuten ab Montag 00:00; Ende kann über die Woche ragen.
  final List<(int, int)> _week;

  static const _days = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
  static final _dayTok = RegExp(r'^(Mo|Tu|We|Th|Fr|Sa|Su|PH|SH)');
  static final _time = RegExp(r'^(\d{1,2}):(\d{2})-(\d{1,2}):(\d{2})$');

  static OsmHours? parse(String? raw) {
    final s = raw?.trim();
    if (s == null || s.isEmpty) return null;
    if (s == '24/7') return OsmHours._([for (var d = 0; d < 7; d++) (d * 1440, d * 1440 + 1440)]);
    final perDay = List<List<(int, int)>?>.filled(7, null);
    // Regeln: durch ";" getrennt, manchmal auch durch ", " vor einem Wochentag.
    final rules = <String>[];
    for (final part in s.split(';')) {
      final p = part.trim();
      if (p.isEmpty) continue;
      rules.addAll(p.split(RegExp(r',\s+(?=(Mo|Tu|We|Th|Fr|Sa|Su|PH)\b)')).map((e) => e.trim()).where((e) => e.isNotEmpty));
    }
    for (final rule in rules) {
      var rest = rule;
      Set<int>? days;
      var onlyHoliday = false;
      final m = RegExp(r'^([A-Za-z,\- ]+?)\s+(?=\d|off|closed|24/7)').firstMatch(rest);
      String dayPart = '';
      if (m != null && _dayTok.hasMatch(m.group(1)!.trim())) {
        dayPart = m.group(1)!.trim();
        rest = rest.substring(m.end).trim();
      } else if (_dayTok.hasMatch(rest) && !rest.contains(':')) {
        return null; // z. B. "Mo-Fr" ohne Zeiten
      }
      if (dayPart.isNotEmpty) {
        days = {};
        var hadDay = false;
        for (final tok in dayPart.split(',')) {
          final t = tok.trim();
          if (t == 'PH' || t == 'SH') continue;
          final r = RegExp(r'^(Mo|Tu|We|Th|Fr|Sa|Su)(?:-(Mo|Tu|We|Th|Fr|Sa|Su))?$').firstMatch(t);
          if (r == null) return null;
          hadDay = true;
          final a = _days.indexOf(r.group(1)!);
          final b = r.group(2) == null ? a : _days.indexOf(r.group(2)!);
          for (var d = a;; d = (d + 1) % 7) {
            days.add(d);
            if (d == b) break;
          }
        }
        onlyHoliday = !hadDay;
      }
      if (onlyHoliday) continue;
      final target = days ?? {0, 1, 2, 3, 4, 5, 6};
      if (rest == 'off' || rest == 'closed') {
        for (final d in target) {
          perDay[d] = [];
        }
        continue;
      }
      final spans = <(int, int)>[];
      if (rest == '24/7' || rest == '00:00-24:00') {
        spans.add((0, 1440));
      } else {
        for (final t in rest.split(',')) {
          final r = _time.firstMatch(t.trim());
          if (r == null) return null;
          final a = int.parse(r.group(1)!) * 60 + int.parse(r.group(2)!);
          var b = int.parse(r.group(3)!) * 60 + int.parse(r.group(4)!);
          if (a > 1440 || b > 1440 + 720) return null;
          if (b <= a) b += 1440; // über Mitternacht
          spans.add((a, b));
        }
      }
      for (final d in target) {
        perDay[d] = spans;
      }
    }
    if (perDay.every((d) => d == null)) return null;
    return OsmHours._([
      for (var d = 0; d < 7; d++)
        for (final (a, b) in perDay[d] ?? const <(int, int)>[]) (d * 1440 + a, d * 1440 + b),
    ]);
  }

  /// Offen jetzt? Plus nächste Schließ- bzw. Öffnungszeit (lokale Zeit).
  ({bool open, DateTime? closesAt, DateTime? opensAt}) at(DateTime now) {
    const week = 7 * 1440;
    final m = (now.weekday - 1) * 1440 + now.hour * 60 + now.minute;
    final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    DateTime t(int minutes) => monday.add(Duration(minutes: minutes));
    // Fenster dieser, der letzten und der nächsten Woche (über Mitternacht).
    final spans = [
      for (final off in [-week, 0, week])
        for (final (a, b) in _week) (a + off, b + off),
    ]..sort((x, y) => x.$1.compareTo(y.$1));
    int? end;
    for (final (a, b) in spans) {
      if (a <= m && m < b) end = end == null || b > end ? b : end;
    }
    if (end != null) {
      // Direkt anschließende Fenster zusammenziehen ("Mo-Su 00:00-24:00").
      var changed = true;
      while (changed) {
        changed = false;
        for (final (a, b) in spans) {
          if (a <= end! && b > end) {
            end = b;
            changed = true;
          }
        }
      }
      return (open: true, closesAt: end! - m >= week ? null : t(end), opensAt: null);
    }
    int? next;
    for (final (a, _) in spans) {
      if (a > m && (next == null || a < next)) next = a;
    }
    return (open: false, closesAt: null, opensAt: next == null ? null : t(next));
  }
}

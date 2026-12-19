import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../data/quiet_picks.dart' show openMinutesLeft;
import '../routes.dart';
import 'common.dart';
import 'taste_parts.dart';
import 'home_parts.dart';
import 'meetup_card.dart';
import 'plan_icons.dart';
import 'event_kinds.dart';
import 'spot_map.dart' show spotIcon;

/// Home = Karte mit Blatt (Belal 15.12.): oben schwebt "Worauf hast du
/// Lust?" mit der Leiste "Tag planen" und Stimmungen, unten liegt das Blatt
/// "Heute in …" mit EINER Liste (Aktivitäten, Events, Spots). Jede Karte
/// hat genau einen Knopf: "Wer kommt mit?" bzw. "Bin dabei".

/// Aktion 1: großes Feld wie "Wohin?" bei Uber, darunter eine Wischzeile
/// mit "Tag planen" und Stimmungen. Schwebt über der Karte.
class LustBar extends StatelessWidget {
  const LustBar({super.key, this.mood, this.onMood, this.showField = true});

  /// Belal 15.12.: im Home steht das Feld klein in der Logo-Zeile
  /// ([LustField]), hier dann nur die Chip-Leiste.
  final bool showField;

  /// Gewählte Stimmung (Label aus [moods]) oder null.
  final String? mood;

  /// Belal 15.12. abends: Stimmungen filtern direkt Karte und Blatt (zweiter
  /// Tipp hebt auf). Nur das Feld "Tag planen" öffnet die Planung. Ohne Rückruf
  /// öffnen die Stimmungen wie früher die Planung.
  final ValueChanged<String?>? onMood;

  /// Belal 15.12. (Build 86): dieselben Filter wie die Top Spots in
  /// Entdecken (systemLists), je genau eine Kategorie.
  /// Belal 16.12.: "Events" ist ein eigener Filter (Events von heute, sonst
  /// der Woche), ohne Ort-Kategorie.
  static const events = 'Events';

  static const moods = [
    (events, 'Plan mir einen Abend mit einem guten Event'),
    ('Kaffee', 'Plan mir einen Tag mit gutem Kaffee'),
    ('Essen', 'Plan mir einen Abend mit gutem Essen'),
    ('Drinks', 'Plan mir einen Abend mit Drinks in einer guten Bar'),
    ('Draußen', 'Plan mir einen Nachmittag draußen'),
    ('Sport', 'Plan mir einen aktiven Tag'),
    ('Kultur', 'Plan mir einen Tag mit Kultur'),
    ('Nachts', 'Plan mir eine Nacht mit Club und Livemusik'),
  ];

  /// Welche Ort-Kategorie zu einem Filter gehört (wie in Entdecken).
  static const moodCategories = {
    'Kaffee': {'cafe'},
    'Essen': {'food'},
    'Drinks': {'bar'},
    'Draußen': {'outdoor'},
    'Sport': {'sport'},
    'Kultur': {'culture'},
    'Nachts': {'nightlife'},
  };

  static List<BoxShadow> get _shadow => [BoxShadow(color: const Color(0xFF111111).withValues(alpha: LoclColors.dark ? 0.4 : 0.14), blurRadius: 18, offset: const Offset(0, 5))];

  Widget _chip(BuildContext context, String label, {String? prompt, bool strong = false}) {
    final filter = !strong && onMood != null;
    final on = filter && mood == label;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: filter ? on : null,
        label: strong ? label : (filter ? '$label: Karte filtern' : 'Vorschlag: $label'),
        excludeSemantics: true,
        child: Pressable(
          onTap: filter ? () => onMood!(on ? null : label) : () => LoclRoutes.trip(context, prompt: prompt),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), boxShadow: _shadow.map((b) => b.scale(0.5)).toList()),
            // Liquid Glass (Belal 18.12.): Chips über der Karte als Glas
            // (ohne Unschärfe, damit die Karte flüssig bleibt). Gewählt: Tinte.
            child: LiquidGlass(
            lite: true,
            milk: 0.78,
            borderRadius: BorderRadius.circular(999),
            child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            constraints: const BoxConstraints(minHeight: 38),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
            decoration: BoxDecoration(
              color: strong ? LoclColors.pink : (on ? LoclColors.ink : Colors.transparent),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: LoclType.meta.copyWith(fontSize: 14, fontWeight: FontWeight.w700, color: strong ? Colors.white : (on ? LoclColors.cream : LoclColors.ink))),
              if (on) ...[
                const SizedBox(width: 6),
                Icon(Icons.close_rounded, size: 15, color: LoclColors.cream),
              ],
            ]),
          ),
          ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ink = LoclColors.ink;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (showField) Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Semantics(
          button: true,
          label: 'Tag planen. dale schlägt dir was vor.',
          excludeSemantics: true,
          child: Pressable(
            onTap: () => LoclRoutes.trip(context),
            child: Container(
              height: textScaled(context, 52),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(color: LoclColors.card, borderRadius: BorderRadius.circular(999), boxShadow: _shadow),
              child: Row(children: [
                const Icon(Icons.auto_awesome_rounded, size: 21, color: LoclColors.pink),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Tag planen',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 17, color: ink.withValues(alpha: 0.62))),
                ),
              ]),
            ),
          ),
        ),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 8, 6, 10),
        child: Row(children: [
          // Belal 16.12.: kein eigener "Tag planen"-Chip mehr, das Feld oben
          // heißt jetzt so.
          for (final (label, prompt) in moods) _chip(context, label, prompt: prompt),
        ]),
      ),
    ]);
  }
}

/// Ein Eintrag der Heute-Liste: genau eins von Aktivität, Event oder Spot.
class TodayEntry {
  const TodayEntry.meetup(LoclMeetup this.meetup, {this.spot}) : event = null;
  const TodayEntry.event(LoclEvent this.event, LoclSpot this.spot) : meetup = null;
  const TodayEntry.spot(LoclSpot this.spot)
      : meetup = null,
        event = null;
  final LoclMeetup? meetup;
  final LoclEvent? event;
  final LoclSpot? spot;

  String get key => meetup != null ? 'm${meetup!.id}' : event != null ? 'e${event!.id}' : 's${spot!.id}';
}

/// Mischt die Liste: zuerst Aktivitäten (dale-Treffen eingeschlossen), dann
/// abwechselnd Events von heute und gute offene Orte. Jeder Ort nur einmal,
/// höchstens [max] Karten. Keine Gruppen (Belal 15.12.).
List<TodayEntry> todayEntries({
  required List<LoclMeetup> meetups,
  required List<(LoclEvent, LoclSpot)> events,
  required List<LoclSpot> spots,
  required LoclSpot? Function(String id) spotOf,
  int maxMeetups = 3,
  int max = 8,
}) {
  final out = <TodayEntry>[];
  final usedSpots = <String>{};
  for (final m in meetups) {
    if (out.length >= maxMeetups) break;
    out.add(TodayEntry.meetup(m, spot: m.spotId == null ? null : spotOf(m.spotId!)));
    if (m.spotId != null) usedSpots.add(m.spotId!);
  }
  final ev = [for (final (e, s) in events) if (!usedSpots.contains(s.id)) (e, s)];
  final sp = spots.where((s) => !usedSpots.contains(s.id)).toList();
  var i = 0, j = 0;
  while (out.length < max && (i < ev.length || j < sp.length)) {
    if (i < ev.length) {
      final (e, s) = ev[i++];
      if (usedSpots.add(s.id)) out.add(TodayEntry.event(e, s));
    }
    if (out.length >= max) break;
    while (j < sp.length) {
      final s = sp[j++];
      if (usedSpots.add(s.id)) {
        out.add(TodayEntry.spot(s));
        break;
      }
    }
  }
  return out;
}

/// Art und Titel einer Karte der Heute-Liste, z. B. ("Event · Täglich bis
/// 23.12.", "Sternenflotte auf der Alten Utting"). Dieselben Worte stehen im
/// Home auf dem ausgewählten Pin (Belal 16.12.).
(String kind, String title) todayLabel(BuildContext context, TodayEntry entry) {
  final now = context.store.now;
  if (entry.meetup case final m?) {
    final dale = m.host.username == 'dale';
    return ('${dale ? 'dale-Treffen' : 'Aktivität'} · ${meetupWhen(m, now)}', meetupText(context, m));
  }
  if (entry.event case final e?) {
    return ('Event · ${e.isMultiDay || e.timeUnknown ? e.badgeOn(now) : whenText(e.start, now)}', e.title);
  }
  final sp = entry.spot!;
  // Belal 17.12.: kein "Weil du Kaffee magst" (zu lang), nur die Art des Orts.
  // Die Personalisierung bestimmt weiter Reihenfolge und Farbe.
  return (sp.categoryLabel, sp.name);
}

/// Karte der Heute-Liste: Bild links, Art, Name, eine Infozeile, EIN Knopf.
class TodayCard extends StatelessWidget {
  const TodayCard({super.key, required this.entry, this.live, this.selected = false, this.onShow, this.onSelect});
  final TodayEntry entry;
  final LiveNow? live;

  /// Gehört zum ausgewählten Pin: zarter Beere-Rand.
  final bool selected;

  /// Tipp aufs Bild: auf der Karte zeigen (ohne Moment).
  final VoidCallback? onShow;

  /// Tipp auf die Karte: zuerst auswählen (Rahmen, Pin), dann öffnen.
  final VoidCallback? onSelect;

  /// Feste Höhe, damit im zugeklappten Blatt genau eine Karte passt.
  // Belal 15.12. (Build 86): kompakter, damit mehr Karte sichtbar bleibt.
  static double height(BuildContext context) => textScaled(context, 100);

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final now = store.now;
    final ink = LoclColors.ink;
    final m = entry.meetup;
    final e = entry.event;
    final s = entry.spot;

    late final String kind;
    late final String title;
    late final String meta;
    late final Color tint;
    late final Color accent;
    late final IconData icon;
    String? img;
    late final VoidCallback onTap;
    Widget button;

    if (m != null) {
      final base = activityColor(m.activity);
      tint = Color.lerp(base, Colors.white, 0.25)!;
      accent = LoclColors.activity;
      icon = activityIcon(m.activity ?? '');
      final label = todayLabel(context, entry);
      kind = label.$1;
      title = label.$2;
      final people = 1 + m.joiners.length;
      meta = [
        if (meetupWhere(context, m) case final w when w != 'Ort offen') w,
        '$people dabei',
      ].join(' · ');
      img = m.imageUrl ?? (s == null ? null : store.coverFor(s));
      onTap = () => showMeetup(context, m);
      final mine = m.host.id == store.userId;
      final joined = m.joiners.any((p) => p.id == store.userId);
      button = mine
          ? _TodayButton(label: 'Deine', color: ink.withValues(alpha: 0.08), textColor: ink, onTap: () => showMeetup(context, m))
          : m.isFull && !joined
              ? _TodayButton(label: 'Voll', color: ink.withValues(alpha: 0.06), textColor: ink.withValues(alpha: 0.5))
              : _TodayButton(
                  label: joinLabel(context, m, joined),
                  color: joined ? ink.withValues(alpha: 0.08) : LoclColors.activity,
                  textColor: joined ? ink : Colors.white,
                  onTap: () => toggleJoinMeetup(context, m, joined),
                );
    } else if (e != null) {
      // Belal 16.12. nachts: Bild nach Event-Art (Festival, Weihnachtsmarkt,
      // Konzert …), nicht nach dem Ort (Theresienwiese war ein Tannenbaum).
      final k = EventKind.of(e);
      tint = k.surface;
      accent = k.ink;
      icon = k.icon;
      // Heute-Liste: "heute 18:00" statt Wochentag; Mehrtägige "Jetzt offen".
      final label = todayLabel(context, entry);
      kind = label.$1;
      title = label.$2;
      if (s == null) return const SizedBox.shrink();
      // Belal 16.12.: "42× gespeichert · 9× empfohlen" (erst ab 10) statt Weg.
      final stats = store.statsText('event', e.id);
      meta = [if (s.hasName) s.name, if (stats != null) stats else if (s.distanceKm != null) walkText(s.distanceKm)].join(' · ');
      img = e.imageUrl ?? store.coverFor(s);
      onTap = () => LoclRoutes.event(context, e);
      // Belal 17.12.: wie in Entdecken die zwei runden Symbole (Freunde fragen,
      // Aktivität starten) statt des großen "Wer kommt mit?".
      button = PlanIcons(spot: s, event: e, size: 34);
    } else {
      final sp = s!;
      final (bg, fg) = placeColors(sp.category);
      tint = bg;
      // Personalisierung (16.12.): der stärkste Grund statt "Top Spot",
      // z. B. "Weil du Italienisch magst", "Will ich hin" (lila), "Mal was Neues".
      final why = spotReason(context, sp);
      accent = reasonColor(why) ?? fg;
      icon = spotIcon(sp);
      final label = todayLabel(context, entry);
      kind = label.$1;
      title = label.$2;
      final n = live?.count(sp.id) ?? 0;
      // Belal 16.12.: "42× gespeichert · 9× empfohlen" (erst ab 10).
      final stats = store.statsText('spot', sp.id);
      meta = [
        if (n >= 2) '$n Leute da' else if (stats != null) stats else if (openUntilText(sp, now) case final t?) t,
        if (sp.distanceKm != null) walkText(sp.distanceKm),
      ].join(' · ');
      img = live?.pins[sp.id]?.image ?? store.coverFor(sp);
      onTap = () => showPlaceSheet(context, sp, onOpen: () => LoclRoutes.spot(context, sp));
      button = PlanIcons(spot: sp, size: 34);
    }
    if (img == null && s != null) WidgetsBinding.instance.addPostFrameCallback((_) => store.ensureCovers([s]));

    // Moment am Ort (Belal 15.12.): keine eigene Reihe mehr, das Foto steht
    // im Pin und hier auf der Karte. Tipp aufs Bild öffnet den Moment.
    final moments = s == null ? 0 : (live?.momentsToday(s.id) ?? 0);
    final thumb = textScaled(context, 76);
    final picture = Container(
      width: thumb,
      height: thumb,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(14)),
      child: Stack(fit: StackFit.expand, children: [
        Center(child: DaleIcon(icon, size: 30, color: accent)),
        if (img != null) NetImage(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
        if (moments > 0)
          Positioned(
            left: 6,
            top: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: LoclColors.pink, borderRadius: BorderRadius.circular(9)),
              child: Text(moments == 1 ? 'Moment' : '$moments Momente', style: LoclType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ),
      ]),
    );
    final VoidCallback? onPicture = moments > 0 ? () => LoclRoutes.moments(context, [s!.id]) : onShow;
    return SizedBox(
      height: TodayCard.height(context),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: selected ? Border.all(color: LoclColors.pink, width: 2.5) : null),
        child: SoftCard(
          padding: const EdgeInsets.all(8),
          radius: 20,
          onTap: () {
            onSelect?.call();
            onTap();
          },
          onLongPress: s == null || m != null ? null : () => showSpotTasteSheet(context, s),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            if (onPicture == null)
              picture
            else
              Semantics(button: true, label: moments > 0 ? 'Moment ansehen' : 'Auf der Karte zeigen', child: GestureDetector(onTap: onPicture, child: picture)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(kind.toUpperCase(),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: accent)),
                const SizedBox(height: 2),
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.heading.copyWith(fontSize: 16, height: 1.2, color: ink)),
                const SizedBox(height: 4),
                // Knopf in der Zeile neben Gehzeit/Öffnungszeit (spart eine Zeile).
                Row(children: [
                  Expanded(child: Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12.5))),
                  const SizedBox(width: 6),
                  button,
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _TodayButton extends StatelessWidget {
  const _TodayButton({required this.label, required this.color, required this.textColor, this.onTap});
  final String label;
  final Color color;
  final Color textColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(label, maxLines: 1, style: LoclType.button.copyWith(fontSize: 12.5, color: textColor)),
          ),
        ),
      );
}


/// Kleines "Tag planen"-Feld (Belal 16.12., vorher "Worauf hast du Lust?") für die Logo-Zeile im Home (Belal
/// 15.12.: mehr Platz für die Karte). Öffnet die Planung wie das große Feld.
class LustField extends StatelessWidget {
  const LustField({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Tag planen. dale schlägt dir was vor.',
        excludeSemantics: true,
        // Belal 17.12.: kein Suchfeld-Schlitz, sondern eine kleine KI-Pille.
        child: Pressable(
          onTap: () => LoclRoutes.trip(context),
          child: Container(
            height: 36,
            padding: const EdgeInsets.fromLTRB(11, 0, 14, 0),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [LoclColors.pink, LoclColors.violet], begin: Alignment.centerLeft, end: Alignment.centerRight),
              borderRadius: BorderRadius.circular(999),
              boxShadow: [BoxShadow(color: LoclColors.pink.withValues(alpha: 0.28), blurRadius: 14, offset: const Offset(0, 4))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.auto_awesome_rounded, size: 16, color: Colors.white),
              const SizedBox(width: 6),
              Text('Tag planen', maxLines: 1, style: LoclType.textStrong.copyWith(fontSize: 14, color: Colors.white)),
            ]),
          ),
        ),
      );
}

/// "Offen bis 23:00" aus Googles Zeiten, sonst null (Faustregel zeigen wir nicht).
String? openUntilText(LoclSpot s, DateTime now) {
  final c = s.info?.closesAt?.toLocal();
  if (c != null && c.isAfter(now)) return 'Offen bis ${hm(c)}';
  if ((openMinutesLeft(s, now) ?? 0) >= 1440 && s.info?.hoursKnown == true) return 'Rund um die Uhr offen';
  return null;
}

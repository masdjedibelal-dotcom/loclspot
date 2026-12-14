import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import '../data/start_areas.dart';
import 'cards.dart';
import 'common.dart';
import 'meetup_card.dart';
import 'invite.dart' show inviteFriends;
import 'spot_map.dart';
import '../routes.dart';

/// Farbe je Art (Belal 13.12., "Ort überall gleich"): Draußen Blau, Sport
/// Mint, Trinken/Essen Gelb, Kultur Flieder, Plätze Rosa. Gleich auf Pin,
/// Ort-Karte, Kachel und Stimmungs-Chip.
(Color, Color) placeColors(String category) {
  final (bg, fg) = switch (category) {
    'outdoor' => (const Color(0xFFCFEFFF), const Color(0xFF1F5E96)),
    'sport' => (const Color(0xFFD9F7EC), const Color(0xFF2F6B4F)),
    'cafe' || 'bar' || 'nightlife' || 'food' => (const Color(0xFFFFF0C2), const Color(0xFF8A6510)),
    'culture' => (const Color(0xFFE6DEFF), const Color(0xFF5B3FB0)),
    _ => (const Color(0xFFFFD6E4), const Color(0xFFA0365A)),
  };
  // Dunkelmodus: Fläche gedämpft, Schrift dunkler für genug Kontrast.
  return LoclColors.dark ? (LoclColors.soft(bg), Color.lerp(fg, const Color(0xFF000000), 0.35)!) : (bg, fg);
}

/// Die eine Filterzeile für Home und Karte.
enum HomeFilter {
  forYou('Für dich', DaleIcons.foryou),
  myGroups('Gruppen', DaleIcons.groups),
  withFriends('Freunde', DaleIcons.friends),
  today('Heute', DaleIcons.today),
  alone('Neue Leute', DaleIcons.walk);

  const HomeFilter(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Kleiner Schalter Feed | Karte, nur Symbole (Belal 13.12.): aktive Hälfte
/// schwarz. Oben rechts auf Home und Karte an derselben Stelle.
class ViewSwitch extends StatelessWidget {
  const ViewSwitch({super.key, required this.feed, required this.onChanged});
  final bool feed;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget half(String label, IconData icon, bool active, bool value) => Semantics(
          button: true,
          selected: active,
          label: label,
          excludeSemantics: true,
          child: Pressable(
            onTap: () => onChanged(value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 36,
              height: 30,
              decoration: BoxDecoration(color: active ? const Color(0xFF111111) : Colors.transparent, borderRadius: BorderRadius.circular(15)),
              child: DaleIcon(icon, size: 17, color: active ? Colors.white : const Color(0xFF6B6B6B)),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: LoclColors.pureWhite,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Color(0x1F111111), blurRadius: 12, offset: Offset(0, 3))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        half('Feed', DaleIcons.feed, feed, true),
        half('Karte', DaleIcons.map, !feed, false),
      ]),
    );
  }
}

/// Glas-Fläche mit echtem Blur (wie die Tab-Leiste).
class GlassBox extends StatelessWidget {
  const GlassBox({super.key, required this.child, this.radius = 20, this.padding = EdgeInsets.zero});
  final Widget child;
  final double radius;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) =>
      LiquidGlass(borderRadius: BorderRadius.circular(radius), padding: padding, milk: 0.5, child: child);
}

/// Filter-Chip (ein Stil für Home und Karte).
class FilterPill extends StatelessWidget {
  const FilterPill({super.key, required this.label, required this.selected, required this.onTap, this.glass = false, this.icon, this.iconOnly = false});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool glass;

  /// Symbol vor dem Text (Belal 13.12.: mehr Symbole als Text).
  final IconData? icon;

  /// Nur das Symbol zeigen (Karte), ausgewählt kommt der Text dazu.
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : LoclColors.ink;
    final showText = !iconOnly || selected || icon == null;
    final label0 = Text(label, style: LoclType.textStrong.copyWith(fontSize: 13, color: fg));
    final text = icon == null
        ? label0
        : Row(mainAxisSize: MainAxisSize.min, children: [
            DaleIcon(icon, size: 17, color: selected ? Colors.white : LoclColors.pink),
            if (showText) ...[const SizedBox(width: 6), label0],
          ]);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: selected || !glass
            ? Container(
                height: 34,
                padding: EdgeInsets.symmetric(horizontal: showText ? 13 : 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? const Color(0xFF111111) : LoclColors.white,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: selected ? const Color(0xFF111111) : LoclColors.line),
                ),
                child: text,
              )
            : GlassBox(
                radius: 17,
                child: SizedBox(height: 34, child: Padding(padding: EdgeInsets.symmetric(horizontal: showText ? 13 : 9), child: Center(child: text)))),
      ),
    );
  }
}

/// Ein Eintrag im Live-Ticker.
class TickerItem {
  const TickerItem(this.text, {this.ago = '', this.onTap, this.person, this.name, this.image, this.icon, this.nameInSheetOnly = false});

  /// Name nur im Blatt zeigen, in der Zeile reicht das Profilbild (K3).
  final bool nameInSheetOnly;

  /// Was passiert (ohne Namen, wenn [name] gesetzt ist).
  final String text;
  final String ago;
  final VoidCallback? onTap;

  /// Wer (Profilbild vorne), sonst Ortsbild [image] oder Symbol [icon].
  final LoclPerson? person;

  /// Fett vor dem Text, z. B. "Paul".
  final String? name;
  final String? image;
  final IconData? icon;
  String get full => name == null ? text : '$name $text';
}

/// Rundes Bild vorne im Ticker: Profilbild mit dale-Verlauf als Ring,
/// sonst Ortsfoto oder Symbol; unten rechts der pulsierende Live-Punkt.
class _TickerFace extends StatelessWidget {
  const _TickerFace(this.it);
  final TickerItem it;
  @override
  Widget build(BuildContext context) {
    final p = it.person;
    final url = p?.avatarUrl ?? it.image;
    final core = Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: LoclColors.blush,
        image: url == null ? null : DecorationImage(image: NetworkImage(url), fit: BoxFit.cover),
      ),
      alignment: Alignment.center,
      child: url != null
          ? null
          : p != null
              ? Text(p.name.isEmpty ? '?' : p.name.characters.first.toUpperCase(),
                  style: LoclType.textStrong.copyWith(fontSize: 13, color: const Color(0xFF111111)))
              : DaleIcon(it.icon ?? DaleIcons.live, size: 16, color: LoclColors.pink),
    );
    return SizedBox(
      width: 36,
      height: 36,
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LoclColors.gradient),
          child: Container(padding: const EdgeInsets.all(1), decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white), child: core),
        ),
        Positioned(
          right: -1,
          bottom: -1,
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
            child: const LiveDot(size: 8, gradient: true),
          ),
        ),
      ]),
    );
  }
}

/// Live-Ticker: eine Zeile, wechselt alle 4 Sekunden. Tipp öffnet das Blatt
/// "Gerade passiert" mit allen Einträgen.
class LiveTicker extends StatefulWidget {
  const LiveTicker({super.key, required this.items, this.glass = false});
  final List<TickerItem> items;
  final bool glass;
  @override
  State<LiveTicker> createState() => _LiveTickerState();
}

Widget _tickerText(TickerItem it, double size, {bool row = false}) => Text.rich(
      TextSpan(children: [
        if (it.name != null && !(row && it.nameInSheetOnly)) TextSpan(text: '${it.name} ', style: LoclType.textStrong.copyWith(fontSize: size, fontWeight: FontWeight.w800)),
        TextSpan(text: it.text, style: LoclType.text.copyWith(fontSize: size, color: LoclColors.ink)),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

class _LiveTickerState extends State<LiveTicker> {
  int _i = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted && widget.items.length > 1 && !isCovered(context)) setState(() => _i++);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _open() => showGlassSheet(
        context,
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Gerade passiert', style: LoclType.heading.copyWith(fontSize: 20)),
              const SizedBox(height: 10),
              Flexible(
                child: ListView(shrinkWrap: true, children: [
                  for (final it in widget.items)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: _TickerFace(it),
                      minLeadingWidth: 36,
                      title: _tickerText(it, 15),
                      subtitle: it.ago.isEmpty ? null : Text(it.ago, style: LoclType.meta),
                      onTap: it.onTap == null
                          ? null
                          : () {
                              Navigator.of(c).pop();
                              it.onTap!();
                            },
                    ),
                ]),
              ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final it = widget.items[_i % widget.items.length];
    final row = AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      transitionBuilder: (c, a) =>
          FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a), child: c)),
      child: Row(key: ValueKey(_i % widget.items.length), children: [
        _TickerFace(it),
        const SizedBox(width: 10),
        Expanded(child: _tickerText(it, 13.5, row: true)),
        if (it.ago.isNotEmpty) ...[const SizedBox(width: 6), Text(it.ago, style: LoclType.meta.copyWith(fontSize: 12))],
      ]),
    );
    return Semantics(
      button: true,
      label: 'Gerade passiert: ${it.full}',
      excludeSemantics: true,
      child: Pressable(
        onTap: _open,
        child: widget.glass
            ? GlassBox(radius: 24, padding: const EdgeInsets.fromLTRB(6, 6, 14, 6), child: row)
            : Container(
                padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
                decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(24)),
                child: row,
              ),
      ),
    );
  }
}

/// Ort-Karte (überall gleich): Farbkachel mit Symbol und schwarzer Zahl
/// (offene Aktivitäten), Art, Name, ein Grund, Gesichter + Zahl.
class PlaceCard extends StatelessWidget {
  const PlaceCard(
      {super.key,
      required this.spot,
      required this.live,
      required this.onTap,
      this.reason,
      this.width = 270,
      this.index,
      this.selected = false,
      this.blurb,
      this.onStart,
      this.nameLines = 1});
  final LoclSpot spot;

  /// K4: kleines Plus unten rechts auf dem Bild ("hier was starten"), ohne Text.
  final VoidCallback? onStart;

  /// Redaktioneller Satz unter dem Namen (Top Spots, Belal 13.12.).
  final String? blurb;

  /// Name darf umbrechen (Feed, wie im Entwurf), auf der Karte eine Zeile.
  final int nameLines;
  final LiveNow live;
  final VoidCallback onTap;
  final String? reason;
  final double width;

  /// Nummer des Pins (Karussell der Karte), sonst null.
  final int? index;

  /// Gerade auf der Karte ausgewählt: schwarzer Rand.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = placeColors(spot.category);
    final acts = live.openActs(spot.id);
    final faces = placeFaces(live, spot.id);
    final crowd = crowdWord(live.count(spot.id), growing: live.growing(spot.id));
    // Belal 14.12.: gibt es hier ein Event (läuft oder in den nächsten 12 h),
    // steht der Event-Name groß, der Ort klein darunter.
    final now = context.store.now;
    final event = context.store.events
        .where((e) => e.spotId == spot.id && (e.isLive(now) || (e.isMultiDay && e.runsOn(now)) || (e.start.isAfter(now) && e.start.difference(now).inHours < 12)))
        .firstOrNull;
    // Entwurf: Status · Art in der Farbe der Art ("WIRD VOLL ↑ · PARK").
    final tag = [
      if (crowd != null) '$crowd ↑',
      if (event != null) 'Event · ${event.isLive(now) ? 'läuft' : event.shortTimeOn(now)}' else spot.categoryLabel,
    ].join(' · ');
    final people = placePeopleText(live, spot.id);
    final store = context.store;
    final photo = live.pins[spot.id]?.image ?? store.coverFor(spot);
    if (photo == null) WidgetsBinding.instance.addPostFrameCallback((_) => store.ensureCovers([spot]));
    // Keine doppelte Zeile: geht der Grund nur um Leute vor Ort, reicht die Gesichter-Zeile.
    final why = reason ?? live.reason(spot);
    final aboutPeople = people != null && faces.isNotEmpty && RegExp(r'(ist|sind|Person|Leute).*(da|hier)').hasMatch(why);
    // Infozeile wie im Entwurf: "14 Aktivitäten · Event um 20:00", sonst Weg.
    // Belal 14.12.: Aktivitäten am Ort gebündelt, in Lila unter dem Namen.
    final spotActs = [
      for (final m in store.feedMeetups)
        if (m.spotId == spot.id && !m.isFull && (m.startsAt == null || m.startsAt!.isAfter(now.subtract(const Duration(hours: 1))))) m
    ]..sort((a, b) => (a.startsAt ?? now).compareTo(b.startsAt ?? now));
    final actLine = spotActs.isEmpty
        ? null
        : [
            '${spotActs.first.activity ?? 'Aktivität'} · ${meetupWhen(spotActs.first, now)}',
            if (spotActs.length > 1) '+${spotActs.length - 1}',
          ].join(' · ');
    // Belal 14.12.: alle, die da sind (nicht nur mit Moment), plus Momente.
    final n = math.max(live.count(spot.id), faces.length);
    final fr = live.friends[spot.id]?.length ?? 0;
    final momentsNow = live.momentsToday(spot.id);
    final peopleLine = [
      if (n > 0) fr > 0 && people != null && people.isNotEmpty ? people : (n == 1 ? '1 Person da' : '$n Leute da'),
      if (momentsNow > 0) momentsNow == 1 ? '1 Moment' : '$momentsNow Momente',
    ].join(' · ');
    final info = [
      if (event != null) spot.name,
      if (event == null && !aboutPeople && !why.startsWith('Aktivität') && !why.contains('gerade da') && !why.contains('Moment') && why != walkText(spot.distanceKm)) why,
      if (spot.distanceKm != null) walkText(spot.distanceKm),
    ].take(2).join(' · ');
    return SizedBox(
      width: width,
      child: SoftCard(
        padding: const EdgeInsets.all(12),
        radius: 18,
        onTap: onTap,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            // Kein dicker schwarzer Rand mehr (Belal 13.12.): ausgewählt = zarter Pink-Rand.
            border: null, // Auswahl nur am Pin zeigen (Belal 13.12.)
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Stack(clipBehavior: Clip.none, children: [
              // Echtes Ortsfoto (Moment oder Google-Titelbild, live geladen), sonst Farbkachel.
              // Größer und mittig (Belal 13.12.: ruhiger, kein leerer Rand unten).
              Container(
                width: 76,
                height: 76,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
                child: photo == null
                    ? DaleIcon(categoryIcon(spot.category), color: fg, size: 30)
                    : NetImage(photo, fit: BoxFit.cover, errorBuilder: (_, __, ___) => DaleIcon(categoryIcon(spot.category), color: fg, size: 30)),
              ),
              if (acts > 0)
                Positioned(
                  right: -8,
                  top: -7,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 22),
                    height: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: const Color(0xFF111111), borderRadius: BorderRadius.circular(11), border: Border.all(color: Colors.white, width: 2)),
                    child: Text('$acts', style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ),
              if (onStart != null)
                Positioned(
                  right: -6,
                  bottom: -6,
                  child: Semantics(
                    button: true,
                    label: 'Hier was starten',
                    child: GestureDetector(
                      onTap: onStart,
                      child: Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                        child: const Icon(Icons.add_rounded, size: 16, color: Colors.white),
                      ),
                    ),
                  ),
                ),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (index != null || tag.isNotEmpty)
                  Row(children: [
                    if (index != null) ...[
                      Container(
                        width: 16,
                        height: 16,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(color: Color(0xFF111111), shape: BoxShape.circle),
                        child: Text('$index', style: LoclType.meta.copyWith(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white)),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(tag,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: LoclType.meta
                              .copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: crowd != null ? const Color(0xFFB4501E) : fg)),
                    ),
                  ]),
                const SizedBox(height: 2),
                Text(event?.title ?? spot.name, maxLines: nameLines, overflow: TextOverflow.ellipsis, style: LoclType.card.copyWith(fontSize: 17, height: 1.15)),
                const SizedBox(height: 3),
                if (blurb != null) ...[
                  const SizedBox(height: 2),
                  Text(blurb!, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.text.copyWith(fontSize: 13, height: 1.35, color: LoclColors.ink)),
                  const SizedBox(height: 4),
                ],
                if (actLine != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Row(children: [
                      DaleIcon(DaleIcons.activity, size: 13, color: LoclColors.activity),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(actLine,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: LoclColors.activity)),
                      ),
                    ]),
                  ),
                if (info.isNotEmpty)
                  Text(info, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12, color: const Color(0xFF555555))),
                if (peopleLine.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(children: [
                    if (faces.isNotEmpty) ...[
                      LoclAvatarStack(avatars: [for (final p in faces.take(3)) personAvatarOf(p, size: 22)], size: 22),
                      const SizedBox(width: 6),
                    ],
                    // Belal 14.12.: Zahlen mit Symbol statt langem Text, damit nichts abgeschnitten wird.
                    if (fr > 0 && people != null && people.isNotEmpty)
                      Flexible(
                          child: Text(people,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: LoclColors.ink)))
                    else if (n > 0)
                      _Stat(icon: Icons.person_rounded, value: n, label: n == 1 ? '1 Person da' : '$n Leute da'),
                    if (momentsNow > 0) ...[
                      const SizedBox(width: 8),
                      _Stat(icon: Icons.photo_camera_rounded, value: momentsNow, label: momentsNow == 1 ? '1 Moment' : '$momentsNow Momente'),
                    ],
                  ]),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Kleine Zahl mit Symbol ("👤 2"), liest sich für Screenreader als Text.
class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.value, required this.label});
  final IconData icon;
  final int value;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        excludeSemantics: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: LoclColors.ink),
          const SizedBox(width: 3),
          Text('$value', style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w800, color: LoclColors.ink)),
        ]),
      );
}

/// Kurzer redaktioneller Satz zu einem Ort, aus dem, was wir wissen
/// (Art, Viertel, wie bekannt, wie gut, offen). Nie Sterne oder Zahlen.
String editorialLine(LoclSpot s) {
  final v = s.info?.ratingCount ?? 0;
  final r = s.info?.rating ?? 0;
  final kind = s.categoryLabel;
  final area = districtAt(s.lat, s.lng) ?? s.info?.area ?? '';
  final where = area.isNotEmpty && area != 'München' ? ' in $area' : '';
  final h = s.name.hashCode.abs();
  String pick(List<String> o) => o[h % o.length];
  final lead = v >= 5000
      ? pick(['Ein Klassiker$where: ', 'Kennt hier jeder$where: ', 'Fester Teil der Stadt$where: '])
      : v >= 1500
          ? pick(['Sehr beliebt$where: ', 'Viel empfohlen$where: ', 'Ein Liebling$where: '])
          : r >= 4.6
              ? pick(['Kleiner Geheimtipp$where: ', 'Noch nicht überlaufen$where: ', 'Lohnt den Umweg$where: '])
              : pick(['Solide Wahl$where: ', 'Gute Adresse$where: ']);
  final tail = switch (s.category) {
    'cafe' => pick(['guter Kaffee, Zeit zum Bleiben.', 'perfekt für eine Pause zu zweit.', 'zum Ankommen und Quatschen.']),
    'bar' => pick(['ideal für den Feierabend-Drink.', 'gute Drinks, gute Stimmung.', 'hier wird der Abend lang.']),
    'nightlife' => pick(['wenn der Abend weitergehen soll.', 'hier wird getanzt.']),
    'food' => pick(['hier isst man gern in Runde.', 'gutes Essen ohne Umwege.', 'für ein Essen mit Freunden.']),
    'outdoor' => pick(['raus, durchatmen, Leute treffen.', 'zum Spazieren und Sitzenbleiben.', 'bei jedem Wetter ein guter Plan.']),
    'sport' => pick(['hier findest du Mitspieler.', 'zusammen trainiert es sich leichter.']),
    'culture' => pick(['zum Schauen, Staunen und Reden danach.', 'gut für einen Nachmittag zu zweit.']),
    _ => pick(['einen Abstecher wert.']),
  };
  final open = s.info?.openNow == true ? ' Gerade offen.' : '';
  return kind.isEmpty ? '$lead$tail$open' : '$lead$kind, $tail$open';
}

/// Ideen für eine erste Aktivität, passend zur Art des Orts.
List<String> placeIdeas(String category) => switch (category) {
      'cafe' => const ['Kaffee trinken', 'Quatschen', 'Zusammen arbeiten'],
      'bar' || 'nightlife' => const ['Auf einen Drink', 'Feierabend', 'Tanzen gehen'],
      'food' => const ['Zusammen essen', 'Mittagspause', 'Neues probieren'],
      'outdoor' => const ['Spazieren', 'Picknick', 'Joggen'],
      'sport' => const ['Zusammen trainieren', 'Mitspieler finden'],
      'culture' => const ['Zusammen hingehen', 'Danach was trinken'],
      _ => const ['Treffen', 'Zusammen hingehen'],
    };

/// Gesichter an einem Ort: Freunde zuerst, dann andere, die gerade da sind.
List<LoclPerson> placeFaces(LiveNow live, String spotId) => [
      ...?live.friends[spotId],
      ...?live.people[spotId]?.where((p) => !(live.friends[spotId]?.any((f) => f.id == p.id) ?? false)),
    ];

/// "16 Leute da · 2 Freunde" (Belal 13.12.), null wenn niemand da ist.
String? placePeopleText(LiveNow live, String spotId) {
  final friends = live.friends[spotId] ?? const <LoclPerson>[];
  final fr = friends.length;
  final n = math.max(live.count(spotId), placeFaces(live, spotId).length);
  if (n == 0) return null;
  // Belal 13.12.: nicht "1 Person da · 1 Freund". Sind nur Freunde da, Namen.
  if (fr > 0 && n <= fr) {
    return fr == 1
        ? '${friends[0].firstName} ist da'
        : fr == 2
            ? '${friends[0].firstName} und ${friends[1].firstName} sind da'
            : '${friends[0].firstName} und ${fr - 1} Freunde sind da';
  }
  // K12: Gesichter + Zahl statt Satz. Bei wenigen Fremden reichen die Gesichter.
  if (fr == 0) return n < 3 ? '' : '$n da';
  return '${friends[0].firstName} +${n - 1}';
}

/// Halbes Blatt beim Tipp auf einen Pin oder eine Karte der Karte (Entwurf):
/// Andrang, wer da ist, die besten Aktivitäten mit "Bin dabei", dann
/// "Ganze Seite" oder selbst etwas starten.
Future<void> showPlaceSheet(BuildContext context, LoclSpot spot, {required VoidCallback onOpen}) async {
  // Belal 14.12.: Blatt nur, wenn es etwas zu zeigen gibt (Leute, Momente,
  // Aktivitäten, Event). Sonst direkt zur Ortsseite.
  final store = context.store;
  final live = LiveNow(store);
  final now = store.now;
  final has = placeFaces(live, spot.id).isNotEmpty ||
      (live.friends[spot.id]?.isNotEmpty ?? false) ||
      store.moments.any((m) => m.spotId == spot.id && now.difference(m.createdAt).inHours < 24) ||
      store.meetups.any((m) => m.spotId == spot.id && !m.isFull && (m.startsAt == null || m.startsAt!.isAfter(now.subtract(const Duration(hours: 1))))) ||
      store.events.any((e) => e.spotId == spot.id && (e.isLive(now) || (e.isMultiDay && e.runsOn(now)) || (e.start.isAfter(now) && e.start.difference(now).inHours < 12)));
  if (!has) {
    onOpen();
    return;
  }
  return _placeSheet(context, spot, onOpen: onOpen);
}

Future<void> _placeSheet(BuildContext context, LoclSpot spot, {required VoidCallback onOpen}) => showGlassSheet<void>(
      context,
      builder: (c) => PlaceSheet(
          spot: spot,
          onOpen: () {
            Navigator.of(c).pop();
            onOpen();
          }),
    );

class PlaceSheet extends StatelessWidget {
  const PlaceSheet({super.key, required this.spot, required this.onOpen});
  final LoclSpot spot;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final live = LiveNow(store);
    final now = store.now;
    final (_, fg) = placeColors(spot.category);
    final present = live.count(spot.id);
    final crowd = crowdWord(present, growing: live.growing(spot.id));
    final faces = placeFaces(live, spot.id);
    final people = placePeopleText(live, spot.id);
    final friends = live.friends[spot.id] ?? const <LoclPerson>[];
    final moments = [
      for (final m in store.moments)
        if (m.spotId == spot.id && now.difference(m.createdAt).inHours < 24) m
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final events = [
      for (final e in store.events)
        if (e.spotId == spot.id && (e.isLive(now) || (e.isMultiDay && e.runsOn(now)) || (e.start.isAfter(now) && e.start.difference(now).inHours < 12))) e
    ];
    final acts = [
      for (final m in store.feedMeetups)
        if (m.spotId == spot.id && !m.isFull && (m.startsAt == null || m.startsAt!.isAfter(now.subtract(const Duration(hours: 1))))) m
    ]..sort((a, b) => live.rankMeetup(b).compareTo(live.rankMeetup(a)));
    final tag = [
      if (crowd != null) '$crowd ↑' else if (events.isNotEmpty) 'Event · ${events.first.isLive(now) ? 'läuft' : events.first.shortTimeOn(now)}',
      spot.categoryLabel,
    ].join(' · ');
    final rows = <(Color, String, String)>[
      if (friends.isNotEmpty)
        (
          const Color(0xFF3B82C4),
          'Freunde',
          friends.length == 1
              ? '${friends[0].firstName} ist hier'
              : '${friends.take(2).map((p) => p.firstName).join(' und ')}${friends.length > 2 ? ' und ${friends.length - 2} weitere' : ''} sind hier'
        ),
      // Andrang nur, wenn es wirklich voll wird (Personen stehen schon in der Gesichter-Zeile).
      if (crowd != null) (const Color(0xFFF0783C), 'Andrang', crowd),
      for (final e in events.take(1)) (const Color(0xFF111111), 'Event', '★ ${e.title} · ${e.isLive(now) ? 'läuft gerade' : e.timeTextOn(now)}'),
    ];
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tag,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: crowd != null ? const Color(0xFFB4501E) : fg)),
                Text(spot.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.title.copyWith(fontSize: 20)),
              ]),
            ),
            if (present >= 3) ...[
              const SizedBox(width: 10),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(crowd == null ? 'Normal' : '$crowd ↑', style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    width: 90,
                    height: 6,
                    child: LinearProgressIndicator(
                      value: (present / 14).clamp(0.1, 1.0),
                      backgroundColor: const Color(0xFFF0F0F0),
                      color: const Color(0xFFF0783C),
                    ),
                  ),
                ),
              ]),
            ],
          ]),
          if (faces.isNotEmpty && people != null) ...[
            const SizedBox(height: 8),
            Row(children: [
              LoclAvatarStack(avatars: [for (final p in faces.take(5)) personAvatarOf(p, size: 24)], size: 24),
              const SizedBox(width: 8),
              Text(people, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: LoclColors.ink)),
            ]),
          ],
          // Live-Momente als Bildreihe (Entwurf): Tipp öffnet die Story.
          if (moments.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 112,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final (i, m) in moments.take(8).indexed)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Pressable(
                      onTap: () => LoclRoutes.moments(context, [spot.id], start: i),
                      child: Container(
                        width: 80,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: const LinearGradient(
                              colors: [Color(0xFFF5A524), Color(0xFFE8175D), Color(0xFF7B5CFF)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Stack(fit: StackFit.expand, children: [
                            Container(color: placeColors(spot.category).$1),
                            if (m.mediaUrl != null && !m.isVideo) NetImage(m.mediaUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                            Positioned(left: 5, top: 5, child: personAvatarOf(m.author, size: 22, ring: true)),
                            Positioned(
                              left: 5,
                              bottom: 5,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(6)),
                                child: Text(m.agoText(now),
                                    style: LoclType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w700, color: const Color(0xFF111111))),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ],
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final (dot, k, v) in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                  const SizedBox(width: 10),
                  Text(k, style: LoclType.textStrong.copyWith(fontSize: 13)),
                  const SizedBox(width: 10),
                  Expanded(
                      child:
                          Text(v, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.text.copyWith(fontSize: 13, color: const Color(0xFF444444)))),
                  // Event antippbar: öffnet die Veranstaltung (Belal 13.12.).
                  if (k == 'Event' && events.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        Navigator.of(context).pop();
                        LoclRoutes.event(context, events.first);
                      },
                      child: Icon(Icons.chevron_right_rounded, size: 20, color: LoclColors.ink),
                    ),
                ]),
              ),
          ],
          const SizedBox(height: 8),
          // Belal 14.12.: keine Ideen-Chips mehr, nur Aktivitäten, wenn welche da sind.
          if (acts.isNotEmpty) ...[
            for (final m in acts.take(3)) _ActRow(m: m),
            if (acts.length > 1)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: onOpen,
                  style:
                      TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 2), minimumSize: const Size(0, 32), foregroundColor: LoclColors.ink),
                  child: Text('Alle ${acts.length} Aktivitäten', style: LoclType.textStrong.copyWith(fontSize: 13, decoration: TextDecoration.underline)),
                ),
              ),
          ],
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: SizedBox(
                height: 44,
                child: FilledButton(
                  // Ist das Event der Grund für den Pin (keine Freunde, kein
                  // Andrang, keine Aktivität), zeigt "Details" die Veranstaltung.
                  onPressed: events.isNotEmpty && acts.isEmpty && friends.isEmpty && crowd == null
                      ? () {
                          Navigator.of(context).pop();
                          LoclRoutes.event(context, events.first);
                        }
                      : onOpen,
                  style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF111111),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  child: Text(events.isNotEmpty && acts.isEmpty && friends.isEmpty && crowd == null ? 'Event ansehen' : 'Details',
                      style: LoclType.textStrong.copyWith(fontSize: 14, color: Colors.white)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            StartPlusButton(spot: spot, size: 44),
          ]),
        ]),
      ),
    );
  }
}

/// Eine Aktivität im Orts-Blatt: Titel, Zeit/Plätze, "Bin dabei".
class _ActRow extends StatelessWidget {
  const _ActRow({required this.m});
  final LoclMeetup m;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final mine = m.host.id == store.userId;
    final joined = store.joinedMeetup(m);
    final left = m.spotsLeft;
    final meta = [
      meetupWhen(m, store.now),
      if (m.joiners.isNotEmpty) '${m.joiners.length} dabei',
      if (left != null) left == 1 ? 'noch 1 Platz' : 'noch $left Plätze',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: LoclColors.activitySoft,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => showMeetup(context, m),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(meetupText(context, m),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 13, color: LoclColors.activity)),
                  Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 11, color: const Color(0xFF444444))),
                ]),
              ),
              const SizedBox(width: 8),
              if (!mine)
                Pressable(
                  onTap: () => toggleJoinMeetup(context, m, joined),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: joined ? const Color(0xFF111111) : Colors.white, borderRadius: BorderRadius.circular(13)),
                    child: joinPop(joined, Text(joinLabel(context, m, joined),
                        style: LoclType.textStrong.copyWith(fontSize: 12, color: joined ? Colors.white : const Color(0xFF111111)))),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Ruhige Andrang-Wörter (Belal: ehrlich, nur ab Schwelle).
/// "Wird voll" nur, wenn gerade wirklich Leute dazukommen (Belal 13.12.).
/// Ticker (Belal 14.12.): je Ort ein Emoji und 2–3 Wörter, was man da macht.
String tickerVibe(String category, int hour) => switch (category) {
      'cafe' => hour < 11 ? '☕ beim Frühstück' : '☕ auf einen Kaffee',
      'food' => hour < 15 ? '🍝 beim Mittagessen' : '🍜 beim Essen',
      'bar' => '🍻 auf ein Bier',
      'nightlife' => '🪩 am Feiern',
      'outdoor' => hour >= 17 ? '🌇 draußen chillen' : '🌳 draußen unterwegs',
      'culture' => '🎨 schaut sich was an',
      'sport' => '💪 beim Sport',
      'shopping' => '🛍️ am Bummeln',
      _ => '📍 unterwegs',
    };

/// Emoji zu einer Aktivität (Stichwörter, sonst 🙌).
String activityEmoji(String what) {
  final w = what.toLowerCase();
  const map = {
    'kaffee': '☕', 'brunch': '🥐', 'frühstück': '🥐', 'essen': '🍜', 'pizza': '🍕', 'ramen': '🍜', 'sushi': '🍣',
    'bier': '🍻', 'drink': '🍸', 'wein': '🍷', 'bar': '🍸', 'party': '🪩', 'techno': '🪩', 'feiern': '🪩', 'tanzen': '💃',
    'laufen': '🏃', 'joggen': '🏃', 'lauf': '🏃', 'radl': '🚲', 'rad': '🚲', 'wandern': '🥾', 'spazier': '🚶',
    'boulder': '🧗', 'klettern': '🧗', 'yoga': '🧘', 'tennis': '🎾', 'padel': '🎾', 'fußball': '⚽', 'kicken': '⚽',
    'volleyball': '🏐', 'basketball': '🏀', 'schwimm': '🏊', 'surf': '🏄', 'sauna': '🧖', 'fitness': '💪', 'gym': '💪',
    'spiel': '🎲', 'karten': '🃏', 'quiz': '🧠', 'kino': '🎬', 'film': '🎬', 'konzert': '🎶', 'musik': '🎶',
    'museum': '🖼️', 'ausstellung': '🖼️', 'theater': '🎭', 'comedy': '😂', 'flohmarkt': '🛍️', 'shopping': '🛍️',
    'picknick': '🧺', 'grillen': '🔥', 'see': '🌊', 'baden': '🌊', 'foto': '📸', 'lesen': '📚', 'lernen': '📚', 'kochen': '🍳',
  };
  for (final e in map.entries) {
    if (w.contains(e.key)) return e.value;
  }
  return '🙌';
}

String? crowdWord(int present, {bool growing = false}) => present >= 12
    ? 'Richtig voll'
    : present >= 6 && growing
        ? 'Wird voll'
        : null;

/// Das eine pinke Plus (überall gleich, Belal 14.12.): öffnet ein kleines
/// Menü mit den zwei Wegen, etwas draus zu machen:
/// - "Aktivität starten" (Plus): offen, Leute in der Nähe machen mit.
/// - "Freunde fragen" (Einladen-Symbol): direkt und privat an Freunde.
class StartPlusButton extends StatelessWidget {
  const StartPlusButton({super.key, this.spot, this.event, this.size = 40, this.soft = false});
  final LoclSpot? spot;
  final LoclEvent? event;
  final double size;

  /// Leise Variante für Listen mit vielen Zeilen (Belal 13.12.: ruhiger).
  final bool soft;

  @override
  Widget build(BuildContext context) => Builder(
        builder: (b) => Semantics(
          button: true,
          label: 'Aktivität starten oder Freunde fragen',
          excludeSemantics: true,
          child: Pressable(
            onTap: () => planHere(b, spot: spot, event: event),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: soft ? LoclColors.blush : LoclColors.pink,
                shape: BoxShape.circle,
                boxShadow: soft ? null : [BoxShadow(color: LoclColors.pink.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))],
              ),
              child: Icon(Icons.add_rounded, color: soft ? LoclColors.pink : Colors.white, size: size * 0.55),
            ),
          ),
        ),
      );
}

/// Feste Symbole und Begriffe für die zwei Wege (überall gleich).
const startActivityIcon = Icons.add_rounded;
const askFriendsIcon = DaleIcons.invite;
const startActivityLabel = 'Aktivität starten';
const askFriendsLabel = 'Freunde fragen';

/// Menü am Plus: [anchor] ist der Knopf. Ohne Ort gibt es nur "Aktivität starten".
Future<void> planHere(BuildContext anchor, {LoclSpot? spot, LoclEvent? event}) async {
  HapticFeedback.selectionClick();
  final s = spot ?? (event == null ? null : anchor.store.spot(event.spotId));
  if (s == null) {
    await startMeetupAnywhere(anchor);
    return;
  }
  final pick = await showGlassMenu<String>(anchor, const [
    GlassMenuItem('start', startActivityIcon, '$startActivityLabel · für alle'),
    GlassMenuItem('ask', askFriendsIcon, '$askFriendsLabel · nur Freunde'),
  ], width: 260);
  if (pick == null || !anchor.mounted) return;
  if (pick == 'start') {
    await startMeetup(anchor, s, event: event);
  } else {
    await inviteFriends(anchor, s, what: event?.title, at: event?.start);
  }
}

/// Shirt-Farben der Figur (profiles.figure 0–7).
const figureColors = [
  Color(0xFF111111),
  Color(0xFFC8466E),
  Color(0xFF3A7BD5),
  Color(0xFF2F9E6B),
  Color(0xFFF0783C),
  Color(0xFF7B5CD6),
  Color(0xFFE0B020),
  Color(0xFF5E6B7A),
];

Color figureColor(int i) => figureColors[i.clamp(0, figureColors.length - 1)];

/// Gezeichnete Figur (Belal 13.12., einfach): Shirt in der gewählten Farbe,
/// Kopf = Profilbild. Auf der Karte für Freunde und "Du".
class PersonFigure extends StatelessWidget {
  const PersonFigure({super.key, required this.person, this.size = 44, this.figure, this.label});
  final LoclPerson person;
  final double size;

  /// Überschreibt die Figur der Person (Vorschau in der Auswahl).
  final int? figure;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final head = size * 0.55;
    return SizedBox(
      width: size,
      height: size * 1.15,
      child: Stack(alignment: Alignment.topCenter, children: [
        Positioned(
          bottom: 0,
          child: CustomPaint(size: Size(size * 0.9, size * 0.62), painter: FigureBodyPainter(figureColor(figure ?? person.figure))),
        ),
        Positioned(
          top: 0,
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: personAvatarOf(person, size: head),
          ),
        ),
      ]),
    );
  }
}

/// Körper der Figur: runder Oberkörper mit weißem Rand.
class FigureBodyPainter extends CustomPainter {
  FigureBodyPainter(this.color);
  final Color color;

  static Path body(Size s) {
    final w = s.width, h = s.height;
    return Path()
      ..moveTo(0, h)
      ..cubicTo(0, h * 0.25, w * 0.2, 0, w / 2, 0)
      ..cubicTo(w * 0.8, 0, w, h * 0.25, w, h)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = body(size);
    canvas.drawPath(p, Paint()..color = color);
    canvas.drawPath(
        p,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(covariant FigureBodyPainter old) => old.color != color;
}

/// Aktivität auf Orts- und Gruppen-Seite: farbige Karte, Text, Zeit/Plätze, "Bin dabei".
class ActivityJoinCard extends StatelessWidget {
  const ActivityJoinCard({super.key, required this.m});
  final LoclMeetup m;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final joined = store.joinedMeetup(m);
    final mine = m.host.id == store.userId;
    final left = m.spotsLeft;
    final fr = [m.host, ...m.joiners].where((p) => store.following.contains(p.id)).map((p) => p.firstName).toList();
    final meta = [
      meetupWhen(m, store.now),
      if (fr.isNotEmpty) '${fr.first} dabei' else if (m.joiners.isNotEmpty) '${m.joiners.length} dabei',
      if (left != null) left == 1 ? 'noch 1 Platz' : 'noch $left Plätze',
    ].join(' · ');
    // Belal 14.12.: weiß mit Rand, Farbe nur im Symbol.
    return Material(
      color: LoclColors.pureWhite,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: LoclColors.line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => showMeetup(context, m),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: activityColor(m.activity), borderRadius: BorderRadius.circular(12)),
              child: Icon(activityIcon(m.activity ?? ''), size: 20, color: const Color(0xB3111111)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(meetupText(context, m),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: LoclType.textStrong.copyWith(fontSize: 16, height: 1.25, color: const Color(0xFF111111))),
                const SizedBox(height: 4),
                Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12, color: const Color(0xFF444444))),
              ]),
            ),
            const SizedBox(width: 10),
            if (!mine)
              Pressable(
                onTap: () => toggleJoinMeetup(context, m, joined),
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: joined ? const Color(0xFF111111) : LoclColors.cream, borderRadius: BorderRadius.circular(18)),
                  child: joinPop(joined, Text(joinLabel(context, m, joined),
                      style: LoclType.textStrong.copyWith(fontSize: 13, color: joined ? Colors.white : const Color(0xFF111111)))),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Thema einer Gruppe als Pin-Kategorie (Farbe + Symbol wie bei Orten).
String groupTheme(LoclGroup g) {
  final text = '${g.category ?? ''} ${g.name} ${g.about ?? ''}'.toLowerCase();
  bool any(List<String> ks) => ks.any(text.contains);
  if (g.category == 'Sport' ||
      any(['lauf', 'run', 'sport', 'yoga', 'fußball', 'fussball', 'rad', 'bike', 'klettern', 'bouldern', 'fitness', 'tennis', 'schwimm', 'volley']))
    return 'sport';
  if (g.category == 'Draußen' || any(['park', 'see', 'isar', 'wandern', 'natur', 'draußen', 'picknick', 'berg'])) return 'outdoor';
  if (g.category == 'Ausgehen' || any(['bar', 'party', 'club', 'feier', 'afterwork', 'nacht', 'techno', 'tanz'])) return 'bar';
  if (g.category == 'Essen & Trinken' || any(['kaffee', 'coffee', 'brunch', 'essen', 'food', 'wein', 'bier', 'koch', 'dinner', 'frühstück'])) return 'cafe';
  if (g.category == 'Kultur' || any(['kunst', 'museum', 'kino', 'film', 'musik', 'konzert', 'theater', 'lesen', 'buch', 'foto', 'jazz'])) return 'culture';
  return 'other';
}

import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../data/levels.dart';
import '../routes.dart';
import 'common.dart';

LoclAvatar personAvatarOf(LoclPerson p, {double size = 36, bool ring = false}) => LoclAvatar(
      initials: p.initials, imageUrl: p.avatarUrl, background: p.color, size: size, storyRing: ring,
    );

/// Spot-Karte im seitlichen Karussell.
class SpotCard extends StatelessWidget {
  const SpotCard({super.key, required this.spot, this.width = 200, this.note});
  final LoclSpot spot;
  final double width;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final moments = store.momentsBySpot[spot.id] ?? const <LoclMoment>[];
    final photo = moments.where((m) => !m.isVideo && m.mediaUrl != null).map((m) => m.mediaUrl).firstOrNull;
    final live = store.live[spot.id] ?? 0;
    // Grund, warum der Spot hier auftaucht
    final reason = note ??
        (moments.isNotEmpty
            ? '${moments.first.author.firstName} ist gerade hier'
            : live > 0
                ? (live == 1 ? '1 Person gerade hier' : '$live gerade hier')
                : null);
    return LoclSpotCard(
      name: spot.name,
      meta: spot.meta,
      mood: spot.mood,
      moodWord: spot.moodWord,
      imageUrl: photo ?? store.coverFor(spot),
      width: width,
      friendText: reason,
      liveDot: moments.isNotEmpty || live > 0,
      onTap: () => LoclRoutes.spot(context, spot),
    );
  }
}

/// Seitliches Karussell, scrollt nur nach links und rechts.
class SpotCarousel extends StatelessWidget {
  const SpotCarousel({super.key, required this.spots, this.height = 196, this.padding = const EdgeInsets.symmetric(horizontal: 16)});
  final List<LoclSpot> spots;
  final double height;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: padding,
          clipBehavior: Clip.none,
          itemCount: spots.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => SpotCard(spot: spots[i]),
        ),
      );
}

/// Großer Moment im Home-Feed.
class MomentCard extends StatelessWidget {
  const MomentCard({super.key, required this.moment, required this.spot, required this.count, required this.now, this.onTap});
  final LoclMoment moment;
  final LoclSpot spot;
  final int count;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = moment.mediaUrl != null ? LoclColors.white : LoclColors.ink;
    return Semantics(
      button: true,
      label: 'Moment bei ${spot.name} von ${moment.author.firstName}',
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: SizedBox(
            height: 320,
            child: Stack(fit: StackFit.expand, children: [
              SpotFallback(spot),
              if (moment.mediaUrl != null && !moment.isVideo)
                NetImage(moment.mediaUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
              else
                _BigWord(word: moment.isVideo ? 'Video' : spot.moodWord, color: LoclColors.ink),
              if (moment.mediaUrl != null)
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x00111111), Color(0xB3111111)]),
                  ),
                ),
              Positioned(
                left: 14, top: 14,
                child: Row(children: [
                  _Pill(dot: true, text: 'Vor Ort gepostet'),
                  const SizedBox(width: 6),
                  _Pill(text: moment.agoText(now), dark: true),
                ]),
              ),
              Positioned(
                left: 16, right: 16, bottom: 16,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text([spot.meta, if (count > 1) plural(count, 'Moment', 'Momente')].join(' · '),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: LoclType.meta.copyWith(color: fg, fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(spot.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: LoclType.title.copyWith(fontSize: 30, color: fg)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.fromLTRB(7, 7, 12, 7),
                    decoration: BoxDecoration(color: LoclColors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(16)),
                    child: Row(children: [
                      personAvatarOf(moment.author, size: 28),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          moment.caption == null ? '${moment.author.firstName} war gerade hier' : '${moment.author.firstName}: „${moment.caption}“',
                          maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: LoclType.meta.copyWith(color: LoclColors.ink, fontSize: 13),
                        ),
                      ),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _BigWord extends StatelessWidget {
  const _BigWord({required this.word, required this.color});
  final String word;
  final Color color;
  @override
  Widget build(BuildContext context) => ClipRect(
        child: OverflowBox(
          maxWidth: double.infinity,
          alignment: const Alignment(-1.2, -0.5),
          child: Transform.rotate(
            angle: -0.14,
            child: ExcludeSemantics(
              child: Text(word, style: LoclType.title.copyWith(fontSize: 110, letterSpacing: -5, color: color.withValues(alpha: 0.22))),
            ),
          ),
        ),
      );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, this.dot = false, this.dark = false});
  final String text;
  final bool dot;
  final bool dark;
  @override
  Widget build(BuildContext context) => Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: dark ? LoclColors.ink.withValues(alpha: 0.35) : LoclColors.white.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (dot) ...[
            Container(width: 8, height: 8, decoration: const BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle)),
            const SizedBox(width: 6),
          ],
          Text(text, style: LoclType.meta.copyWith(color: dark ? LoclColors.white : LoclColors.ink, fontWeight: FontWeight.w800)),
        ]),
      );
}

/// Mehrtägige Events (Markt, Wiesn) zeigen den heutigen Tag, solange sie laufen.
bool _runsToday(LoclEvent e) => e.isMultiDay && e.runsOn(DateTime.now());
DateTime _badgeDay(LoclEvent e) => _runsToday(e) ? DateTime.now() : e.start;

/// Datumskachel für Events.
class DateTile extends StatelessWidget {
  const DateTile({super.key, required this.event, this.color = LoclColors.violet, this.size = 56});
  final LoclEvent event;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size, height: size * 1.1,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(18)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(_runsToday(event) ? 'HEUTE' : event.dayShort, style: LoclType.meta.copyWith(color: LoclColors.onColor(color), fontWeight: FontWeight.w800)),
          Text('${_badgeDay(event).day}', style: LoclType.heading.copyWith(color: LoclColors.onColor(color), height: 1)),
        ]),
      );
}

/// Event-Zeile mit Spot, Uhrzeit, Zusagen und „live“-Hinweis.
class EventCard extends StatelessWidget {
  const EventCard({super.key, required this.event, this.spot, this.live = false, this.liveMoments = 0, this.going = false});
  final LoclEvent event;
  final LoclSpot? spot;
  final bool live;
  final int liveMoments;
  final bool going;

  @override
  Widget build(BuildContext context) {
    final color = spot?.mood.color ?? LoclColors.violet;
    final store = context.store;
    // Ohne eigenes Eventbild: kleines Foto vom Ort (Belal 13.12., ab 15.12.
    // für alle Events, nicht nur offizielle). Gesammelt, je Ort einmal.
    final cover = spot != null ? store.coverFor(spot!) : null;
    if (event.imageUrl == null && spot != null && cover == null) store.wantCover(spot!);
    final img = event.imageUrl ?? cover;
    final day = _badgeDay(event);
    return SoftCard(
      padding: const EdgeInsets.all(12),
      onTap: () => LoclRoutes.event(context, event),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (img != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(children: [
              NetImage(img, width: 64, height: 72, fit: BoxFit.cover),
              Positioned(
                left: 4, bottom: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(8)),
                  child: Text(_runsToday(event) ? 'Heute' : '${event.dayShort} ${day.day}.', style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800, fontSize: 11)),
                ),
              ),
            ]),
          )
        else
          DateTile(event: event, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(event.title, style: LoclType.card.copyWith(fontSize: 17)),
            const SizedBox(height: 4),
            Text([event.timeTextOn(store.now), if (spot != null) spot!.name, if (spot?.distanceText.isNotEmpty == true) spot!.distanceText, if (event.groupName != null) event.groupName!].join(' · '),
                style: LoclType.meta, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (event.isOfficial) ...[
              const SizedBox(height: 4),
              Text([if (event.categoryLabel != null) event.categoryLabel!, if (event.priceText != null) event.priceText!, if (event.sellsTickets) 'Tickets bei ${event.sourceLabel}'].join(' · '),
                  style: LoclType.meta.copyWith(color: LoclColors.violet, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
            const SizedBox(height: 6),
            Row(children: [
              Icon(going ? Icons.check_circle_rounded : DaleIcons.friends, size: 16, color: going ? LoclColors.mint : LoclColors.ink),
              const SizedBox(width: 6),
              Text(going ? 'Du bist dabei · ${event.going} gesamt' : '${event.going} dabei',
                  style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700)),
            ]),
            if (live) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFFFFE3EC), borderRadius: BorderRadius.circular(999)),
                child: Text(liveMoments > 0 ? 'Läuft gerade · ${plural(liveMoments, 'Moment', 'Momente')}' : 'Läuft gerade',
                    style: LoclType.meta.copyWith(color: LoclColors.pink, fontWeight: FontWeight.w800)),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

/// Gruppenzeile mit optionalem Knopf rechts.
class GroupRow extends StatelessWidget {
  const GroupRow({super.key, required this.group, this.trailing, this.subtitle});
  final LoclGroup group;
  final Widget? trailing;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => SoftCard(
        padding: const EdgeInsets.all(10),
        onTap: () => LoclRoutes.group(context, group),
        child: Row(children: [
          Container(
            width: 52, height: 52,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: group.color, borderRadius: BorderRadius.circular(18)),
            alignment: Alignment.center,
            child: group.coverUrl != null
                ? NetImage(group.coverUrl!, width: 52, height: 52, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Text(group.name.characters.first.toUpperCase(), style: LoclType.heading.copyWith(color: LoclColors.onColor(group.color))))
                : Text(group.name.characters.first.toUpperCase(), style: LoclType.heading.copyWith(color: LoclColors.onColor(group.color))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(group.name, style: LoclType.card.copyWith(fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(subtitle ?? '${groupSizeText(group.memberCount)}${group.about == null ? '' : ' · ${group.about}'}',
                  style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Gruppen-Karte im gleichen Stil wie Aktivitäts- und Event-Karten:
/// Kopf mit Titelbild und Kicker "GRUPPE", darunter Text, Mitglieder, Knopf.
class GroupCard extends StatelessWidget {
  const GroupCard({super.key, required this.group, this.subtitle, this.action});
  final LoclGroup group;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final g = group;
    final kicker = ['Gruppe', if (g.category != null) g.category!, if (g.womenOnly) 'Nur für Frauen'].join(' · ');
    // K15: statt Beschreibung nur ein Signal: offene Aktivitäten.
    final open = context.store.meetupsForGroup(g).where((m) => !m.isFull).length;
    return SoftCard(
      padding: EdgeInsets.zero,
      onTap: () => LoclRoutes.group(context, g),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          height: 96,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            gradient: LinearGradient(
              begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color.lerp(g.color, const Color(0xFF1C1C1E), 0.35)!, const Color(0xFF1C1C1E)],
            ),
          ),
          child: Stack(fit: StackFit.expand, children: [
            if (g.coverUrl != null) NetImage(g.coverUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x11000000), Color(0xAA000000)]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
                Text(kicker, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: LoclColors.pureWhite.withValues(alpha: 0.85))),
                Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: LoclType.heading.copyWith(fontSize: 18, color: LoclColors.pureWhite)),
              ]),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(subtitle ?? groupSizeText(g.memberCount), maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta)),
              if (open > 0) ...[
                Container(width: 7, height: 7, decoration: const BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle)),
                const SizedBox(width: 4),
                Text('$open offen', style: LoclType.meta.copyWith(fontWeight: FontWeight.w700, color: LoclColors.ink)),
                const SizedBox(width: 8),
              ],
              if (action != null) action!,
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// Kachel für eine Liste.
class ListCard extends StatelessWidget {
  const ListCard({super.key, required this.list, this.mine = false, this.height = 150});
  final LoclList list;
  final bool mine;
  final double height;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    // Gespeicherte Liste mit neuen Orten (letzte 7 Tage): wie bei Playlists zeigen.
    final fresh = !mine && store.followsList(list.id) ? list.newSpots(store.now) : 0;
    return LoclListCover(
        imageUrl: list.coverUrl ?? listCoverOf(context, list.spotIds),
        title: list.title,
        subtitle: [
          if (fresh > 0) '$fresh neu',
          plural(list.spotIds.length, 'Spot', 'Spots'),
          mine ? 'von dir' : list.owner.displayName,
        ].join(' · '),
        color: list.color,
        owner: personAvatarOf(list.owner, size: 28),
        height: height,
        onTap: () => LoclRoutes.list(context, list),
      );
  }
}

/// Titelbild einer Liste: das erste Spot-Foto, das schon geladen ist.
String? listCoverOf(BuildContext context, List<String> spotIds) {
  final store = context.store;
  for (final id in spotIds.take(4)) {
    final s = store.spot(id);
    final c = s == null ? null : store.coverFor(s);
    if (c != null) return c;
  }
  return null;
}

/// Kopfzeile eines Tabs mit Titel und Knöpfen rechts.
class TabHeader extends StatelessWidget {
  const TabHeader({super.key, required this.title, this.actions = const [], this.leading});
  final String title;
  final List<Widget> actions;

  /// Z. B. ein Zurück-Knopf, wenn die Seite nicht mehr als Tab, sondern
  /// geöffnet angezeigt wird.
  final Widget? leading;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(leading == null ? 20 : 12, 8, 16, 8),
        child: Row(children: [
          if (leading != null) Padding(padding: const EdgeInsets.only(right: 10), child: leading),
          // Mit Zurück-Knopf ist weniger Platz: kleinere Schrift, und nie
          // mitten im Wort umbrechen (Belal 15.12.: "Empfehlung-en").
          Expanded(
            child: Semantics(
              header: true,
              child: WordSafeText(title, style: LoclType.title.copyWith(fontSize: leading == null ? 38 : 30), minFontSize: 20, maxLines: 3),
            ),
          ),
          for (final a in actions) Padding(padding: const EdgeInsets.only(left: 8), child: a),
        ]),
      );
}


/// Text, der nie mitten im Wort umbricht: Die Schrift wird so weit
/// verkleinert (bis [minFontSize]), dass das längste Wort in eine Zeile
/// passt und der Text höchstens [maxLines] Zeilen braucht.
class WordSafeText extends StatelessWidget {
  const WordSafeText(this.text, {super.key, required this.style, this.minFontSize = 12, this.maxLines = 3});
  final String text;
  final TextStyle style;
  final double minFontSize;
  final int maxLines;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final scaler = MediaQuery.textScalerOf(context);
        final dir = Directionality.of(context);
        final words = text.split(RegExp(r'\s+'));
        bool fits(double size) {
          final st = style.copyWith(fontSize: size);
          for (final w in words) {
            final tp = TextPainter(text: TextSpan(text: w, style: st), textDirection: dir, textScaler: scaler, maxLines: 1)..layout();
            if (tp.width > c.maxWidth) return false;
          }
          final all = TextPainter(text: TextSpan(text: text, style: st), textDirection: dir, textScaler: scaler, maxLines: maxLines)..layout(maxWidth: c.maxWidth);
          return !all.didExceedMaxLines;
        }

        var size = style.fontSize ?? 20;
        while (size > minFontSize && !fits(size)) {
          size -= 1;
        }
        return Text(text, maxLines: maxLines, overflow: TextOverflow.ellipsis, style: style.copyWith(fontSize: size));
      });
}

/// Level-Abzeichen neben dem Namen (Belal 14.12.): jeder hat eins ab
/// Level 1, statt eines Hakens. [compact] zeigt nur die Zahl.
class LevelBadge extends StatelessWidget {
  const LevelBadge({super.key, required this.person, this.compact = false});
  final LoclPerson person;
  final bool compact;

  static Color colorFor(int level) => switch (level) {
        <= 2 => LoclColors.mint,
        <= 4 => LoclColors.sky,
        <= 6 => LoclColors.violet,
        <= 8 => LoclColors.hotPink,
        _ => LoclColors.pink,
      };

  @override
  Widget build(BuildContext context) {
    final stats = context.store.statsOf(person.id);
    final level = stats.level;
    final c = colorFor(level);
    final dot = Container(
      width: compact ? 16 : 18,
      height: compact ? 16 : 18,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: level >= 9 ? null : c,
        gradient: level >= 9 ? LoclColors.gradient : null,
      ),
      child: Text('$level', style: LoclType.meta.copyWith(fontSize: compact ? 9.5 : 10.5, fontWeight: FontWeight.w900, color: Colors.white, height: 1)),
    );
    return Semantics(
      label: 'Level $level, ${levelName(level)}',
      button: true,
      child: GestureDetector(
        onTap: () => showLevelSheet(context, person, stats),
        child: Padding(
          padding: const EdgeInsets.only(left: 6),
          child: compact
              ? dot
              : Container(
                  padding: const EdgeInsets.fromLTRB(2, 2, 8, 2),
                  decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    dot,
                    const SizedBox(width: 5),
                    Text(levelName(level), style: LoclType.meta.copyWith(fontSize: 11.5, fontWeight: FontWeight.w800, color: LoclColors.ink)),
                  ]),
                ),
        ),
      ),
    );
  }
}

/// Erklärt das Level: was zählt und wie weit es bis zum nächsten ist.
Future<void> showLevelSheet(BuildContext context, LoclPerson person, ProfileStats stats) {
  final mine = person.id == context.store.userId;
  final level = stats.level;
  final next = pointsToNext(stats.points);
  return showGlassSheet<void>(
    context,
    scrollControlled: false,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Level $level · ${levelName(level)}', style: LoclType.heading.copyWith(fontSize: 22)),
          const SizedBox(height: 6),
          Text(
            mine
                ? (next == null ? 'Höchstes Level. Respekt.' : 'Noch $next Punkte bis ${levelName(level + 1)}.')
                : '${person.firstName} ist mit dale unterwegs.',
            style: LoclType.text.copyWith(color: LoclColors.grey),
          ),
          if (mine && next != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: ((stats.points - levelSteps[level - 1]) / (levelSteps[level] - levelSteps[level - 1])).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: LoclColors.lilac,
                color: LevelBadge.colorFor(level),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text('So steigt man auf', style: LoclType.textStrong),
          const SizedBox(height: 6),
          Text('Bei einer Aktivität dabei sein: 3 Punkte\nEinen Moment posten: 2 Punkte\nEinen Spot besuchen: 1 Punkt',
              style: LoclType.text.copyWith(height: 1.5)),
        ]),
      ),
    ),
  );
}

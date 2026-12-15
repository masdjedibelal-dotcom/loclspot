import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/live_now.dart' show hm;
import '../data/models.dart';
import '../data/quiet_picks.dart';
import '../routes.dart';
import 'cards.dart';
import 'common.dart';
import 'home_parts.dart';
import 'meetup_card.dart';
import 'spot_map.dart' show categoryIcon;

/// Bausteine für Home bei wenig Leben (Belal 14.12. abends). Leere Bereiche
/// bleiben an ihrem Platz, wirken aber dezenter und füllen sich mit dem,
/// was man gerade machen kann.

/// "Offen bis 23:00" aus Googles Zeiten, sonst null (Faustregel zeigen wir nicht).
String? openUntilText(LoclSpot s, DateTime now) {
  final c = s.info?.closesAt?.toLocal();
  if (c != null && c.isAfter(now)) return 'Offen bis ${hm(c)}';
  if ((openMinutesLeft(s, now) ?? 0) >= 1440 && s.info?.hoursKnown == true) return 'Rund um die Uhr offen';
  return null;
}

/// Momente-Reihe, wenn niemand gepostet hat: klein und ruhig. Vorne die
/// Posten-Kachel (oder eigene Momente), daneben offene Top Spots mit "Sei der
/// Erste hier". Ein Tipp öffnet den Spot.
class QuietMomentsRow extends StatelessWidget {
  const QuietMomentsRow({super.key, required this.lead, required this.spots});

  /// Erste Kachel ("Posten" oder "Dein Moment"), schon in kompakter Größe.
  final Widget lead;
  final List<LoclSpot> spots;

  static const w = 78.0, h = 112.0;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final missing = spots.where((s) => store.coverFor(s) == null).toList();
    if (missing.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => store.ensureCovers(missing));
    return SizedBox(
      height: h + 8,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
        children: [
          lead,
          for (final s in spots) Padding(padding: const EdgeInsets.only(left: 8), child: _FirstHereTile(spot: s)),
        ],
      ),
    );
  }
}

/// Kompakte "Posten"-Kachel (gestrichelt, kleiner Kamera-Knopf).
class QuietPostTile extends StatelessWidget {
  const QuietPostTile({super.key, required this.onTap, required this.painter});
  final VoidCallback onTap;
  final CustomPainter painter;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Moment posten',
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: CustomPaint(
            painter: painter,
            child: SizedBox(
              width: QuietMomentsRow.w,
              height: QuietMomentsRow.h,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: LoclColors.ink, shape: BoxShape.circle),
                  child: Icon(Icons.photo_camera_rounded, size: 18, color: LoclColors.white),
                ),
                const SizedBox(height: 6),
                Text('Posten', style: LoclType.meta.copyWith(fontSize: 12, color: LoclColors.ink, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ),
      );
}

class _FirstHereTile extends StatelessWidget {
  const _FirstHereTile({required this.spot});
  final LoclSpot spot;

  @override
  Widget build(BuildContext context) {
    final img = context.store.coverFor(spot);
    final (bg, fg) = placeColors(spot.category);
    return Semantics(
      button: true,
      label: '${spot.name}. Sei der Erste hier',
      excludeSemantics: true,
      child: Pressable(
        onTap: () => LoclRoutes.spot(context, spot),
        child: SizedBox(
          width: QuietMomentsRow.w,
          height: QuietMomentsRow.h,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(fit: StackFit.expand, children: [
              Container(color: bg, alignment: Alignment.center, child: DaleIcon(categoryIcon(spot.category), color: fg, size: 28)),
              // Dezent: kein Ring, Foto leicht gedämpft.
              if (img != null) Opacity(opacity: 0.85, child: NetImage(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xB0000000)], stops: [0.35, 1]),
                ),
              ),
              Positioned(
                left: 7,
                right: 6,
                bottom: 7,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(spot.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 11.5, height: 1.15, color: Colors.white)),
                  const SizedBox(height: 2),
                  Text('Sei der Erste hier',
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 10, color: Colors.white.withValues(alpha: 0.85))),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// "Plan mir den Tag" im ruhigen Home. Belal 14.12.: kleiner als die große
/// schwarze Karte. Belal 15.12. (Build 76): die helle Zeile ging unter, jetzt
/// eine farbige Karte im dale-Verlauf: Titel + Satz + Pfeil (ganzer Kopf
/// tippbar), darunter die drei Stimmungen als helle Chips.
class PlanDayStrip extends StatelessWidget {
  const PlanDayStrip({super.key});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LoclColors.gradient,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [BoxShadow(color: LoclColors.pink.withValues(alpha: 0.28), blurRadius: 18, offset: const Offset(0, 6))],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(
              button: true,
              label: 'Plan mir den Tag. Kein Plan? dale baut dir einen.',
              excludeSemantics: true,
              child: Pressable(
                onTap: () => LoclRoutes.trip(context),
                child: Row(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), shape: BoxShape.circle),
                    child: const Icon(Icons.auto_awesome_rounded, size: 21, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Plan mir den Tag', style: LoclType.heading.copyWith(fontSize: 19, height: 1.1, color: Colors.white)),
                      const SizedBox(height: 3),
                      Text('Kein Plan? dale baut dir einen.',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: LoclType.meta.copyWith(fontSize: 13, height: 1.2, color: Colors.white.withValues(alpha: 0.92))),
                    ]),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: const Icon(Icons.arrow_forward_rounded, size: 19, color: LoclColors.pink),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(children: [
                for (final (label, prompt) in PlanDayCard.moods)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Semantics(
                      button: true,
                      label: 'Plan: $label',
                      excludeSemantics: true,
                      child: Pressable(
                        onTap: () => LoclRoutes.trip(context, prompt: prompt),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 34),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.white.withValues(alpha: 0.45))),
                          child: Text(label, style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      );
}

/// Statt "Noch keine Aktivität": bis zu 3 fertige Ideen. Ein Tipp öffnet
/// "Aktivität starten", vorausgefüllt mit Ort (und Event).
class ActivityIdeas extends StatelessWidget {
  const ActivityIdeas({super.key, required this.ideas});
  final List<ActivityIdea> ideas;

  @override
  Widget build(BuildContext context) {
    final now = context.store.now;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
        child: Text('Noch keine in deiner Nähe. Wie wär’s mit:', style: LoclType.meta.copyWith(fontSize: 13)),
      ),
      for (final i in ideas)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Semantics(
            button: true,
            label: '${i.title}. Aktivität starten',
            excludeSemantics: true,
            child: Pressable(
              onTap: () => i.event != null
                  ? startMeetup(context, i.spot, event: i.event)
                  : startMeetup(context, i.spot, activity: i.activity, note: i.title.split(' · ').first),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                decoration: BoxDecoration(color: LoclColors.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: LoclColors.line)),
                child: Row(children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: LoclColors.activity.withValues(alpha: 0.12), shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: DaleIcon(i.event != null ? DaleIcons.event : categoryIcon(i.spot.category), size: 18, color: LoclColors.activity),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 14)),
                      Text(
                        [
                          if (i.event == null) if (openUntilText(i.spot, now) case final t?) t,
                          if (i.spot.distanceText.isNotEmpty) i.spot.distanceText,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LoclType.meta.copyWith(fontSize: 12),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(color: LoclColors.activity, shape: BoxShape.circle),
                    child: const Icon(startActivityIcon, size: 18, color: Colors.white),
                  ),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// 2–3 dale-Listen, die gerade passen, als Wischreihe.
class QuietListsRow extends StatelessWidget {
  const QuietListsRow({super.key, required this.lists});
  final List<LoclList> lists;

  @override
  Widget build(BuildContext context) {
    if (lists.length == 1) return Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: ListCard(list: lists.first, height: 170));
    final w = MediaQuery.sizeOf(context).width * 0.72;
    return SizedBox(
      height: 160,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        children: [
          for (final l in lists) Padding(padding: const EdgeInsets.only(right: 10), child: SizedBox(width: w, child: ListCard(list: l, height: 160))),
        ],
      ),
    );
  }
}

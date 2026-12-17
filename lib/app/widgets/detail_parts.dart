import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import 'cards.dart';
import 'common.dart';

/// Gemeinsame Bausteine der Detailseiten (Ort, Event, Aktivität, Gruppe),
/// damit alle gleich aufgebaut sind (Belal 14.12.):
/// Kopfbild mit Titel · Symbol-Chips · Leute · Abschnitte mit Symbol.

/// Abschnitts-Überschrift: Symbol im hellen Quadrat, Titel, rechts optional
/// Hinweis oder Knopf.
class DetailHeading extends StatelessWidget {
  const DetailHeading(this.title, {super.key, this.icon, this.note, this.trailing, this.top = 28});
  final String title;
  final IconData? icon;
  final String? note;
  final Widget? trailing;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top, bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          if (icon != null) ...[
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(10)),
              child: DaleIcon(icon!, size: 17, color: LoclColors.pink),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(child: Text(title, style: LoclType.heading.copyWith(fontSize: 18))),
          if (note != null) Text(note!, style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Fakten-Chip unter dem Kopf (Art, Weg, Zeit, Plätze ...).
class DetailChip extends StatelessWidget {
  const DetailChip(this.icon, this.text, {super.key, this.color, this.onTap});
  final IconData icon;
  final String text;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = color ?? LoclColors.ink;
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        DaleIcon(icon, size: 15, color: c),
        const SizedBox(width: 5),
        Flexible(
          child: Text(text,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700, color: c)),
        ),
        if (onTap != null) Icon(Icons.chevron_right_rounded, size: 16, color: c),
      ]),
    );
    return onTap == null ? chip : Pressable(onTap: onTap!, child: chip);
  }
}

/// Leute als Reihe: rundes Bild + Vorname, Tipp öffnet das Profil.
/// [free] leere gestrichelte Plätze, [more] "+N" am Ende.
class DetailPeople extends StatelessWidget {
  const DetailPeople({super.key, required this.people, this.following = const {}, this.meId, this.more = 0, this.free = 0});
  final List<LoclPerson> people;
  final Set<String> following;
  final String? meId;
  final int more;
  final int free;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: textScaled(context, 74),
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final p in people.take(20))
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: InkWell(
                onTap: () => LoclRoutes.person(context, p),
                child: SizedBox(
                  width: 52,
                  child: Column(children: [
                    personAvatarOf(p, size: 48, ring: following.contains(p.id)),
                    const SizedBox(height: 4),
                    Text(p.id == meId ? 'Du' : p.firstName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w600, color: LoclColors.ink)),
                  ]),
                ),
              ),
            ),
          for (var i = 0; i < free; i++)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Column(children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: LoclColors.line, width: 1.5)),
                  child: Icon(Icons.add_rounded, size: 18, color: LoclColors.grey),
                ),
                const SizedBox(height: 4),
                Text('frei', style: LoclType.meta.copyWith(fontSize: 11)),
              ]),
            ),
          if (more > 0)
            Column(children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: Color(0xFF111111), shape: BoxShape.circle),
                child: Text('+$more', style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
            ]),
        ]),
      );
}

/// Ruhige Zeile mit Plus statt leerem Abschnitt ("Starte hier die erste Aktivität").
class DetailEmptyAction extends StatelessWidget {
  /// Belal 14.12.: leere Abschnitte ohne grauen Kasten, nur ein Satz wie in
  /// anderen Apps, dahinter höchstens ein Textlink.
  const DetailEmptyAction(this.text, {super.key, this.link, this.onTap, this.main = true});
  final String text;
  final String? link;
  final VoidCallback? onTap;

  /// Belal 17.12.: Pink nur für die Hauptaktion der Seite. Neben-Links
  /// ([main] = false) stehen in Tinte.
  final bool main;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 4),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: text),
            if (link != null && onTap != null) ...[
              const TextSpan(text: ' '),
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: GestureDetector(
                  onTap: onTap,
                  child: Text('$link ›', style: LoclType.textStrong.copyWith(fontSize: 15, color: main ? LoclColors.pink : LoclColors.ink)),
                ),
              ),
            ],
          ]),
          style: LoclType.text.copyWith(fontSize: 15, color: LoclColors.grey),
        ),
      );
}

/// Belal 14.12. (Build 72): nachladende Abschnitte ohne Springen.
/// Solange [loading], steht [placeholder] da (Standard: eine ruhige Zeile, so
/// hoch wie der Leer-Satz). Danach blendet [child] weich über und die Höhe
/// gleitet, statt zu springen. Regel: Platzhalter nur so groß wie das, was
/// wahrscheinlich kommt (große Kacheln nur, wenn schon klar ist, dass es
/// Inhalt gibt), sonst die schmale Zeile.
class LoadReveal extends StatelessWidget {
  const LoadReveal({super.key, required this.loading, required this.child, this.placeholder});
  final bool loading;
  final Widget child;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) => AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          layoutBuilder: (current, previous) => Stack(alignment: Alignment.topLeft, children: [...previous, if (current != null) current]),
          child: KeyedSubtree(
            key: ValueKey(loading),
            child: loading ? (placeholder ?? const DetailLineSkeleton()) : child,
          ),
        ),
      );
}

/// Abschnitt, der erst nach dem Laden auftaucht (z. B. "Kommen gleich"):
/// gleitet mit Einblenden auf, statt den Rest der Seite ruckartig zu schieben.
class DetailGrow extends StatelessWidget {
  const DetailGrow({super.key, required this.show, required this.child});
  final bool show;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          layoutBuilder: (current, previous) => Stack(alignment: Alignment.topLeft, children: [...previous, if (current != null) current]),
          child: show ? KeyedSubtree(key: const ValueKey(true), child: child) : const SizedBox(key: ValueKey(false), width: double.infinity),
        ),
      );
}

/// Eine Platzhalter-Zeile in der Höhe von [DetailEmptyAction].
class DetailLineSkeleton extends StatelessWidget {
  const DetailLineSkeleton({super.key, this.width = 230});
  final double width;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 4),
        child: SizedBox(
          height: textScaled(context, 21),
          child: Align(alignment: Alignment.centerLeft, child: SkeletonBox(width: width, height: 14, radius: 7)),
        ),
      );
}

/// Platzhalter für [DetailPeople]: gleiche Höhe, Kreise + Namenszeile.
class DetailPeopleSkeleton extends StatelessWidget {
  const DetailPeopleSkeleton({super.key, this.count = 4});
  final int count;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: textScaled(context, 74),
        child: Row(children: [
          for (var i = 0; i < count; i++)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: SizedBox(
                width: 52,
                child: Column(children: [
                  SkeletonBox(width: 48, height: 48, radius: 24),
                  SizedBox(height: 8),
                  SkeletonBox(width: 34, height: 9, radius: 5),
                ]),
              ),
            ),
        ]),
      );
}

/// Kopfbild mit Titel unten links (Ort, Event, Aktivität): Foto mit Verlauf
/// oder Farbfläche. [kicker] kleine Zeile über dem Titel.
class DetailCover extends StatelessWidget {
  const DetailCover({super.key, required this.title, this.image, required this.color, this.kicker, this.badge, this.height = 250, this.placeholder});
  final String title;
  final String? image;
  final Color color;
  final String? kicker;

  /// Kleines weißes Schild über dem Kicker (z. B. "Läuft gerade").
  final String? badge;
  final double height;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    final top = safeTop(context);
    final onHead = image != null || color.computeLuminance() < 0.5 ? Colors.white : const Color(0xFF111111);
    // Lange Einzelwörter (z. B. "Glockenbachwerkstatt") kleiner, damit nichts mitten im Wort umbricht.
    final longest = title.split(RegExp(r'\s+')).fold<int>(0, (m, w) => w.length > m ? w.length : m);
    final size = longest > 18 ? 24.0 : longest > 14 ? 27.0 : title.length > 40 ? 26.0 : 30.0;
    return SizedBox(
      height: top + height,
      child: Stack(fit: StackFit.expand, children: [
        Container(color: color),
        if (image != null) NetImage(image!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()) else if (placeholder != null) placeholder!,
        if (image != null)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x55000000), Color(0x00000000), Color(0x00000000), Color(0xB3000000)],
                stops: [0, 0.3, 0.5, 1],
              ),
            ),
          ),
        Positioned(
          left: 18,
          right: 18,
          bottom: 16,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (badge != null)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(999)),
                child: Text(badge!, style: LoclType.meta.copyWith(color: LoclColors.pink, fontWeight: FontWeight.w800)),
              ),
            if (kicker != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(kicker!.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LoclType.meta.copyWith(color: onHead, fontWeight: FontWeight.w800, letterSpacing: 0.6, fontSize: 12)),
              ),
            Text(title, maxLines: 3, style: LoclType.title.copyWith(fontSize: size, color: onHead, height: 1.05, letterSpacing: -0.5)),
          ]),
        ),
      ]),
    );
  }
}

/// Feste Leiste oben: Zurück links, Aktionen rechts, immer unter der
/// Statusleiste. Beim Scrollen wird dahinter unscharf (wie in der Claude-App).
/// In einen Stack über die Liste legen. Entweder [scrolled] setzen oder
/// [controller] geben, dann merkt sie es selbst.
class DetailTopBar extends StatefulWidget {
  const DetailTopBar({super.key, this.scrolled = false, this.controller, this.actions = const []});
  final bool scrolled;
  final ScrollController? controller;
  final List<Widget> actions;

  @override
  State<DetailTopBar> createState() => _DetailTopBarState();
}

class _DetailTopBarState extends State<DetailTopBar> {
  bool _scrolled = false;

  void _onScroll() {
    final c = widget.controller!;
    final v = c.hasClients && c.offset > 120;
    if (v != _scrolled) setState(() => _scrolled = v);
  }

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onScroll);
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = safeTop(context);
    return Positioned.fill(
      child: Stack(children: [
        StatusBarBlur(show: widget.scrolled || _scrolled, extra: 56),
        Positioned(
          left: 16,
          right: 16,
          top: top + 8,
          child: Row(children: [
            const BackButtonRound(glass: true),
            const Spacer(),
            for (final (i, a) in widget.actions.indexed) ...[if (i > 0) const SizedBox(width: 8), a],
          ]),
        ),
      ]),
    );
  }
}

/// Weißer Text-Knopf mit Symbol für die Kopfleiste (Route, Freunde fragen).
class DetailTopButton extends StatelessWidget {
  const DetailTopButton(this.icon, this.label, this.onTap, {super.key});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              DaleIcon(icon, size: 16, color: const Color(0xFF111111)),
              const SizedBox(width: 6),
              Text(label, style: LoclType.textStrong.copyWith(fontSize: 13, color: const Color(0xFF111111))),
            ]),
          ),
        ),
      );
}

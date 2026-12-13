import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/live_now.dart';
import '../data/models.dart';
import 'cards.dart';
import 'common.dart';
import 'meetup_card.dart';
import 'spot_map.dart';

/// Farbe je Art (Belal 13.12., "Ort überall gleich"): Draußen Blau, Sport
/// Mint, Trinken/Essen Gelb, Kultur Flieder, Plätze Rosa. Gleich auf Pin,
/// Ort-Karte, Kachel und Stimmungs-Chip.
(Color, Color) placeColors(String category) => switch (category) {
      'outdoor' => (const Color(0xFFCFEFFF), const Color(0xFF1F5E96)),
      'sport' => (const Color(0xFFD9F7EC), const Color(0xFF2F6B4F)),
      'cafe' || 'bar' || 'nightlife' || 'food' => (const Color(0xFFFFF0C2), const Color(0xFF8A6510)),
      'culture' => (const Color(0xFFE6DEFF), const Color(0xFF5B3FB0)),
      _ => (const Color(0xFFFFD6E4), const Color(0xFFA0365A)),
    };

/// Die eine Filterzeile für Home und Karte.
enum HomeFilter {
  forYou('Für dich'),
  myGroups('Meine Gruppen'),
  withFriends('Mit Freunden'),
  today('Heute'),
  alone('Allein hin');

  const HomeFilter(this.label);
  final String label;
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
              child: Icon(icon, size: 17, color: active ? Colors.white : const Color(0xFF6B6B6B)),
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
        half('Feed', Icons.view_agenda_outlined, feed, true),
        half('Karte', Icons.map_outlined, !feed, false),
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
  Widget build(BuildContext context) {
    final dark = LoclColors.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: dark ? const Color(0xA62A2A2E) : const Color(0xB3FFFFFF),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: dark ? const Color(0x33FFFFFF) : const Color(0xCCFFFFFF)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Filter-Chip (ein Stil für Home und Karte).
class FilterPill extends StatelessWidget {
  const FilterPill({super.key, required this.label, required this.selected, required this.onTap, this.glass = false});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, style: LoclType.textStrong.copyWith(fontSize: 13, color: selected ? Colors.white : LoclColors.ink));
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
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? const Color(0xFF111111) : LoclColors.white,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: selected ? const Color(0xFF111111) : LoclColors.line),
                ),
                child: text,
              )
            : GlassBox(
                radius: 17, child: SizedBox(height: 34, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Center(child: text)))),
      ),
    );
  }
}

/// Ein Eintrag im Live-Ticker.
class TickerItem {
  const TickerItem(this.text, {this.ago = '', this.onTap});
  final String text;
  final String ago;
  final VoidCallback? onTap;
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

class _LiveTickerState extends State<LiveTicker> {
  int _i = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted && widget.items.length > 1) setState(() => _i++);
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
                      leading: const LiveDot(size: 8),
                      minLeadingWidth: 12,
                      title: Text(it.text, style: LoclType.textStrong),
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
    final row = Row(children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: LoclColors.pink, borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const LiveDot(size: 6, color: Colors.white),
          const SizedBox(width: 4),
          Text('LIVE', style: LoclType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.6)),
        ]),
      ),
      const SizedBox(width: 9),
      Expanded(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          transitionBuilder: (c, a) =>
              FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a), child: c)),
          child: Text(it.text,
              key: ValueKey(_i % widget.items.length), maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 13.5)),
        ),
      ),
      if (it.ago.isNotEmpty) ...[const SizedBox(width: 6), Text(it.ago, style: LoclType.meta.copyWith(fontSize: 12))],
    ]);
    return Semantics(
      button: true,
      label: 'Gerade passiert: ${it.text}',
      excludeSemantics: true,
      child: Pressable(
        onTap: _open,
        child: widget.glass
            ? GlassBox(radius: 18, padding: const EdgeInsets.fromLTRB(8, 8, 12, 8), child: row)
            : Container(
                padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
                decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(18)),
                child: row,
              ),
      ),
    );
  }
}

/// Ort-Karte (überall gleich): Farbkachel mit Symbol und schwarzer Zahl
/// (offene Aktivitäten), Art, Name, ein Grund, Gesichter + Zahl.
class PlaceCard extends StatelessWidget {
  const PlaceCard({super.key, required this.spot, required this.live, required this.onTap, this.reason, this.width = 270});
  final LoclSpot spot;
  final LiveNow live;
  final VoidCallback onTap;
  final String? reason;
  final double width;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = placeColors(spot.category);
    final acts = live.openActs(spot.id);
    final faces = [...?live.friends[spot.id], ...?live.people[spot.id]?.where((p) => !(live.friends[spot.id]?.any((f) => f.id == p.id) ?? false))];
    final count = live.count(spot.id);
    final crowd = crowdWord(count);
    return SizedBox(
      width: width,
      child: SoftCard(
        padding: const EdgeInsets.all(10),
        radius: 22,
        onTap: onTap,
        child: Row(children: [
          Stack(clipBehavior: Clip.none, children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
              child: Icon(categoryIcon(spot.category), color: fg, size: 28),
            ),
            if (acts > 0)
              Positioned(
                right: -5,
                top: -5,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 22),
                  height: 22,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration:
                      BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(11), border: Border.all(color: Colors.white, width: 2)),
                  child: Text('$acts', style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white)),
                ),
              ),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text((crowd ?? spot.categoryLabel).toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: LoclType.meta.copyWith(fontSize: 10.5, letterSpacing: 0.6, fontWeight: FontWeight.w800, color: fg)),
              Text(spot.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.card.copyWith(fontSize: 16)),
              Text(reason ?? live.reason(spot),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12.5, color: LoclColors.ink)),
              if (faces.isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(children: [
                  LoclAvatarStack(avatars: [for (final p in faces.take(3)) personAvatarOf(p, size: 20)], size: 20),
                  const SizedBox(width: 6),
                  Text(count > faces.length ? '$count da' : '${faces.length} da', style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700)),
                ]),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Ruhige Andrang-Wörter (Belal: ehrlich, nur ab Schwelle).
String? crowdWord(int present) => present >= 12
    ? 'Richtig voll'
    : present >= 6
        ? 'Wird voll'
        : null;

/// Das eine pinke Plus für "Aktivität starten" (überall gleich).
class StartPlusButton extends StatelessWidget {
  const StartPlusButton({super.key, this.spot, this.size = 40});
  final LoclSpot? spot;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Aktivität starten',
        excludeSemantics: true,
        child: Pressable(
          onTap: () => spot == null ? startMeetupAnywhere(context) : startMeetup(context, spot),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: LoclColors.pink,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: LoclColors.pink.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            child: Icon(Icons.add_rounded, color: Colors.white, size: size * 0.55),
          ),
        ),
      );
}

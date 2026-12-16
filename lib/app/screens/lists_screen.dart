import '../data/share_track.dart';
import 'package:flutter/material.dart';
import '../data/cached_http.dart';
import '../../design/locl_design.dart';
import '../data/locl_store.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/people_parts.dart';
import '../widgets/text_prompt.dart';
import 'shell_screen.dart';
import 'package:share_plus/share_plus.dart';
import '../widgets/plan_icons.dart';
import '../widgets/event_kinds.dart';
import 'all_lists_screen.dart';

/// Entdecken: Suche, Tag planen, People und Listen (dale und Community).
/// Belal 16.12.: Top Spots und Top Events sind raus, die stehen jetzt in den
/// Home-Filtern (Kategorie bzw. "Events").
class ListsScreen extends StatefulWidget {
  const ListsScreen({super.key, this.pushed = false});

  /// Als eigene Seite geöffnet (nicht mehr als Tab): mit Zurück-Knopf.
  final bool pushed;

  @override
  State<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends State<ListsScreen> {
  String _tab = 'Neu';
  String _coversKey = '';

  /// Titelbilder für Listen und Stadt-Listen schon vor dem Öffnen laden
  /// (erste Spots jeder Liste). Erneut, sobald neue Listen da sind.
  Future<void> _askCovers() async {
    final store = context.store;
    final lists = [...store.myLists, ...store.followedLists, ...store.forYouLists].where((l) => l.coverUrl == null).toList();
    final key = '${lists.map((l) => l.id).join(',')}|${store.located.length > 0}';
    if (key == _coversKey) return;
    _coversKey = key;
    final ids = <String>[for (final l in lists) ...l.spotIds.take(2)];
    final spots = await store.fetchSpots(ids);
    if (!mounted) return;
    final all = <LoclSpot>[...spots];
    for (var i = 0; i < all.length && i < 24; i += 12) {
      store.ensureCovers(all.sublist(i, i + 12 > all.length ? all.length : i + 12));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _askCovers();
    });
    // Favoriten = gespeicherte Listen anderer (inkl. dale), neueste zuerst.
    final mineIds = store.myLists.map((l) => l.id).toSet();
    final favorites = store.followedLists.where((l) => !mineIds.contains(l.id)).toList();
    final editorial = store.forYouLists.where((l) => l.owner.username == 'dale').toList();
    final community = store.forYouLists.where((l) => l.owner.username != 'dale').toList();
    const pad = EdgeInsets.symmetric(horizontal: 16);
    Widget title(String t, {Widget? trailing}) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 12, 10),
          child: Row(children: [Expanded(child: Text(t, style: LoclType.heading.copyWith(fontSize: 20))), if (trailing != null) trailing]),
        );
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: LoclColors.pink,
          onRefresh: freshThen(store.signedInChanged),
          child: ListView(padding: EdgeInsets.fromLTRB(0, 0, 0, tabBarSpace(context)), children: [
            TabHeader(title: widget.pushed ? 'Listen' : 'Entdecken', leading: widget.pushed ? const BackButtonRound() : null, actions: [
              // KI-Modus als kleiner Knopf statt Banner (Belal 13.12.).
              Semantics(
                button: true,
                label: 'Tag planen',
                excludeSemantics: true,
                child: Pressable(
                  onTap: () => LoclRoutes.trip(context),
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(gradient: LoclColors.gradient, borderRadius: BorderRadius.circular(999)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.auto_awesome_rounded, size: 16, color: Colors.white),
                      const SizedBox(width: 5),
                      Text('Tag planen', style: LoclType.textStrong.copyWith(fontSize: 13, color: Colors.white)),
                    ]),
                  ),
                ),
              ),
            ]),
            // Suche
            Padding(
              padding: pad,
              child: Semantics(
                button: true,
                label: 'Suchen',
                excludeSemantics: true,
                child: Pressable(
                  onTap: () => LoclRoutes.search(context),
                  child: Container(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(23)),
                    child: Row(children: [
                      Icon(Icons.search_rounded, color: LoclColors.grey, size: 20),
                      const SizedBox(width: 8),
                      Expanded(child: Text('Spots, Leute, Gruppen, Listen', maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.text.copyWith(color: LoclColors.grey))),
                    ]),
                  ),
                ),
              ),
            ),
            // Belal 16.12.: Entdecken = nur noch Listen und People. Top Spots
            // stehen jetzt in den Home-Filtern, Events als Filter "Events".
            // People (Belal 16.12.): Leute zum gemeinsamen Erleben, als Karussell.
            const PeopleCarousel(),
            // ------------------------------------- Aus der Community
            // Belal 14.12.: "Empfehlungen von dale" und "Listen von Leuten" sind
            // ein Bereich; dale-Listen stehen darin vorne.
            title('Empfehlungen aus der Community',
                // Belal 14.12.: Erstellen erst auf der "Alle"-Seite.
                trailing: AllLink(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PeopleListsScreen(mine: _tab != 'Neu'))))),
            Padding(
              padding: pad,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  // Belal 15.12.: kein "Deine & gemochte" mehr. Belal 17.12.: heißt
                  // "Gespeichert" (wie im Profil), die Listen, die ich mir gespeichert habe.
                  for (final t in ['Neu', 'Gespeichert'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: LoclChip(label: t, selected: _tab == t, onTap: () => setState(() => _tab = t)),
                    ),
                ]),
                const SizedBox(height: 14),
                if (_tab == 'Neu')
                  // Belal 15.12.: mehr als 2, eher 5-7 Empfehlungen auf einen Blick.
                  ...listGrid([...editorial.take(6), ...community.where((l) => !editorial.contains(l))].take(6).toList(), empty: 'Noch keine Empfehlungen')
                else if (favorites.isEmpty)
                  EmptyCard(
                      icon: Icons.bookmark_border_rounded,
                      title: 'Noch keine gespeicherten Listen',
                      action: 'Listen ansehen',
                      onAction: () => setState(() => _tab = 'Neu'))
                else
                  ...listGrid(favorites.take(4).toList()),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Höhe einer Reihe mit [EventTile]s (Inhalt plus Luft für den Schatten).
/// Fest: Rand, Bild, Abstände, Knöpfe (174). Mit der Schrift wächst nur der Text (39).
double eventRowHeight(BuildContext context) => 174 + textScaled(context, 39) + 16;

/// Event in "Diese Woche": Bild bzw. Farbkachel, Zeit, Titel, Ort,
/// "Freunde fragen" und "Aktivität starten" (zum Event) unten rechts.
/// Event-Karte (Top Events und Events-Seite).
class EventTile extends StatelessWidget {
  const EventTile({super.key, required this.event, required this.onAsk, this.width = 220, this.imageHeight = 110});
  final double width;
  final double imageHeight;
  final LoclEvent event;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final s = store.spot(event.spotId);
    final now = store.now;
    final img = event.imageUrl ?? (s == null ? null : store.coverFor(s));
    // Belal 15.12.: ohne Event-Bild immer das Foto des Ortes. Fehlt es noch,
    // holt die Kachel es selbst (gesammelt, je Ort einmal) und schimmert so
    // lange. Die Art-Fläche nur, wenn der Ort wirklich kein Foto hat.
    if (img == null && s != null) store.wantCover(s);
    final waiting = img == null && s != null && store.coverLoading(s);
    final kind = EventKind.of(event);
    final when = event.badgeOn(now);
    // Belal 14.12.: In Karussells nicht auf die Reihenhöhe strecken (sonst
    // leerer Platz unter den Knöpfen), Karte endet nach ihrem Inhalt.
    return Align(
      alignment: Alignment.topCenter,
      widthFactor: 1,
      child: SizedBox(
      width: width,
      child: SoftCard(
        padding: const EdgeInsets.all(8),
        radius: 22,
        onTap: () => LoclRoutes.event(context, event),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: imageHeight,
              width: double.infinity,
              child: Stack(fit: StackFit.expand, children: [
                // Belal 15.12.: ohne Foto das Bild der Event-Art statt Kalender.
                if (img != null)
                  NetImage(img, fit: BoxFit.cover)
                else if (waiting)
                  const Shimmer()
                else
                  Container(color: kind.surface, child: Icon(kind.icon, size: 36, color: kind.ink)),
                Positioned(
                  left: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: LoclColors.pureWhite, borderRadius: BorderRadius.circular(10)),
                    child: Text(when, style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w900, color: const Color(0xFF111111))),
                  ),
                ),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(event.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 15)),
              // Belal 16.12.: "42× gespeichert · 9× empfohlen" (erst ab 10) statt Weg.
              Text([if (s != null && s.hasName) s.name, store.statsText('event', event.id) ?? s?.distanceText ?? ''].where((e) => e.isNotEmpty).join(' · '),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta),
              const SizedBox(height: 8),
              // Belal 14.12.: kein Plus mit Menü mehr, beide Wege direkt als Symbole in der Karte.
              Align(alignment: Alignment.centerRight, child: PlanIcons(spot: s, event: event, size: 32)),
            ]),
          ),
        ]),
      ),
      ),
    );
  }
}

/// Platzhalter in Form einer [EventTile], solange Events laden: gleiche
/// Breite und Höhe, damit beim Einblenden nichts springt.
class EventTileSkeleton extends StatelessWidget {
  const EventTileSkeleton({super.key, this.width = 220, this.imageHeight = 110});
  final double width;
  final double imageHeight;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        widthFactor: 1,
        child: SizedBox(
          width: width,
          child: SoftCard(
            padding: const EdgeInsets.all(8),
            radius: 22,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              SizedBox(height: imageHeight, width: double.infinity, child: const Shimmer(radius: 16)),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SkeletonBox(width: width * 0.7, height: 13, radius: 6),
                  const SizedBox(height: 8),
                  SkeletonBox(width: width * 0.45, height: 10, radius: 5),
                  const SizedBox(height: 50),
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// Reihe aus [EventTileSkeleton]s in der Höhe von [eventRowHeight].
class EventRowSkeleton extends StatelessWidget {
  const EventRowSkeleton({super.key, this.padding = EdgeInsets.zero});
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: eventRowHeight(context),
        child: ListView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          clipBehavior: Clip.none,
          padding: padding,
          children: const [
            Padding(padding: EdgeInsets.only(right: 10), child: EventTileSkeleton()),
            Padding(padding: EdgeInsets.only(right: 10), child: EventTileSkeleton()),
          ],
        ),
      );
}

/// Neue Liste anlegen und öffnen (auch vom Profil aus).
Future<void> createNewList(BuildContext context) async {
  if (!await ensureSignedIn(context)) return;
  if (!context.mounted) return;
  if (context.store.myLists.length >= 50) {
    showLoclSnack(context, 'Höchstens 50 Listen pro Person.');
    return;
  }
  final r = await showTextPrompt(context, title: 'Neue Liste', label: 'Name', hint: 'z. B. Sonntagsbrunch', action: 'Anlegen');
  if (r == null || !context.mounted) return;
  try {
    final l = await context.store.createList(r.$1);
    // Belal 14.12.: erst bearbeiten, dann veröffentlichen.
    if (context.mounted) LoclRoutes.list(context, l, draft: true);
  } catch (_) {
    if (context.mounted) showLoclSnack(context, 'Anlegen hat nicht geklappt. Versuch es gleich nochmal.');
  }
}

/// "Freunde fragen" bei einem Event: Teilen-Blatt mit Titel, Zeit und Ort.
Future<void> askFriendsForEvent(LoclEvent e, {LoclSpot? spot, LoclStore? store}) async {
  final s = spot;
  final r = await SharePlus.instance.shareAs('event', ShareParams(text: 'Kommst du mit? ${e.title}, ${e.whenOn(DateTime.now())}${s != null && s.hasName ? ' · ${s.name}' : ''}'));
  // Belal 16.12.: geteilt zählt als "empfohlen".
  if (r.status == ShareResultStatus.success) (store ?? LoclStore.instance).noteShared('event', e.id);
}

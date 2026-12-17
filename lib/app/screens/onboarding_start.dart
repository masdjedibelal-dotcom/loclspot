import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/interests.dart';
import '../data/live_now.dart';
import '../data/locl_store.dart';
import '../data/models.dart';
import '../data/taste.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';
import '../widgets/invite.dart' show inviteToDale;
import '../widgets/detail_parts.dart' show LoadReveal, DetailGrow;
import '../widgets/cards.dart' show ListCard;
import '../widgets/home_parts.dart' show groupTheme;
import 'groups_screen.dart' show NearGroupRow;
import 'lists_screen.dart' show EventTile, EventRowSkeleton, askFriendsForEvent, eventRowHeight;

Widget _progress(BuildContext context, double value, String label, VoidCallback? onBack) => Row(children: [
      if (onBack != null) RoundIconButton(icon: Icons.arrow_back_ios_new_rounded, label: 'Zurück', onPressed: onBack),
      const SizedBox(width: 12),
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: value, minHeight: 8, backgroundColor: LoclColors.lilac, color: LoclColors.pink),
        ),
      ),
      const SizedBox(width: 12),
      Text(label, style: LoclType.meta.copyWith(fontSize: 14, fontWeight: FontWeight.w700)),
    ]);

/// Aktivitäten und Events der Woche, bis zu 4 Gruppen, damit niemand in einer leeren App landet.
/// Woche und 2 Gruppen, damit niemand in einer leeren App landet.
class StarterScreen extends StatefulWidget {
  const StarterScreen({super.key, required this.onDone, this.onBack});
  final VoidCallback onDone;
  final VoidCallback? onBack;

  @override
  State<StarterScreen> createState() => _StarterScreenState();
}

class _StarterScreenState extends State<StarterScreen> {
  List<LoclGroup> _groups = const [];

  /// Belal 17.12.: nach 26 Lieblingsspots kamen nur 2 Gruppen. Darum oben
  /// "Listen für dich": Listen mit deinen Spots zuerst, dann ähnliche.
  List<LoclList> _lists = const [];

  static List<LoclList> _pickLists(LoclStore store) {
    final favs = store.favSpots.keys.toSet();
    final base = store.forYouLists.where((l) => l.spotIds.length >= 3 && l.owner.id != store.userId).toList();
    // Belal 17.12.: Listen sollen besser zu Interessen und Lieblingsspots
    // passen. Bewertung siehe onboardingListFit; bei Gleichstand bleibt die
    // Reihenfolge nach Geschmack (forYouLists).
    final fit = {for (final l in base) l.id: onboardingListFit(l, store.interests, favs, store.spot)};
    final out = [...base]..sort((a, b) {
        final d = fit[b.id]!.compareTo(fit[a.id]!);
        return d != 0 ? d : base.indexOf(a) - base.indexOf(b);
      });
    // Nur Listen, die wirklich passen; reicht das nicht, auffüllen.
    final good = [for (final l in out) if (fit[l.id]! >= 2) l];
    return (good.length >= 3 ? good : out).take(6).toList();
  }

  /// Belal 15.12.: Events kamen ohne Ladezustand nachgesprungen. Bis
  /// Aktivitäten, Events und deren Ortsfotos da sind, steht unter
  /// "Diese Woche" eine Platzhalter-Reihe in Größe der Event-Kacheln.
  bool _loading = true;

  static List<LoclEvent> _weekEvents(LoclStore store) {
    final live = LiveNow.of(store);
    return store.events.where((e) => eventInRange(e, 'Diese Woche', store.now)).toList()
      ..sort((a, b) => live.rankEvent(b).compareTo(live.rankEvent(a)));
  }

  /// Hat die Kachel ein echtes Bild (eigenes Event-Bild oder Ortsfoto)?
  static bool _hasPhoto(LoclStore store, LoclEvent e) {
    if (e.imageUrl != null) return true;
    final s = store.spot(e.spotId);
    return s != null && store.coverFor(s) != null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final store = context.store;
    try {
      await Future.wait([
        if (store.meetups.isEmpty) store.loadMeetups(),
        if (store.publicGroups.isEmpty) store.refreshGroups(),
        // Events lädt der Start sowieso; hier nur darauf warten (höchstens 6 s).
        if (!store.eventsLoaded) store.eventsReady.timeout(const Duration(seconds: 6), onTimeout: () {}),
      ]);
    } catch (_) {}
    // Ortsfotos der ersten sichtbaren Events gleich mitholen, damit die
    // Kacheln fertig einblenden (nur die, die man sieht; je Ort einmal).
    final evSpots = [
      for (final e in _weekEvents(store).take(8))
        if (e.imageUrl == null)
          if (store.spot(e.spotId) case final sp?) sp,
    ];
    if (evSpots.isNotEmpty) {
      try {
        await store.ensureCovers(evSpots).timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    final lists = _pickLists(store);
    final listSpots = [
      for (final l in lists)
        for (final id in l.spotIds.take(2))
          if (store.spot(id) case final sp?) sp,
    ];
    if (listSpots.isNotEmpty) {
      try {
        await store.ensureCovers(listSpots).timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    final groups = [...store.publicGroups.where((g) => !store.isMember(g.id))]
      // Belal 16.12.: passend zu Interessen und Lieblingsspots.
      ..sort((a, b) => store.groupScore(groupInterests(b)).compareTo(store.groupScore(groupInterests(a))));
    if (mounted) {
      setState(() {
        _groups = groups.take(4).toList();
        _lists = lists;
        _loading = false;
      });
    }
  }

  Future<void> _join(LoclGroup g) async {
    HapticFeedback.lightImpact();
    try {
      await context.store.toggleMember(g);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) showLoclSnack(context, errorText(e));
    }
  }

  Future<void> _saveList(LoclList l) async {
    HapticFeedback.lightImpact();
    try {
      await context.store.toggleListFollow(l);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) showLoclSnack(context, errorText(e));
    }
  }

  /// Liste als Kachel mit Speichern-Knopf oben rechts.
  Widget _listCard(LoclList l) {
    final saved = context.store.followsList(l.id);
    return SizedBox(
      width: 150,
      child: Stack(children: [
        ListCard(list: l, height: 168),
        Positioned(
          right: 8, top: 8,
          child: RoundIconButton(
            icon: saved ? Icons.check_rounded : Icons.add_rounded,
            label: saved ? 'Gespeichert' : 'Liste speichern',
            background: saved ? LoclColors.pink : Colors.white,
            foreground: saved ? Colors.white : LoclColors.ink,
            onPressed: () => _saveList(l),
          ),
        ),
      ]),
    );
  }

  /// Gruppe als schlanke Zeile mit "+" (wie in der Community, Belal 17.12.).
  Widget _groupRow(LoclGroup g) {
    final store = context.store;
    final member = store.isMember(g.id);
    final common = groupInterests(g).where(store.interests.contains).firstOrNull;
    final meta = [groupSizeText(g.memberCount), if (common != null) 'Ihr mögt beide $common'].join(' · ');
    return NearGroupRow(
      group: g,
      theme: groupTheme(g),
      meta: meta,
      join: RoundIconButton(
        icon: member ? Icons.check_rounded : Icons.add_rounded,
        label: member ? 'Dabei' : 'Beitreten',
        background: member ? LoclColors.mint : null,
        foreground: member ? Colors.white : null,
        onPressed: member ? null : () => _join(g),
      ),
    );
  }

  Widget _heading(IconData icon, String t) => Row(children: [
        DaleIcon(icon, size: 18, color: LoclColors.pink),
        const SizedBox(width: 6),
        Text(t, style: LoclType.textStrong.copyWith(fontSize: 16)),
      ]);

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final live = LiveNow.of(store);
    final week = store.now.add(const Duration(days: 7));
    final acts = [
      for (final m in store.meetups)
        if (m.host.id != store.userId && (m.startsAt == null || m.startsAt!.isBefore(week))) m,
    ]..sort((a, b) => live.rankMeetup(b).compareTo(live.rankMeetup(a)));
    // Belal 15.12.: im Onboarding nie leere Kacheln. Events mit Foto
    // (eigenes Bild oder Ortsfoto) zuerst; sind genug da, nur diese.
    final all = _weekEvents(store);
    final withPhoto = [for (final e in all) if (_hasPhoto(store, e)) e];
    final events = _loading || withPhoto.length < 2 ? all : withPhoto;
    const side = EdgeInsets.symmetric(horizontal: 24);
    return Scaffold(
      backgroundColor: LoclColors.cream,
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _progress(context, 1, '3 von 3', widget.onBack),
            ]),
          ),
          const SizedBox(height: 4),
          // Belal 15.12.: Inhalt läuft weich unter den festen Knopf aus;
          // Kachel-Reihen gehen bis an den Rand statt an der Kante abzubrechen.
          Expanded(
            child: ScrollFade(
              color: LoclColors.cream,
              child: ListView(padding: const EdgeInsets.only(top: 14, bottom: 36), children: [
                // Belal 17.12.: Überschrift scrollt mit, fest bleibt nur der Fortschritt.
                Padding(
                  padding: side,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Mach gleich mit', style: LoclType.title.copyWith(fontSize: 38, height: 1.02)),
                    const SizedBox(height: 8),
                    Text('Das passt zu dir. Ein Tipp reicht, den Rest erlebst du draußen. Absagen geht jederzeit.',
                        style: LoclType.text.copyWith(fontSize: 18, height: 1.4, fontWeight: FontWeight.w600)),
                  ]),
                ),
                const SizedBox(height: 18),
                const Padding(padding: side, child: _InviteRow()),
                // Belal 17.12.: zuerst Listen, die zu deinen Lieblingsspots passen.
                if (_lists.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Padding(padding: side, child: _heading(DaleIcons.foryou, 'Listen für dich')),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 168,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      padding: side,
                      itemCount: _lists.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (_, i) => _listCard(_lists[i]),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Padding(padding: side, child: _heading(DaleIcons.crowd, 'Diese Woche')),
                const SizedBox(height: 10),
                LoadReveal(
                  loading: _loading,
                  placeholder: const Padding(padding: side, child: EventRowSkeleton()),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (acts.isEmpty && events.isEmpty)
                      const Padding(padding: side, child: EmptyLine('Gerade keine Aktivitäten in deiner Nähe'))
                    else if (acts.isNotEmpty)
                      // Belal 13.12.: Empfehlungen schöner – große Karten mit Bild.
                      MeetupRow(meetups: acts, padding: side),
                    // Leere App (Belal 14.12.): kaum Aktivitäten, dann Events der
                    // Woche, damit der erste Start nicht leer ist.
                    if (acts.length < 3 && events.isNotEmpty) ...[
                      if (acts.isNotEmpty) const SizedBox(height: 16),
                      SizedBox(
                        height: eventRowHeight(context),
                        child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, padding: side, children: [
                          for (final e in events.take(8))
                            Padding(padding: const EdgeInsets.only(right: 10), child: EventTile(event: e, onAsk: () => askFriendsForEvent(e, spot: store.spot(e.spotId), store: store))),
                        ]),
                      ),
                    ],
                  ]),
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: side,
                  child: DetailGrow(
                    show: _groups.isNotEmpty,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _heading(DaleIcons.groups, 'Gruppen für dich'),
                      const SizedBox(height: 10),
                      for (final g in _groups) Padding(padding: const EdgeInsets.only(bottom: 8), child: _groupRow(g)),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: LoclButton(label: 'Los geht\'s', expand: true, onPressed: widget.onDone),
          ),
        ]),
      ),
    );
  }
}

/// Belal 15.12.: "Freunde einladen" hing als pulsierende Pille allein über
/// der Überschrift. Jetzt eine ruhige Zeile im Inhalt, volle Breite.
class _InviteRow extends StatelessWidget {
  const _InviteRow();

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Freunde einladen',
        excludeSemantics: true,
        child: Material(
          color: LoclColors.pink.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => inviteToDale(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              child: Row(children: [
                const DaleIcon(DaleIcons.invite, size: 20, color: LoclColors.pink),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text('Freunde einladen', style: LoclType.textStrong.copyWith(fontSize: 15)),
                    Text('Zu zweit macht\'s mehr Spaß', style: LoclType.meta.copyWith(fontSize: 13)),
                  ]),
                ),
                const Icon(Icons.chevron_right_rounded, size: 20, color: LoclColors.pink),
              ]),
            ),
          ),
        ),
      );
}

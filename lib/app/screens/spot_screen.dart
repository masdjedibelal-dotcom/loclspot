import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'meetups_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../design/locl_design.dart';
import '../data/here.dart';
import '../data/live_now.dart';
import '../data/locl_store.dart';
import '../data/models.dart';
import '../data/spot_page_cache.dart';
import '../routes.dart';
import '../widgets/spot_map.dart' show spotIcon;
import '../widgets/invite.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/detail_parts.dart';
import '../widgets/home_parts.dart';
import '../widgets/meetup_card.dart' show startMeetup, MeetupRow;

/// Spot-Seite: Google-Details live, Momente der letzten 24 Stunden,
/// Events hier und wer von deinen Leuten schon da war.
class SpotScreen extends StatefulWidget {
  const SpotScreen({super.key, required this.spot});
  final LoclSpot spot;

  @override
  State<SpotScreen> createState() => _SpotScreenState();
}

class _SpotScreenState extends State<SpotScreen> {
  PlaceInfo? _full;
  List<LoclMoment> _moments = [];
  List<LoclEvent> _events = [];
  int _live = 0;
  int _coming = 0;
  List<(LoclPerson, DateTime)> _plans = [];
  bool _checkedIn = false;
  bool _dismissedHere = false;
  final _scroll = ScrollController();
  bool _collapsed = false;
  List<SpotVisit> _visits = [];

  @override
  void initState() {
    super.initState();
    // Paket 1: Schon gemerkte Daten (letzte 2 Min.) sofort zeigen.
    final known = SpotPageCache.peek(widget.spot.id);
    if (known != null) {
      _apply(known);
      _loading = false;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
    _scroll.addListener(() {
      // Ab hier liegt der große Titel unter der Leiste: kompakte Leiste mit Namen zeigen.
      final c = _scroll.offset > 120;
      if (c != _collapsed) setState(() => _collapsed = c);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Senior-Check 14.12.: Ohne Netz blieb die Seite ewig im Ladezustand.
  /// Nach 10 s ehrlich sagen, dass es nicht geklappt hat, mit "Nochmal".
  bool _failed = false;
  Future<void> _start() async {
    try {
      await _load().timeout(const Duration(seconds: 10));
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
    if (mounted && _loading) setState(() => _loading = false);
  }

  /// Belal 14.12.: beim Nachladen Platzhalter statt kurz leerer Abschnitte.
  bool _loading = true;

  void _apply(SpotPageData d) {
    _visits = d.visits;
    _moments = d.moments;
    _events = d.events;
    _live = d.stats.$1;
    _coming = d.stats.$2;
    _plans = d.plans;
  }

  bool _fresh = false;

  Future<void> _load() async {
    final store = context.store;
    final s = widget.spot;
    final results = await Future.wait<Object?>([
      store.loadFullInfo(s),
      store.ensureCovers([s]),
      SpotPageCache.load(store, s, fresh: _fresh),
    ]);
    if (!mounted) return;
    await afterRouteTransition(context);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _full = results[0] as PlaceInfo?;
      _apply(results[2] as SpotPageData);
    });
  }

  Future<void> _route() async {
    final s = widget.spot;
    final uri = _full?.mapsUri != null
        ? Uri.parse(_full!.mapsUri!)
        : Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(s.name)}${s.placeId.startsWith('spot:') ? '' : '&query_place_id=${s.placeId}'}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Nur wer wirklich in der Nähe ist (200 m), kann einchecken.
  bool get _near => (widget.spot.distanceKm ?? 99) <= 0.2;

  /// "Wer ist gerade hier": wer in den letzten 2 Stunden hier gepostet hat
  /// (öffentlich, weil vor Ort gepostet) und Freunde, die eingecheckt sind.
  /// Andere Check-ins nur als Zahl (Datenschutz).
  /// Google liefert manche Namen in GROSSBUCHSTABEN: dann normal schreiben.
  static String _niceName(String n) {
    final letters = n.replaceAll(RegExp(r'[^A-Za-zÄÖÜäöüß]'), '');
    if (letters.length < 4 || letters != letters.toUpperCase()) return n;
    return n.toLowerCase().split(' ').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');
  }


  List<LoclEvent> _spotEvents(LoclSpot s) {
    final out = <LoclEvent>[];
    for (final e in [...context.store.events.where((e) => e.spotId == s.id), ..._events]) {
      if (!out.any((x) => x.id == e.id)) out.add(e);
    }
    return out.take(3).toList();
  }

  /// Aktivitäten an diesem Ort, egal ob die Seite aus Feed oder Karte kommt
  /// (nicht nur die im 3-km-Umkreis geladenen).
  List<LoclMeetup> _spotMeetups(LoclSpot s) {
    final store = context.store;
    final seen = <String>{};
    return [
      for (final m in [...store.meetups, ...store.allMeetups])
        if (m.spotId == s.id && seen.add(m.id)) m,
    ];
  }

  /// K11: Punkt + kurze Zeit: grün "offen bis 22 Uhr", grau "öffnet 9 Uhr" /
  /// "öffnet Mo 9 Uhr" / "öffnet morgen 9 Uhr" (Simulator-Test 14.12.: "ab 20" war unklar).
  (bool, String)? _openStatus(PlaceInfo? info, List<String> hours) {
    final open = info?.openNow;
    if (open == null) return null;
    final now = context.store.now;
    // OSM-Öffnungszeiten (seit 15.12.): nächste Schließ-/Öffnungszeit direkt.
    if (info!.osmHours != null) {
      String hm(DateTime t) => t.minute == 0 ? '${t.hour}' : '${t.hour}:${t.minute.toString().padLeft(2, '0')}';
      if (open) {
        final c = info.closesAt?.toLocal();
        return (true, c == null ? 'Rund um die Uhr' : 'offen bis ${hm(c)} Uhr');
      }
      final o = info.opensAt?.toLocal();
      if (o == null) return (false, 'Geschlossen');
      final days = DateTime(o.year, o.month, o.day).difference(DateTime(now.year, now.month, now.day)).inDays;
      return (false, days <= 0 ? 'öffnet ${hm(o)} Uhr' : days == 1 ? 'öffnet morgen ${hm(o)} Uhr' : 'öffnet ${_weekday(o.weekday)} ${hm(o)} Uhr');
    }
    String? range(int weekday) {
      if (hours.length != 7) return null;
      final l = hours[(weekday - 1) % 7];
      final i = l.indexOf(':');
      return i < 0 ? null : l.substring(i + 1).trim();
    }
    final times = RegExp(r'(\d{1,2}):(\d{2})');
    String short(RegExpMatch m) => m.group(2) == '00' ? '${int.parse(m.group(1)!)}' : '${int.parse(m.group(1)!)}:${m.group(2)}';
    final today = range(now.weekday);
    if (open) {
      if (today == null) return (true, 'Offen');
      if (today.toLowerCase().contains('24')) return (true, 'Rund um die Uhr');
      final all = times.allMatches(today).toList();
      return (true, all.isEmpty ? 'Offen' : 'offen bis ${short(all.last)} Uhr');
    }
    if (today != null) {
      for (final m in times.allMatches(today)) {
        final t = DateTime(now.year, now.month, now.day, int.parse(m.group(1)!), int.parse(m.group(2)!));
        if (t.isAfter(now)) return (false, 'öffnet ${short(m)} Uhr');
      }
    }
    for (var d = 1; d <= 6; d++) {
      final r = range(now.weekday + d);
      final m = r == null ? null : times.firstMatch(r);
      if (m != null) return (false, d == 1 ? 'öffnet morgen ${short(m)} Uhr' : 'öffnet ${_weekday(now.weekday + d)} ${short(m)} Uhr');
    }
    return (false, 'Geschlossen');
  }

  static String _weekday(int d) => const ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'][(d - 1) % 7];

  Future<void> _checkIn() async {
    if (!await ensureSignedIn(context)) return;
    if (!mounted) return;
    try {
      await context.store.checkInHere(widget.spot);
      SpotPageCache.forget(widget.spot.id);
      if (!mounted) return;
      setState(() { _checkedIn = true; _live += 1; });
      HapticFeedback.mediumImpact();
      unawaited(HereService.offerAfterCheckIn(context, context.store));
    } catch (e) {
      if (mounted) showLoclSnack(context, errorText(e));
    }
  }

  String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final s = widget.spot;
    final info = _full ?? s.info;
    final hours = info?.hours ?? const <String>[];
    final status = _openStatus(info, hours);
    final live = LiveNow.of(store);
    final (bg, fg) = placeColors(s.category);
    final present = live.count(s.id) > _live ? live.count(s.id) : _live;
    final crowd = crowdWord(present, growing: live.growing(s.id));
    final facts = <String>[
      s.categoryLabel,
      if (s.distanceText.isNotEmpty) s.distanceText,
      if ((s.distanceKm ?? 99) < 3) walkText(s.distanceKm),
    ];
    // Belal 14.12. (Build 72): solange die Seite lädt, schon die Momente zeigen,
    // die die App von diesem Ort kennt (Home/Karte), statt Kacheln, die wieder verschwinden.
    // Paket 1: Gemerkte Liste plus was der Store neu kennt (z. B. eigener Moment).
    final moments = <LoclMoment>[];
    for (final m in [..._moments, ...(store.momentsBySpot[s.id] ?? const <LoclMoment>[])]) {
      if (!moments.any((x) => x.id == m.id)) moments.add(m);
    }
    moments.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    // Wer ist hier: Freunde zuerst, dann wer in den letzten 2 Std. hier gepostet hat.
    final now = store.now;
    final friends = live.friends[s.id] ?? const <LoclPerson>[];
    final people = <LoclPerson>[...friends];
    for (final p in live.people[s.id] ?? const <LoclPerson>[]) {
      if (p.id != store.userId && !people.any((x) => x.id == p.id)) people.add(p);
    }
    for (final m in moments) {
      if (now.difference(m.createdAt).inMinutes < 120 && !people.any((p) => p.id == m.author.id)) people.add(m.author);
    }
    final total = present > people.length ? present : people.length;
    // Leute, die hier waren: Freunde mit Besuch, dann wer heute hier gepostet hat.
    final been = <LoclPerson>[];
    for (final p in [for (final v in _visits) v.person, for (final m in moments) m.author]) {
      if (p.id != store.userId && !people.any((x) => x.id == p.id) && !been.any((x) => x.id == p.id)) been.add(p);
    }
    final named = friends.isNotEmpty ? friends : people;
    final hereLine = named.isEmpty
        ? (total == 0 ? null : (total == 1 ? '1 Person hier' : '$total hier'))
        : '${named.take(2).map((p) => p.firstName).join(' und ')} ${named.length == 1 ? 'ist' : 'sind'} hier';
    final acts = _spotMeetups(s).where((m) => !m.isFull && (m.startsAt == null || m.startsAt!.isAfter(now.subtract(const Duration(hours: 1))))).toList()
      ..sort((a, b) => live.rankMeetup(b).compareTo(live.rankMeetup(a)));
    Widget heading(String t, {Widget? trailing, String? note, IconData? icon}) => DetailHeading(t, icon: icon, note: note, trailing: trailing);

    // Belal 13.12.: mehr Struktur, ruhiger. Großes Ortsfoto oben, Name darauf,
    // darunter Fakten als Symbol-Chips und "wer ist hier" als eigene Karte.
    final cover = store.coverFor(s) ?? moments.where((m) => m.mediaUrl != null && !m.isVideo).firstOrNull?.mediaUrl;
    Widget chip(IconData icon, String text, {Color? color}) => DetailChip(icon, text, color: color);
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: Stack(children: [
       ListView(controller: _scroll, padding: EdgeInsets.zero, children: [
        DetailCover(
          title: _niceName(s.name),
          image: cover,
          color: bg,
          placeholder: Align(alignment: const Alignment(0.8, 0.1), child: DaleIcon(spotIcon(s), size: 120, color: fg.withValues(alpha: 0.18))),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          // Paket 1: eine Zeile, die seitlich wischt. Vorher sprang die Seite,
          // wenn "Offen" zu "offen bis 18 Uhr" wurde und in die 2. Zeile rutschte.
          child: SingleChildScrollView(
           scrollDirection: Axis.horizontal,
           clipBehavior: Clip.none,
           child: Row(children: [
            for (final w in <Widget>[
            chip(spotIcon(s), s.categoryLabel, color: fg),
            if (facts.length > 1)
              chip((s.distanceKm ?? 99) < 3 ? DaleIcons.walk : DaleIcons.near,
                  s.distanceText),
            // Belal 16.12.: Kennzahlen, jede erst ab 10.
            if (store.itemStatsOf('spot', s.id).$1 >= LoclStore.statsMin)
              chip(Icons.bookmark_rounded, '${store.itemStatsOf('spot', s.id).$1}× gespeichert'),
            if (store.itemStatsOf('spot', s.id).$2 >= LoclStore.statsMin)
              chip(Icons.send_rounded, '${store.itemStatsOf('spot', s.id).$2}× empfohlen'),
            if (status != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: status.$1 ? const Color(0xFF2FA36B) : const Color(0xFFA6A6A6))),
                  const SizedBox(width: 6),
                  Text(status.$2,
                      style: LoclType.meta.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700, color: status.$1 ? const Color(0xFF2F6B4F) : LoclColors.grey)),
                ]),
              ),
            if (crowd != null) chip(DaleIcons.crowd, crowd, color: const Color(0xFFB4501E)),
            ]) Padding(padding: const EdgeInsets.only(right: 8), child: w),
          ])),
        ),
        // Belal 14.12.: Leute hier wie auf der Aktivitätsseite: Bild + Name.
        DetailGrow(
          show: hereLine != null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const LiveDot(size: 9, gradient: true),
                const SizedBox(width: 8),
                Expanded(child: Text(people.isEmpty ? hereLine ?? '' : 'Gerade hier', style: LoclType.heading.copyWith(fontSize: 18))),
                if (people.isNotEmpty) Text(total == 1 ? '1 Person' : '$total Leute', style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
              ]),
              if (people.isNotEmpty) ...[
                const SizedBox(height: 12),
                DetailPeople(people: people, following: store.following, meId: store.userId, more: total > people.length && people.length < 20 ? total - people.length : 0),
              ],
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Automatisch: wer gerade hier ist, wird gefragt.
            if (_near && !_checkedIn && !_dismissedHere && store.mayAskHere(s.id) && !store.hasVisitedToday(s.id)) ...[
              const SizedBox(height: 14),
              SoftCard(
                color: LoclColors.cream,
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(children: [
                  Icon(Icons.where_to_vote_rounded, color: LoclColors.ink),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Bist du gerade hier?', style: LoclType.textStrong)),
                  TextButton(
                      onPressed: () {
                        store.declineHere(s.id);
                        setState(() => _dismissedHere = true);
                      },
                      child: Text('Nein', style: LoclType.textStrong.copyWith(color: LoclColors.grey))),
                  LoclButton(label: 'Ja', height: 36, variant: LoclButtonVariant.dark, onPressed: _checkIn),
                ]),
              ),
            ],
            if (_failed) ...[
              const SizedBox(height: 14),
              DetailEmptyAction('Keine Verbindung.', link: 'Nochmal versuchen', onTap: () {
                setState(() {
                  _failed = false;
                  _loading = true;
                });
                _fresh = true;
                _start();
              }),
            ],
            // Live von hier: große Moment-Kacheln.
            heading('Live von hier', icon: DaleIcons.live, note: moments.isEmpty ? null : '${moments.length == 1 ? '1 Moment' : '${moments.length} Momente'} · letzte 24 Std.'),
            // Belal 14.12. (Build 72): keine großen Platzhalter-Kacheln mehr, die
            // dann zu "Heute noch keine Momente" zusammenfallen. Beim Laden nur
            // eine ruhige Zeile in Höhe des Leer-Satzes, danach weich überblenden.
            LoadReveal(
              loading: _loading && moments.isEmpty,
              child: moments.isEmpty
                  ? DetailEmptyAction('Heute noch keine Momente.', link: 'Moment posten', main: false, onTap: () => LoclRoutes.postMoment(context, spot: s))
                  : SizedBox(
                      height: 210,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        clipBehavior: Clip.none,
                        children: [
                          for (final (i, m) in moments.indexed)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: _MomentTile(moment: m, now: now, fallback: bg, onTap: () => LoclRoutes.moments(context, [s.id], start: i)),
                            ),
                        ],
                      ),
                    ),
            ),
            // Aktivitäten hier. Belal 17.12.: leer kein schwebendes Plus mehr
            // (doppelt zum Link), mit Aktivitäten nur ein leises Plus.
            heading(acts.isEmpty ? 'Aktivitäten hier' : '${acts.length} ${acts.length == 1 ? 'Aktivität' : 'Aktivitäten'} hier',
                icon: DaleIcons.activity, trailing: acts.isEmpty ? null : StartPlusButton(spot: s, size: 32, soft: true)),
            if (acts.isEmpty)
              DetailEmptyAction('Noch keine Aktivitäten.', link: 'Aktivität starten', onTap: () => startMeetup(context, s))
            else ...[
              MeetupRow(
                  meetups: acts,
                  padding: EdgeInsets.zero,
                  onAll: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MeetupsScreen(spot: s)))),
            ],
            // Wer gleich kommt (Namen nur bei Freunden).
            DetailGrow(
              show: _plans.isNotEmpty || _coming > 0,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              heading('Kommen gleich', icon: DaleIcons.clock),
              if (_coming > _plans.length)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                      _plans.isEmpty
                          ? '${_coming == 1 ? '1 Person kommt' : '$_coming Leute kommen'} gleich vorbei'
                          : '+ ${_coming - _plans.length} weitere kommen gleich vorbei',
                      style: LoclType.meta.copyWith(fontSize: 14)),
                ),
              for (final p in _plans)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    personAvatarOf(p.$1, size: 34),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${p.$1.firstName} kommt um ${_hm(p.$2)}', style: LoclType.textStrong.copyWith(fontWeight: FontWeight.w600, fontSize: 14))),
                  ]),
                ),
              ]),
            ),
            DetailGrow(
              show: _spotEvents(s).isNotEmpty,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              heading('Events hier', icon: Icons.star_rounded),
              for (final e in _spotEvents(s))
                Padding(padding: const EdgeInsets.only(bottom: 8), child: EventCard(event: e, spot: s, going: store.isGoing(e.id), live: e.isLive(store.now))),
              ]),
            ),
            // Belal 14.12.: statt Gruppen die Leute, die hier waren.
            DetailGrow(
              show: been.isNotEmpty,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                heading('Leute waren hier', icon: DaleIcons.friends),
                DetailPeople(people: been, following: store.following, meId: store.userId),
              ]),
            ),
            if (info?.address != null || info?.shortAddress != null) ...[
              const SizedBox(height: 18),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _route,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    DaleIcon(DaleIcons.place, size: 18, color: LoclColors.grey),
                    const SizedBox(width: 10),
                    Expanded(child: Text(info!.address ?? info.shortAddress!, style: LoclType.meta.copyWith(fontSize: 13))),
                  ]),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Center(
              child: GoogleAttribution(
                osm: s.info?.fromOsm == true || s.photo != null,
                // Nur nennen, wenn das Titelbild wirklich das eigene Foto ist.
                photo: cover != null && cover == s.photo?.url ? s.photo : null,
                onPhotoTap: () {
                  final uri = Uri.tryParse(s.photo?.page ?? '');
                  if (uri != null && uri.scheme == 'https') launchUrl(uri, mode: LaunchMode.externalApplication);
                },
              ),
            ),
          ]),
        ),
      ]),
       DetailTopBar(scrolled: _collapsed, actions: [
         DetailTopButton(DaleIcons.route, 'Route', _route),
         DetailTopButton(askFriendsIcon, askFriendsLabel, () => inviteFriends(context, s)),
       ]),
      ]),
    );
  }
}

/// Moment-Kachel "Live von hier" (130 x 210): Bild, wer und wann, Text.
class _MomentTile extends StatelessWidget {
  const _MomentTile({required this.moment, required this.now, required this.fallback, required this.onTap});
  final LoclMoment moment;
  final DateTime now;
  final Color fallback;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = moment;
    return Pressable(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          width: 130,
          height: 210,
          child: Stack(fit: StackFit.expand, children: [
            Container(color: fallback),
            if (m.mediaUrl != null && !m.isVideo) NetImage(m.mediaUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
            if (m.isVideo) const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 36)),
            Positioned(
              left: 8,
              top: 8,
              child: Row(children: [
                personAvatarOf(m.author, size: 26, ring: true),
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(8)),
                  child: Text(m.agoText(now), style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFF111111))),
                ),
              ]),
            ),
            if ((m.caption ?? '').isNotEmpty)
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(10)),
                  child: Text(m.caption!, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF111111))),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

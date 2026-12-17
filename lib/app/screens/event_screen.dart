import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/detail_parts.dart';
import '../widgets/home_parts.dart' show StartPlusButton, askFriendsIcon, askFriendsLabel;
import '../widgets/meetup_card.dart';
import '../widgets/invite.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Ein Event: wann, wo, wer kommt, zusagen.
class EventScreen extends StatefulWidget {
  const EventScreen({super.key, required this.event});
  final LoclEvent event;

  @override
  State<EventScreen> createState() => _EventScreenState();
}

class _EventScreenState extends State<EventScreen> {
  late LoclEvent _event = widget.event;
  LoclSpot? _spot;
  List<LoclPerson> _people = [];
  bool _busy = false;
  bool _loading = true; // Belal 14.12.: Platzhalter statt kurz leer
  final _scroll = ScrollController();
  bool _scrolled = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final v = _scroll.offset > 120;
      if (v != _scrolled) setState(() => _scrolled = v);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _load().catchError((_) {}).whenComplete(() {
          if (mounted && _loading) setState(() => _loading = false);
        }));
  }

  Future<void> _load() async {
    final store = context.store;
    // Alles parallel statt nacheinander: kürzer im Ladezustand.
    final r = await Future.wait<Object?>([
      store.fetchSpots([_event.spotId]),
      store.api.attendees(_event.id).catchError((_) => <LoclPerson>[]),
      store.api.event(_event.id).catchError((_) => null),
    ]);
    if (!mounted) return;
    // Paket 1: erst nach dem Hereinfahren zeigen, nichts springt in der Animation.
    await afterRouteTransition(context);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _spot = (r[0] as List<LoclSpot>).firstOrNull;
      _people = r[1] as List<LoclPerson>;
      if (r[2] case final LoclEvent fresh) _event = fresh;
    });
    // Belal 15.12.: ohne eigenes Event-Bild das Foto des Ortes zeigen
    // (wie auf den Event-Kacheln). Titelbild einmal pro Sitzung, meist schon da.
    final sp = _spot ?? store.spot(_event.spotId);
    if (_event.imageUrl == null && sp != null && store.coverFor(sp) == null) {
      await store.ensureCovers([sp]);
      if (mounted) setState(() {});
    }
  }

  Future<void> _toggle({bool interested = false}) async {
    if (!await ensureSignedIn(context)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    HapticFeedback.lightImpact();
    try {
      final store = context.store;
      interested ? await store.toggleInterested(_event) : await store.toggleGoing(_event);
      await _load();
    } catch (e) {
      if (mounted) showLoclSnack(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openTickets() async {
    final u = Uri.tryParse(_event.ticketUrl ?? '');
    if (u == null) return;
    if (!await launchUrl(u, mode: LaunchMode.externalApplication) && mounted) {
      showLoclSnack(context, 'Link öffnen hat nicht geklappt.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final going = store.isGoing(_event.id);
    final interested = store.isInterested(_event.id);
    // Ort sofort aus dem Speicher, damit Farbe und Ort-Chip nicht nachspringen.
    final spot = _spot ?? store.spot(_event.spotId);
    final color = spot?.mood.color ?? LoclColors.violet;
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: Stack(children: [
        // Belal 14.12.: gleicher Aufbau wie Orts- und Aktivitätsseite.
        ListView(controller: _scroll, padding: EdgeInsets.zero, children: [
          DetailCover(
            title: _event.title,
            // Eigenes Event-Bild, sonst das Foto des Ortes (Belal 15.12.).
            image: _event.imageUrl ?? (spot == null ? null : store.coverFor(spot)),
            color: color,
            badge: _event.isLive(store.now) ? 'Läuft gerade' : null,
            kicker: _event.isOfficial
                ? [if (_event.categoryLabel != null) _event.categoryLabel!, _event.source == 'dale' ? 'dale-Tipp' : 'Offizielles Event'].join(' · ')
                : null,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                DetailChip(DaleIcons.clock, _event.headlineOn(store.now)),
                if (spot != null) DetailChip(DaleIcons.place, spot.name, onTap: () => LoclRoutes.spot(context, spot)),
                if (spot?.distanceKm != null) DetailChip(DaleIcons.walk, reachText(spot!.distanceKm)),
                if (_event.priceText != null) DetailChip(Icons.euro_rounded, _event.priceText!),
              ]),
              if (_event.description != null) ...[
                const SizedBox(height: 16),
                Text(_event.description!, style: LoclType.text),
              ],
              if (_event.host != null) ...[
                const SizedBox(height: 12),
                Row(children: [
                  personAvatarOf(_event.host!, size: 30),
                  const SizedBox(width: 8),
                  Text('Geplant von ${_event.host!.displayName}', style: LoclType.meta.copyWith(fontSize: 14)),
                ]),
              ],
              if (_event.groupName != null) ...[
                const SizedBox(height: 10),
                Text('Gruppe: ${_event.groupName}', style: LoclType.textStrong),
              ],
              if (_event.ticketUrl != null) ...[
                const SizedBox(height: 14),
                SoftCard(
                  color: LoclColors.cream,
                  onTap: _openTickets,
                  child: Row(children: [
                    Icon(_event.sellsTickets ? Icons.confirmation_number_outlined : Icons.info_outline_rounded),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_event.sellsTickets ? 'Tickets' : 'Mehr Infos', style: LoclType.card.copyWith(fontSize: 16)),
                        Text('bei ${_event.sourceLabel}', style: LoclType.meta),
                      ]),
                    ),
                    const Icon(Icons.open_in_new_rounded, size: 20),
                  ]),
                ),
              ],
              // Wer hingeht.
              DetailHeading(
                _event.going == 0 ? 'Noch keine Zusagen' : '${_event.going} gehen hin',
                icon: DaleIcons.friends,
                note: _event.interested > 0 ? '${_event.interested} interessiert' : null,
              ),
              // Build 72: Platzhalter-Kreise nur, wenn schon klar ist, dass jemand hingeht.
              LoadReveal(
                loading: _loading && _people.isEmpty && _event.going > 0,
                placeholder: DetailPeopleSkeleton(count: _event.going.clamp(1, 5)),
                child: _people.isEmpty
                    ? const SizedBox(width: double.infinity)
                    : DetailPeople(
                        people: _people,
                        following: store.following,
                        meId: store.userId,
                        more: _event.going > _people.length ? _event.going - _people.length : 0,
                      ),
              ),
              // Aktivitäten zu diesem Event (von Leuten, getrennt vom offiziellen Event).
              Builder(builder: (context) {
                final gesuche = store.meetups.where((m) => m.eventId == _event.id).toList();
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  DetailHeading(gesuche.isEmpty ? 'Aktivitäten' : '${gesuche.length} ${gesuche.length == 1 ? 'Aktivität' : 'Aktivitäten'}',
                      icon: DaleIcons.activity, trailing: gesuche.isEmpty ? null : StartPlusButton(spot: spot, event: _event, size: 32, soft: true)),
                  // Aktivitäten kommen aus dem Speicher, nicht aus dem Laden:
                  // sofort zeigen (Build 72: Platzhalter fielen hier zu "noch niemand" zusammen).
                  if (gesuche.isEmpty)
                    DetailEmptyAction('Noch niemand sucht Begleitung.', link: 'Aktivität starten', onTap: () => startMeetup(context, store.spot(_event.spotId), event: _event))
                  else
                    MeetupRow(meetups: gesuche, padding: EdgeInsets.zero),
                ]);
              }),
            ]),
          ),
        ]),
        DetailTopBar(scrolled: _scrolled),
        Positioned(
          left: 16, right: 16, bottom: MediaQuery.paddingOf(context).bottom + 16,
          child: Row(children: [
            Expanded(
              child: LoclButton(
                label: 'Interessiert',
                icon: interested ? Icons.star_rounded : Icons.star_outline_rounded,
                variant: LoclButtonVariant.soft,
                expand: true,
                onPressed: _busy ? null : () => _toggle(interested: true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: LoclButton(
                label: going ? 'Dabei ✓' : 'Bin dabei',
                variant: going ? LoclButtonVariant.success : LoclButtonVariant.primary,
                expand: true,
                onPressed: _busy ? null : _toggle,
              ),
            ),
            if (spot != null) ...[
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: askFriendsLabel,
                child: Material(
                  color: LoclColors.lilac,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => inviteFriends(context, spot, what: _event.title, at: _event.isMultiDay ? null : _event.start),
                    child: SizedBox(width: 52, height: 52, child: DaleIcon(askFriendsIcon, size: 20, color: LoclColors.ink)),
                  ),
                ),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/avatar_stack.dart';
import '../widgets/common.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load().catchError((_) {}).whenComplete(() {
          if (mounted && _loading) setState(() => _loading = false);
        }));
  }

  Future<void> _load() async {
    final store = context.store;
    final spots = await store.fetchSpots([_event.spotId]);
    final people = await store.api.attendees(_event.id).catchError((_) => <LoclPerson>[]);
    final fresh = await store.api.event(_event.id).catchError((_) => null);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _spot = spots.firstOrNull;
      _people = people;
      if (fresh != null) _event = fresh;
    });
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

  Color _onHead(Color color) => _event.imageUrl != null ? LoclColors.pureWhite : LoclColors.onColor(color);

  Future<void> _openTickets() async {
    final u = Uri.tryParse(_event.ticketUrl ?? '');
    if (u == null) return;
    if (!await launchUrl(u, mode: LaunchMode.externalApplication) && mounted) {
      showLoclSnack(context, 'Link ließ sich nicht öffnen.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final going = store.isGoing(_event.id);
    final interested = store.isInterested(_event.id);
    final spot = _spot;
    final color = spot?.mood.color ?? LoclColors.violet;
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: Stack(children: [
        ListView(padding: EdgeInsets.zero, children: [
          Container(
            decoration: BoxDecoration(
              color: _event.imageUrl != null ? Colors.black : color,
              image: _event.imageUrl != null
                  ? DecorationImage(
                      image: NetworkImage(_event.imageUrl!),
                      fit: BoxFit.cover,
                      colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: 0.45), BlendMode.darken),
                    )
                  : null,
            ),
            padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + (_event.imageUrl != null ? 150 : 70), 20, 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (_event.isOfficial)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    [if (_event.categoryLabel != null) _event.categoryLabel!, _event.source == 'dale' ? 'dale-Tipp' : 'Offizielles Event'].join(' · ').toUpperCase(),
                    style: LoclType.meta.copyWith(color: _onHead(color), fontWeight: FontWeight.w800, letterSpacing: 0.6),
                  ),
                ),
              if (_event.isLive(store.now))
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(999)),
                  child: Text('Läuft gerade', style: LoclType.meta.copyWith(color: LoclColors.pink, fontWeight: FontWeight.w800)),
                ),
              Text(_event.title, style: LoclType.title.copyWith(color: _onHead(color))),
              const SizedBox(height: 8),
              Text(_event.headlineOn(store.now),
                  style: LoclType.textStrong.copyWith(color: _onHead(color))),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 120),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (spot != null)
                SoftCard(
                  color: LoclColors.cream,
                  onTap: () => LoclRoutes.spot(context, spot),
                  child: Row(children: [
                    const DaleIcon(DaleIcons.place),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(spot.name, style: LoclType.card.copyWith(fontSize: 16)),
                        Text(spot.meta, style: LoclType.meta),
                      ]),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ]),
                ),
              if (_event.ticketUrl != null) ...[
                const SizedBox(height: 10),
                SoftCard(
                  color: LoclColors.lilac,
                  onTap: _openTickets,
                  child: Row(children: [
                    Icon(_event.sellsTickets ? Icons.confirmation_number_outlined : Icons.info_outline_rounded),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_event.sellsTickets ? 'Tickets' : 'Mehr Infos', style: LoclType.card.copyWith(fontSize: 16)),
                        Text([if (_event.priceText != null) _event.priceText!, 'bei ${_event.sourceLabel}'].join(' · '), style: LoclType.meta),
                      ]),
                    ),
                    const Icon(Icons.open_in_new_rounded, size: 20),
                  ]),
                ),
              ],
              if (_event.groupName != null) ...[
                const SizedBox(height: 10),
                Text('Gruppe: ${_event.groupName}', style: LoclType.textStrong),
              ],
              if (_event.host != null) ...[
                const SizedBox(height: 10),
                Row(children: [
                  personAvatarOf(_event.host!, size: 30),
                  const SizedBox(width: 8),
                  Text('Geplant von ${_event.host!.displayName}', style: LoclType.meta.copyWith(fontSize: 14)),
                ]),
              ],
              if (_event.description != null) ...[
                const SizedBox(height: 14),
                Text(_event.description!, style: LoclType.text),
              ],
              if (_event.attribution != null) ...[
                const SizedBox(height: 10),
                Text(_event.attribution!, style: LoclType.meta.copyWith(fontSize: 11)),
              ],
              const SizedBox(height: 18),
              // Gesuche zu diesem Event (von Leuten, getrennt vom offiziellen Event).
              Row(children: [
                const Expanded(child: LoclSectionLabel('Aktivitäten')),
                TextButton(
                  onPressed: () => startMeetup(context, store.spot(_event.spotId), event: _event),
                  child: Text('+ Aktivität starten', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 14)),
                ),
              ]),
              Builder(builder: (context) {
                final gesuche = store.meetups.where((m) => m.eventId == _event.id).toList();
                if (gesuche.isEmpty && _loading) return const SkeletonList(count: 2, padding: EdgeInsets.zero);
                if (gesuche.isEmpty) {
                  return const EmptyLine('Noch keine Aktivität zu diesem Event');
                }
                return Column(children: [
                  for (final m in gesuche) Padding(padding: const EdgeInsets.only(bottom: 8), child: MeetupCard(meetup: m, showSpot: false, width: null)),
                ]);
              }),
              const SizedBox(height: 18),
              LoclSectionLabel(_event.going == 0 ? 'Noch keine Zusagen' : '${_event.going} gehen hin'),
              if (_event.interested > 0)
                Padding(padding: const EdgeInsets.only(top: 2), child: Text('${_event.interested} interessiert', style: LoclType.meta)),
              const SizedBox(height: 8),
              if (_people.isNotEmpty)
                AvatarStack(
                  people: _people,
                  total: _event.going > _people.length ? _event.going : _people.length,
                  size: 38,
                  suffix: 'Alle ansehen',
                  onTap: () => showPeopleSheet(context, title: 'Dabei', people: _people),
                ),
            ]),
          ),
        ]),
        SafeArea(child: const Padding(padding: EdgeInsets.fromLTRB(14, 8, 14, 0), child: BackButtonRound(glass: true))),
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
                label: 'Freunde einladen',
                child: Material(
                  color: LoclColors.lilac,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => inviteFriends(context, spot, what: _event.title, at: _event.start),
                    child: SizedBox(width: 52, height: 52, child: DaleIcon(DaleIcons.invite, size: 20, color: LoclColors.ink)),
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

import 'dart:async';
import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/auth_gate.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';

/// Eine Gruppe: Infos, Beitreten, Events der Gruppe.
class GroupScreen extends StatefulWidget {
  const GroupScreen({super.key, required this.group});
  final LoclGroup group;

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> {
  late LoclGroup _group = widget.group;
  List<LoclEvent> _events = [];
  List<ChatMessage> _chat = [];
  List<(LoclSpot, int)> _places = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final store = context.store;
    try {
      final g = await store.api.group(_group.id);
      final ev = await store.api.eventsForGroup(_group.id);
      final chat = store.isMember(_group.id) ? await store.api.groupMessages(_group.id).catchError((_) => <ChatMessage>[]) : <ChatMessage>[];
      await store.fetchSpots(ev.map((e) => e.spotId).toList());
      await store.ensureInfo([for (final e in ev) if (store.spot(e.spotId) != null) store.spot(e.spotId)!]);
      // "Ihre Orte": wo Mitglieder oft sind, plus Spots ihrer Gesuche.
      final gs = await store.api.groupSpots(_group.id).catchError((_) => <(String, int)>[]);
      final ids = [for (final r in gs) r.$1, for (final m in store.meetupsForGroup(_group)) if (m.spotId != null) m.spotId!];
      await store.fetchSpots(ids.toSet().toList());
      final places = <(LoclSpot, int)>[];
      for (final r in gs) {
        if (store.spot(r.$1) case final sp?) places.add((sp, r.$2));
      }
      for (final m in store.meetupsForGroup(_group)) {
        final sp = m.spotId == null ? null : store.spot(m.spotId!);
        if (sp != null && !places.any((p) => p.$1.id == sp.id)) places.add((sp, 0));
      }
      await store.ensureInfo(places.map((p) => p.$1).toList());
      unawaited(store.ensureCovers(places.map((p) => p.$1).toList()));
      if (!mounted) return;
      setState(() {
        if (g != null) _group = g;
        _events = ev;
        _chat = chat;
        _places = places;
      });
    } catch (_) {
      // Offline: zeigen, was wir haben.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle() async {
    if (!await ensureSignedIn(context, reason: 'Melde dich an, um beizutreten.')) return;
    if (!mounted) return;
    await context.store.toggleMember(_group);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final member = store.isMember(_group.id);
    final c = _group.color;
    final on = _group.coverUrl != null ? Colors.white : LoclColors.onColor(c);
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: Stack(children: [
        ListView(padding: EdgeInsets.zero, children: [
          Container(
            decoration: BoxDecoration(
              color: c,
              image: _group.coverUrl == null
                  ? null
                  : DecorationImage(
                      image: NetworkImage(_group.coverUrl!),
                      fit: BoxFit.cover,
                      colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: 0.45), BlendMode.darken),
                      onError: (_, __) {},
                    ),
            ),
            padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + (_group.coverUrl == null ? 62 : 150), 20, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: Text(_group.name, style: LoclType.title.copyWith(fontSize: 28, color: on))),
                GestureDetector(
                  onTap: _toggle,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: member ? Colors.white.withValues(alpha: 0.85) : LoclColors.ink,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(member ? 'Mitglied ✓' : 'Beitreten',
                        style: LoclType.textStrong.copyWith(fontSize: 13, color: member ? LoclColors.ink : Colors.white)),
                  ),
                ),
              ]),
              const SizedBox(height: 4),
              Text('${_group.memberCount} Mitglieder${_group.about != null && _group.about!.isNotEmpty ? ' · ${_group.about}' : ''}',
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: LoclType.meta.copyWith(fontSize: 13, color: on)),
            ]),
          ),
          if (_events.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(children: [
                const Icon(Icons.push_pin_rounded, size: 16, color: LoclColors.pink),
                const SizedBox(width: 6),
                const Expanded(child: LoclSectionLabel('Angepinnt: Treffen')),
                Text('${_events.length}', style: LoclType.meta),
              ]),
            ),
            SwipeCards(
              count: _events.length,
              height: 150,
              fraction: 0.88,
              itemBuilder: (_, i) => EventCard(event: _events[i], spot: store.spot(_events[i].spotId), going: store.isGoing(_events[i].id), live: _events[i].isLive(store.now)),
            ),
          ],
          // Gesuche dieser Gruppe (z. B. Tennispartner gesucht), Ort und Zeit optional.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 4),
            child: Row(children: [
              const Expanded(child: LoclSectionLabel('Aktivitäten')),
              TextButton(
                onPressed: () => startMeetupAnywhere(context, group: member ? _group : null),
                child: Text('+ Starten', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 14)),
              ),
            ]),
          ),
          Builder(builder: (context) {
            final gesuche = store.meetupsForGroup(_group);
            if (gesuche.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('Noch keine Aktivitäten. Starte z. B. ein Training oder das nächste Treffen.', style: LoclType.meta),
              );
            }
            return SizedBox(
              height: 188,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final m in gesuche) Padding(padding: const EdgeInsets.only(right: 10), child: Align(alignment: Alignment.topLeft, child: MeetupMini(meetup: m))),
                ],
              ),
            );
          }),
          if (_places.isNotEmpty) ...[
            const Padding(padding: EdgeInsets.fromLTRB(16, 18, 16, 8), child: LoclSectionLabel('Ihre Orte')),
            SizedBox(
              height: 150,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final (sp, n) in _places.where((p) => p.$1.hasName).take(10))
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Pressable(
                        onTap: () => LoclRoutes.spot(context, sp),
                        child: SizedBox(
                          width: 130,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Container(
                              height: 96, width: 130, clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(color: sp.mood.color, borderRadius: BorderRadius.circular(16)),
                              child: store.coverFor(sp) == null ? null : Image.network(store.coverFor(sp)!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                            ),
                            const SizedBox(height: 6),
                            Text(sp.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 14)),
                            Text(n > 0 ? '$n Mitglieder waren hier' : sp.categoryLabel, maxLines: 1, style: LoclType.meta),
                          ]),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
            child: Row(children: [
              const Expanded(child: LoclSectionLabel('Chat · letzte 6 Stunden')),
              if (member)
                TextButton(
                  onPressed: () async {
                    await LoclRoutes.groupChat(context, _group);
                    _load();
                  },
                  child: Text('Alle', style: LoclType.textStrong.copyWith(color: LoclColors.pink, fontSize: 14)),
                ),
            ]),
          ),
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(color: LoclColors.pink))),
          if (!_loading && !member)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SoftCard(
                child: Text('Tritt bei, um mitzulesen und mitzureden. Nachrichten verschwinden nach 6 Stunden, es bleibt also immer frisch.',
                    style: LoclType.text.copyWith(fontSize: 14)),
              ),
            ),
          if (!_loading && member && _chat.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text('Gerade ist es ruhig. Schreib die erste Nachricht.', style: LoclType.meta)),
          if (member)
            for (final m in _chat.length > 12 ? _chat.sublist(_chat.length - 12) : _chat)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  personAvatarOf(m.sender, size: 30),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: m.sender.id == store.userId ? LoclColors.lilac : LoclColors.cream, borderRadius: BorderRadius.circular(16)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(m.sender.firstName, style: LoclType.meta.copyWith(fontWeight: FontWeight.w800, color: LoclColors.ink, fontSize: 12)),
                        Text(m.body, style: LoclType.text.copyWith(fontSize: 14)),
                      ]),
                    ),
                  ),
                ]),
              ),
          const SizedBox(height: 120),
        ]),
        Positioned(
          left: 16, right: 16, bottom: MediaQuery.paddingOf(context).bottom + 12,
          child: LoclButton(
            label: member ? 'Nachricht schreiben' : 'Beitreten und mitreden',
            icon: member ? Icons.chat_bubble_rounded : Icons.group_add_rounded,
            expand: true,
            onPressed: () async {
              if (!member) {
                await _toggle();
                if (!mounted || !context.store.isMember(_group.id)) return;
              }
              if (!mounted) return;
              await LoclRoutes.groupChat(context, _group);
              _load();
            },
          ),
        ),
        const SafeArea(child: Padding(padding: EdgeInsets.fromLTRB(14, 8, 14, 0), child: BackButtonRound(glass: true))),
      ]),
    );
  }
}

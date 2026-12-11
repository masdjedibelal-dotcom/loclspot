import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/common.dart';
import 'shell_screen.dart';

/// Gruppen und Treffen.
class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final next = store.upcomingMeetups.where((m) => store.joinedGroups.contains(m.groupId)).firstOrNull;
    return SafeArea(
      bottom: false,
      child: ListView(padding: EdgeInsets.fromLTRB(20, 8, 20, tabBarSpace(context)), children: [
        Row(children: [
          const Expanded(child: Text('Community', style: LoclType.title)),
          RoundIconButton(icon: Icons.add_rounded, label: 'Gruppe erstellen',
              background: LoclColors.pink, foreground: LoclColors.white,
              onPressed: () => showLoclSnack(context, 'Gruppen erstellen kommt bald')),
        ]),
        const SizedBox(height: 14),
        SizedBox(
          height: 100,
          child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
            for (final g in store.myGroups) _groupBubble(context, g),
          ]),
        ),
        const SizedBox(height: 14),
        if (next != null) ...[
          const LoclSectionLabel('Nächstes Treffen'),
          const SizedBox(height: 10),
          _MeetupCard(meetup: next),
          const SizedBox(height: 18),
        ],
        const LoclSectionLabel('Gruppen für dich'),
        const SizedBox(height: 10),
        for (final g in store.suggestedGroups)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SoftCard(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                Container(width: 52, height: 52, decoration: BoxDecoration(color: g.color, borderRadius: BorderRadius.circular(18))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(g.name, style: LoclType.card.copyWith(fontSize: 16)),
                    Text('${_members(g.memberCount)} · ${g.about}', style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
                LoclButton(label: 'Beitreten', height: 38, onPressed: () {
                  store.toggleGroup(g.id);
                  showLoclSnack(context, 'Du bist jetzt in „${g.name}“');
                }),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _groupBubble(BuildContext context, LoclGroup g) {
    final m = context.store.nextMeetupFor(g.id);
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Semantics(
        button: true,
        label: g.name,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () {
            if (m != null) {
              LoclRoutes.meetup(context, m.id);
            } else if (g.listId != null) {
              LoclRoutes.list(context, g.listId!);
            }
          },
          child: SizedBox(
            width: 74,
            child: Column(children: [
              Container(
                width: 66, height: 66,
                decoration: BoxDecoration(
                  color: g.color,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: LoclColors.white, width: 3),
                  boxShadow: [BoxShadow(color: g.color, spreadRadius: 3)],
                ),
              ),
              const SizedBox(height: 8),
              Text(g.shortName, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      ),
    );
  }
}

String _members(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1).replaceAll('.', ',')} Tsd. Mitglieder' : '$n Mitglieder';

class _MeetupCard extends StatelessWidget {
  const _MeetupCard({required this.meetup});
  final LoclMeetup meetup;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final spot = store.spot(meetup.spotId);
    final friends = store.friendsAttending(meetup);
    return SoftCard(
      color: LoclColors.violet,
      radius: 28,
      padding: const EdgeInsets.all(16),
      onTap: () => LoclRoutes.meetup(context, meetup.id),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 58, height: 62,
            decoration: BoxDecoration(color: LoclColors.sun, borderRadius: BorderRadius.circular(18)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(meetup.dayShort, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800)),
              Text('${meetup.start.day}', style: LoclType.heading.copyWith(fontSize: 26, height: 1)),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(meetup.title, style: LoclType.card.copyWith(fontSize: 20, color: LoclColors.white)),
              Text('${meetup.timeText}${spot == null ? '' : ' · ${spot.name}'}',
                  style: LoclType.meta.copyWith(color: LoclColors.white.withValues(alpha: 0.9), fontSize: 13)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          LoclAvatarStack(avatars: [for (final a in meetup.attendees.take(3)) personAvatar(a)], size: 30),
          const SizedBox(width: 10),
          Expanded(
            child: Text('${store.attendeeCount(meetup)} sind dabei${friends > 0 ? ', $friends Freunde' : ''}',
                style: LoclType.meta.copyWith(color: LoclColors.white, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(999)),
            child: Text(store.isJoined(meetup.id) ? 'Du bist dabei' : 'Ansehen', style: LoclType.textStrong.copyWith(fontSize: 13)),
          ),
        ]),
      ]),
    );
  }
}

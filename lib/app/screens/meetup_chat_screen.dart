import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import 'chat_screen.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/meetup_card.dart';

/// Chat einer Aktivität: alle, die zugesagt haben, plus Ersteller.
/// Belal 14.12.: gleicher Chat wie Direkt- und Gruppen-Chat (ChatScreen.meetup).
class MeetupChatScreen extends StatelessWidget {
  const MeetupChatScreen({super.key, required this.meetup});
  final LoclMeetup meetup;

  static Future<void> open(BuildContext context, LoclMeetup m) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen.meetup(meetup: m)));

  @override
  Widget build(BuildContext context) => ChatScreen.meetup(meetup: meetup);
}

class MeetupChatHead extends StatelessWidget {
  const MeetupChatHead({required this.meetup, required this.onMembers});
  final LoclMeetup meetup;
  final VoidCallback onMembers;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final m = meetup;
    final spot = m.spotId == null ? null : store.spot(m.spotId!);
    final img = m.imageUrl ?? (spot == null ? null : store.coverFor(spot));
    final people = [m.host, ...m.joiners];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Material(
        color: LoclColors.ink.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              showMeetup(context, m);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
              child: Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: Stack(fit: StackFit.expand, children: [
                      Container(
                        color: activityColor(m.activity),
                        child: Icon(activityIcon(m.activity ?? ''), size: 24, color: const Color(0xFF111111)),
                      ),
                      if (img != null) NetImage(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                    ]),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(m.activity ?? (m.isGesuch ? 'Leute gesucht' : 'Aktivität'),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(meetupWhenWhere(context, m), maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 13)),
                  ]),
                ),
                Text('Ansehen', style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: LoclColors.ink)),
                Icon(Icons.chevron_right_rounded, size: 20, color: LoclColors.grey),
              ]),
            ),
          ),
          Divider(height: 1, indent: 10, endIndent: 10, color: LoclColors.ink.withValues(alpha: 0.08)),
          InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onMembers();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
              child: Row(children: [
                LoclAvatarStack(
                  size: 26,
                  avatars: [for (final p in people.take(5)) personAvatarOf(p, size: 26)],
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    people.map((p) => p.id == store.userId ? 'Du' : p.firstName).join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LoclType.meta.copyWith(fontSize: 13),
                  ),
                ),
                Text(plural(people.length, 'Mitglied', 'Mitglieder'),
                    style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: LoclColors.ink)),
                Icon(Icons.chevron_right_rounded, size: 20, color: LoclColors.grey),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Mitglieder eines Aktivitäts-Chats wie bei WhatsApp: Liste mit Bild, Name,
/// "Gestartet" beim Ersteller; Tippen öffnet das Profil.
Future<void> showChatMembers(BuildContext context, LoclMeetup m) => showGlassSheet(
      context,
      builder: (c) {
        final store = context.store;
        final people = [m.host, ...m.joiners];
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(plural(people.length, 'Mitglied', 'Mitglieder'), style: LoclType.pageTitle),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
                child: ListView(shrinkWrap: true, children: [
                  for (final p in people)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: personAvatarOf(p, size: 44),
                      title: Text(p.id == store.userId ? 'Du' : p.displayName, style: LoclType.textStrong),
                      subtitle: p.username == null ? null : Text(p.handle, style: LoclType.meta),
                      trailing: p.id == m.host.id
                          ? Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(color: LoclColors.ink.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(10)),
                              child: Text('Gestartet', style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: LoclColors.ink)),
                            )
                          : null,
                      onTap: p.id == store.userId
                          ? null
                          : () {
                              Navigator.pop(c);
                              LoclRoutes.person(context, p);
                            },
                    ),
                ]),
              ),
            ]),
          ),
        );
      },
    );

/// Nach dem Treffen ("Wie war's?"): Moment posten und mit den Leuten in
/// Kontakt bleiben (gegenseitig folgen = Freunde).
Future<void> showMeetupAfter(BuildContext context, LoclMeetup m) => showGlassSheet(
      context,
      builder: (c) => ListenableBuilder(
        listenable: context.store,
        builder: (c, _) {
          final store = context.store;
          final others = [m.host, ...m.joiners].where((p) => p.id != store.userId).toList();
          final open = others.where((p) => !store.isFollowing(p.id)).toList();
          final spot = m.spotId == null ? null : store.spot(m.spotId!);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Wie war ${m.activity ?? 'eure Aktivität'}?', style: LoclType.pageTitle),
                const SizedBox(height: 4),
                Text('Teil ein Foto davon und bleib mit den Leuten in Kontakt.', style: LoclType.meta.copyWith(fontSize: 14)),
                const SizedBox(height: 14),
                LoclButton(
                  label: 'Foto als Moment posten',
                  icon: DaleIcons.camera,
                  expand: true,
                  onPressed: () {
                    Navigator.pop(c);
                    LoclRoutes.camera(context, spot: spot);
                  },
                ),
                const SizedBox(height: 10),
                // Texte-Review 13.12.: aus einem Treffen das nächste machen.
                LoclButton(
                  label: 'Nochmal treffen',
                  icon: Icons.replay_rounded,
                  variant: LoclButtonVariant.soft,
                  expand: true,
                  onPressed: () {
                    Navigator.pop(c);
                    startMeetup(context, spot, activity: m.activity);
                  },
                ),
                if (others.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Row(children: [
                    Expanded(child: Text('In Kontakt bleiben?', style: LoclType.textStrong)),
                    if (open.length > 1)
                      TextButton(
                        onPressed: () async {
                          HapticFeedback.lightImpact();
                          for (final p in open) {
                            await store.toggleFollow(p.id);
                          }
                        },
                        child: Text('Allen folgen', style: LoclType.textStrong.copyWith(fontSize: 14)),
                      ),
                  ]),
                  Text('Folgt ihr euch gegenseitig, seid ihr Freunde und seht, was die anderen vorhaben.',
                      style: LoclType.meta.copyWith(fontSize: 13)),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.35),
                    child: ListView(shrinkWrap: true, children: [
                      for (final p in others)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: personAvatarOf(p, size: 40),
                          title: Text(p.displayName, style: LoclType.textStrong),
                          subtitle: p.username == null ? null : Text(p.handle, style: LoclType.meta),
                          trailing: LoclButton(
                            label: store.isFollowing(p.id) ? 'Folgst du' : 'Folgen',
                            height: 34,
                            variant: store.isFollowing(p.id) ? LoclButtonVariant.soft : LoclButtonVariant.primary,
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              store.toggleFollow(p.id);
                            },
                          ),
                        ),
                    ]),
                  ),
                ],
              ]),
            ),
          );
        },
      ),
    );

import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../routes.dart';
import '../widgets/common.dart';

/// Detail einer Liste: Cover, Creator, Gruppe zur Liste, nummerierte Spots.
class ListScreen extends StatelessWidget {
  const ListScreen({super.key, required this.listId});
  final String listId;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final list = store.list(listId);
    if (list == null) {
      return const Scaffold(body: Center(child: Text('Liste nicht gefunden', style: LoclType.text)));
    }
    final fg = LoclColors.onColor(list.color);
    final spots = store.spotsFor(list);
    final group = store.groupForList(list);
    final meetup = group == null ? null : store.nextMeetupFor(group.id);
    final following = store.isFollowing(list.owner.id);
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        Container(
          height: 230 + top,
          color: list.color,
          child: Stack(clipBehavior: Clip.hardEdge, children: [
            Positioned(right: -30, top: 60 + top * 0.5, child: Container(width: 170, height: 170,
                decoration: BoxDecoration(color: LoclColors.white.withValues(alpha: 0.25), shape: BoxShape.circle))),
            Positioned(right: 60, top: 150 + top * 0.5, child: Transform.rotate(angle: 0.25,
                child: Container(width: 80, height: 80, decoration: BoxDecoration(
                    color: LoclColors.ink.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(24))))),
            Positioned(left: 16, top: top + 8, child: const BackButtonRound(glass: true)),
            Positioned(
              left: 20, right: 120, bottom: 20,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('LISTE · ${spots.length} SPOTS', style: LoclType.label.copyWith(color: fg)),
                const SizedBox(height: 6),
                Text(list.title, style: LoclType.title.copyWith(fontSize: 34, color: fg)),
              ]),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              GestureDetector(
                onTap: list.mine ? null : () => LoclRoutes.creator(context, list.owner.id),
                child: personAvatar(list.owner, size: 44, ring: !list.mine),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: list.mine ? null : () => LoclRoutes.creator(context, list.owner.id),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(list.mine ? 'Deine Liste' : list.owner.name, style: LoclType.textStrong),
                    Text(list.mine ? 'Nur du kannst sie bearbeiten' : '${store.followers(list.owner)} folgen',
                        style: LoclType.meta),
                  ]),
                ),
              ),
              if (!list.mine)
                LoclButton(
                  label: following ? 'Folgst du' : 'Folgen',
                  height: 42,
                  variant: following ? LoclButtonVariant.soft : LoclButtonVariant.primary,
                  onPressed: () => store.toggleFollow(list.owner.id),
                ),
            ]),
            if (list.description != null && list.description!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(list.description!, style: LoclType.text.copyWith(color: LoclColors.grey)),
            ],
            if (group != null) ...[
              const SizedBox(height: 14),
              SoftCard(
                color: LoclColors.violet,
                onTap: meetup != null ? () => LoclRoutes.meetup(context, meetup.id) : null,
                child: Row(children: [
                  Container(width: 44, height: 44,
                      decoration: BoxDecoration(color: LoclColors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(14)),
                      child: const Icon(Icons.groups_rounded, color: LoclColors.white)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Gruppe zur Liste · ${group.memberCount}', style: LoclType.textStrong.copyWith(color: LoclColors.white)),
                      Text(meetup == null ? group.about : 'Treffen: ${meetup.dayLong}, ${meetup.timeText}',
                          style: LoclType.meta.copyWith(color: LoclColors.white.withValues(alpha: 0.9))),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: LoclColors.white),
                ]),
              ),
            ],
            const SizedBox(height: 14),
            if (spots.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 30),
                child: Center(child: Text('Noch leer. Speichere Spots über „Zur Liste“.',
                    style: LoclType.text.copyWith(color: LoclColors.grey))),
              ),
            for (var i = 0; i < spots.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftCard(
                  padding: const EdgeInsets.all(8),
                  onTap: () => LoclRoutes.spot(context, spots[i].id),
                  child: Row(children: [
                    Container(
                      width: 56, height: 56, alignment: Alignment.center,
                      decoration: BoxDecoration(color: spots[i].mood.color, borderRadius: BorderRadius.circular(16)),
                      child: Text('${i + 1}', style: LoclType.heading.copyWith(color: spots[i].mood.onColor)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(spots[i].name, style: LoclType.card.copyWith(fontSize: 17), maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(
                          [list.notes[spots[i].id], spots[i].friendLine, spots[i].ratingText.isEmpty ? null : '${spots[i].ratingText} bei Google']
                              .whereType<String>().join(' · '),
                          style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis,
                        ),
                      ]),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

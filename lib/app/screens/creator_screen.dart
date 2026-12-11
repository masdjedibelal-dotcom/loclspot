import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../routes.dart';
import '../widgets/common.dart';
import '../widgets/profile_grid.dart';

/// Profil eines Creators mit Listen, Folgen und Gruppe.
class CreatorScreen extends StatefulWidget {
  const CreatorScreen({super.key, required this.personId});
  final String personId;

  @override
  State<CreatorScreen> createState() => _CreatorScreenState();
}

class _CreatorScreenState extends State<CreatorScreen> {
  String _tab = 'Listen';

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final p = store.person(widget.personId);
    if (p == null) {
      return const Scaffold(body: Center(child: Text('Profil nicht gefunden', style: LoclType.text)));
    }
    final lists = store.listsBy(p.id);
    final groupList = lists.where((l) => l.groupId != null).firstOrNull;
    final group = groupList == null ? null : store.groupForList(groupList);
    final meetup = group == null ? null : store.nextMeetupFor(group.id);
    final following = store.isFollowing(p.id);
    final spots = {for (final l in lists) ...store.spotsFor(l)}.toList();
    final meetups = store.upcomingMeetups.where((m) => m.attendees.any((a) => a.id == p.id)).toList();

    final tiles = switch (_tab) {
      'Spots' => [for (final s in spots) ProfileTile(title: s.name, color: s.mood.color, onTap: () => LoclRoutes.spot(context, s.id))],
      'Treffen' => [for (final m in meetups) ProfileTile(title: '${m.title}\n${m.dayShort} ${m.timeText}', color: LoclColors.violet, onTap: () => LoclRoutes.meetup(context, m.id))],
      _ => [for (final l in lists) ProfileTile(title: l.title, color: l.color, onTap: () => LoclRoutes.list(context, l.id))],
    };

    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [
          Row(children: [
            const BackButtonRound(),
            Expanded(child: Text('@${p.handle ?? p.firstName.toLowerCase()}', textAlign: TextAlign.center, style: LoclType.textStrong.copyWith(fontSize: 16))),
            RoundIconButton(icon: Icons.ios_share_rounded, label: 'Teilen',
                onPressed: () => showLoclSnack(context, 'Profil-Link kopiert')),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            personAvatar(p, size: 84, ring: true),
            const SizedBox(width: 18),
            Expanded(
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                profileStat('${lists.length}', 'Listen'),
                profileStat(_compact(store.followers(p)), 'Follower'),
                profileStat('${meetups.length}', 'Treffen'),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          Text(p.name, style: LoclType.heading.copyWith(fontSize: 22)),
          if (p.bio != null) ...[
            const SizedBox(height: 4),
            Text(p.bio!, style: LoclType.text.copyWith(fontSize: 14, color: LoclColors.grey)),
          ],
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: LoclButton(
                label: following ? 'Folgst du' : 'Folgen', expand: true, height: 48,
                variant: following ? LoclButtonVariant.soft : LoclButtonVariant.primary,
                onPressed: () => store.toggleFollow(p.id),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LoclButton(
                label: 'Zur Gruppe', expand: true, height: 48, variant: LoclButtonVariant.soft,
                onPressed: meetup != null
                    ? () => LoclRoutes.meetup(context, meetup.id)
                    : groupList != null ? () => LoclRoutes.list(context, groupList.id) : null,
              ),
            ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            for (final t in ['Listen', 'Spots', 'Treffen'])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: LoclChip(label: t, selected: _tab == t, onTap: () => setState(() => _tab = t)),
              ),
          ]),
          const SizedBox(height: 12),
          tiles.isEmpty
              ? Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('Noch nichts hier.', style: LoclType.text.copyWith(color: LoclColors.grey))))
              : ProfileGrid(tiles: tiles),
        ]),
      ),
    );
  }
}

String _compact(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1).replaceAll('.', ',')} Tsd.' : '$n';

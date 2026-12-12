import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../data/locl_store.dart';
import '../routes.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../data/badges.dart';
import '../widgets/badges_view.dart';
import '../widgets/login_options.dart';
import '../widgets/spot_map.dart';
import 'settings_screen.dart';
import 'shell_screen.dart';
import '../widgets/legal_links.dart';
import '../widgets/avatar_stack.dart';
import '../widgets/meetup_card.dart';
import '../widgets/profile_share.dart';
import 'lists_screen.dart';
import 'visited_screen.dart';

/// Eigenes Profil: ruhig, Zahlen zum Antippen, eigene Listen und Aktivitäten,
/// "Wo ich war" als Karte mit Zeitachse dahinter.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  List<LoclPerson>? _friends;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadFriends());
  }

  Future<void> _loadFriends() async {
    final store = context.store;
    if (!store.signedIn) return;
    final f = await store.api.friendPeople().catchError((_) => <LoclPerson>[]);
    if (mounted) setState(() => _friends = f);
  }

  Widget _stat(String v, String l, VoidCallback onTap) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              Text(v, style: LoclType.card.copyWith(fontSize: 19)),
              Text(l, style: LoclType.meta.copyWith(fontSize: 13)),
            ]),
          ),
        ),
      );

  Widget _heading(String t, {String? action, VoidCallback? onAction}) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 26, 0, 10),
        child: Row(children: [
          Expanded(child: Text(t, style: LoclType.heading.copyWith(fontSize: 19))),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action, style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.ink.withValues(alpha: 0.6)))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    if (!store.signedIn) return _guest(context);
    final me = store.me;
    final myBadges = computeBadges(store.myStats);
    final myMeetups = [for (final m in store.meetups) if (m.host.id == store.userId) m];
    final friends = _friends;
    return Scaffold(
      backgroundColor: LoclColors.white,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            await _loadFriends();
            await store.refreshMyLists();
          },
          child: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, tabBarSpace(context)), children: [
            Row(children: [
              Expanded(child: Text(me?.handle.isNotEmpty == true ? me!.handle : 'Dein Profil', style: LoclType.textStrong.copyWith(fontSize: 16))),
              RoundIconButton(icon: Icons.ios_share_rounded, label: 'Profil teilen', onPressed: () => shareProfile(context)),
              const SizedBox(width: 8),
              RoundIconButton(icon: Icons.person_add_alt_1_rounded, label: 'Freunde finden', onPressed: () => LoclRoutes.friends(context)),
              const SizedBox(width: 8),
              RoundIconButton(icon: Icons.settings_outlined, label: 'Einstellungen', onPressed: () => LoclRoutes.settings(context)),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              if (me != null)
                GestureDetector(
                  onTap: () => changeAvatar(context),
                  child: Stack(children: [
                    personAvatarOf(me, size: 84),
                    Positioned(
                      right: 0, bottom: 0,
                      child: Container(
                        width: 26, height: 26,
                        decoration: BoxDecoration(color: LoclColors.ink, shape: BoxShape.circle, border: Border.all(color: LoclColors.white, width: 2)),
                        child: Icon(Icons.photo_camera_rounded, size: 13, color: LoclColors.white),
                      ),
                    ),
                  ]),
                ),
              const SizedBox(width: 14),
              _stat(friends == null ? '–' : '${friends.length}', friends?.length == 1 ? 'Freund' : 'Freunde', () {
                if (friends == null || friends.isEmpty) {
                  LoclRoutes.friends(context);
                } else {
                  showPeopleSheet(context, title: 'Freunde', people: friends);
                }
              }),
              _stat('${store.visited.length}', store.visited.length == 1 ? 'Ort' : 'Orte',
                  () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const VisitedScreen()))),
              _stat('${store.myLists.length}', store.myLists.length == 1 ? 'Liste' : 'Listen', () => LoclRoutes.lists(context)),
            ]),
            const SizedBox(height: 14),
            GestureDetector(
              onTap: () => editProfile(context),
              behavior: HitTestBehavior.opaque,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(me?.name ?? '', style: LoclType.card.copyWith(fontSize: 20), overflow: TextOverflow.ellipsis)),
                  if (me != null) ...[const SizedBox(width: 8), LevelBadge(person: me)],
                  const SizedBox(width: 6),
                  Icon(Icons.edit_outlined, size: 17, color: LoclColors.grey),
                ]),
                const SizedBox(height: 4),
                if (me?.bio != null && me!.bio!.trim().isNotEmpty)
                  Text(me.bio!.trim(), style: LoclType.text.copyWith(fontSize: 15, color: LoclColors.ink.withValues(alpha: 0.8)))
                else
                  Text('Erzähl kurz was über dich', style: LoclType.text.copyWith(fontSize: 15, color: LoclColors.grey)),
                if (store.interests.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final i in store.interests)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), color: LoclColors.ink.withValues(alpha: 0.05)),
                        child: Text(i, style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.ink)),
                      ),
                  ]),
                ],
              ]),
            ),
            // Eigene Listen und Aktivitäten zum Verwalten.
            _heading('Meine Listen & Aktivitäten'),
            SizedBox(
              height: 168,
              child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
                _NewTile(onTap: () => createNewList(context)),
                for (final l in store.myLists)
                  Padding(padding: const EdgeInsets.only(left: 10), child: SizedBox(width: 150, child: ListCard(list: l, mine: true, height: 168))),
                for (final m in myMeetups)
                  Padding(padding: const EdgeInsets.only(left: 10), child: Align(alignment: Alignment.topLeft, child: MeetupMini(meetup: m, width: 220))),
              ]),
            ),
            _heading('Wo ich war', action: store.visited.isEmpty ? null : 'Alle ansehen',
                onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const VisitedScreen()))),
            _WhereIWas(store: store),
            if (myBadges.isNotEmpty) ...[
              const SizedBox(height: 10),
              BadgesSection(badges: myBadges, title: 'Abzeichen'),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _guest(BuildContext context) => Scaffold(
        backgroundColor: LoclColors.cream,
        body: SafeArea(
          bottom: false,
          child: ListView(padding: EdgeInsets.fromLTRB(20, 30, 20, tabBarSpace(context)), children: [
            Text('Mach mit', style: LoclType.title),
            const SizedBox(height: 10),
            Text('Mit Konto kannst du Momente vor Ort posten, Listen anlegen, Gruppen beitreten und Freunden folgen.',
                style: LoclType.text),
            const SizedBox(height: 20),
            LoginOptions(onDone: () {}),
            const SizedBox(height: 20),
            Wrap(alignment: WrapAlignment.center, children: [
              for (final p in LegalPage.values) TextButton(onPressed: p.open, child: Text(p.title)),
            ]),
          ]),
        ),
      );
}


/// „Wo ich war“: alle besuchten Orte auf einer eigenen Karte statt Follower-Zahlen.
class _WhereIWas extends StatefulWidget {
  const _WhereIWas({required this.store});
  final LoclStore store;
  @override
  State<_WhereIWas> createState() => _WhereIWasState();
}

class _WhereIWasState extends State<_WhereIWas> {
  List<LoclSpot> _spots = [];
  Set<String> _for = {};

  Future<void> _load() async {
    final ids = widget.store.visited;
    if (ids.length == _for.length && ids.containsAll(_for)) return;
    _for = Set.of(ids);
    final spots = await widget.store.fetchSpots(ids.toList());
    if (mounted) setState(() => _spots = spots.where((s) => s.lat != null && s.lng != null).toList());
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: LoclColors.cream,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: 210,
          child: _spots.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('Deine Karte füllt sich, sobald du an Spots eincheckst oder Momente postest.',
                        textAlign: TextAlign.center, style: LoclType.meta.copyWith(fontSize: 14)),
                  ),
                )
              : IgnorePointer(
                  ignoring: false,
                  child: SpotMap(
                    spots: _spots,
                    maxPins: 60,
                    padding: const EdgeInsets.all(20),
                    onSpotTap: (s) => LoclRoutes.spot(context, s),
                  ),
                ),
        ),
      ]),
    );
  }
}


class _NewTile extends StatelessWidget {
  const _NewTile({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          width: 120,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: LoclColors.line, width: 1.5)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.add_rounded, size: 28, color: LoclColors.ink),
            const SizedBox(height: 6),
            Text('Neue Liste', style: LoclType.textStrong.copyWith(fontSize: 14)),
          ]),
        ),
      );
}

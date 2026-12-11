import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/add_to_list_sheet.dart';
import '../widgets/common.dart';
import 'shell_screen.dart';

/// „Für dich“: Story-Leiste oben, darunter Spots im Vollbild zum Wischen.
class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  final _pager = PageController();
  bool _friendsOnly = false;

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    var spots = store.feed;
    if (_friendsOnly) spots = spots.where((s) => s.friendNotes.isNotEmpty).toList();
    return SafeArea(
      bottom: false,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
          child: Row(children: [
            Expanded(child: Text('locl', style: LoclType.title.copyWith(fontSize: 30, color: LoclColors.pink))),
            Semantics(
              button: true,
              label: 'Tag planen',
              excludeSemantics: true,
              child: Material(
                color: LoclColors.violet,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => LoclRoutes.trip(context),
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.auto_awesome_rounded, size: 18, color: LoclColors.white),
                      const SizedBox(width: 6),
                      Text('Tag planen', style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.white)),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        const _StoryBar(),
        const SizedBox(height: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: spots.isEmpty
                ? Center(child: Text('Noch keine Empfehlungen von Freunden.', style: LoclType.text.copyWith(color: LoclColors.grey)))
                : PageView.builder(
                    controller: _pager,
                    scrollDirection: Axis.vertical,
                    itemCount: spots.length,
                    itemBuilder: (context, i) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _FeedCard(
                        spot: spots[i],
                        friendsOnly: _friendsOnly,
                        onMode: (v) => setState(() => _friendsOnly = v),
                        onNext: () => _pager.nextPage(duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic),
                      ),
                    ),
                  ),
          ),
        ),
      ]),
    );
  }
}

class _StoryBar extends StatelessWidget {
  const _StoryBar();

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final people = [...store.creators.where((c) => store.isFollowing(c.id)), ...store.friends];
    return SizedBox(
      height: 94,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        children: [
          _story(context, const LoclAvatar(initials: '+', background: LoclColors.lilac, size: 54), 'Du',
              () => context.findAncestorStateOfType<ShellScreenState>()?.selectTab(4)),
          for (final p in people)
            _story(context, personAvatar(p, size: 54, ring: true), p.firstName, () {
              if (p.isCreator) {
                LoclRoutes.creator(context, p.id);
              } else {
                final s = store.feed.where((s) => s.friendNotes.any((n) => n.friend.id == p.id)).firstOrNull;
                if (s != null) LoclRoutes.spot(context, s.id);
              }
            }),
        ],
      ),
    );
  }

  Widget _story(BuildContext context, Widget avatar, String name, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 14),
        child: Semantics(
          button: true,
          label: name,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: onTap,
            child: Column(children: [
              avatar,
              const SizedBox(height: 6),
              Text(name, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}

class _FeedCard extends StatelessWidget {
  const _FeedCard({required this.spot, required this.friendsOnly, required this.onMode, required this.onNext});
  final LoclSpot spot;
  final bool friendsOnly;
  final ValueChanged<bool> onMode;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final fg = spot.mood.onColor;
    final note = spot.friendNotes.firstOrNull;
    return ClipRRect(
      borderRadius: BorderRadius.circular(LoclRadius.l),
      child: Stack(children: [
        Positioned.fill(child: SpotHero(spot: spot, height: double.infinity, wordSize: 120)),
        Positioned(
          left: 18, top: 18,
          child: Row(children: [
            _modeChip('Für dich', !friendsOnly, () => onMode(false), fg),
            const SizedBox(width: 8),
            _modeChip('Freunde', friendsOnly, () => onMode(true), fg),
          ]),
        ),
        Positioned(
          right: 12,
          bottom: tabBarSpace(context) + 40,
          child: Column(children: [
            _action(store.likedSpots.contains(spot.id) ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                'Gefällt mir', '${store.likes(spot)}', () => store.toggleLike(spot.id), fg),
            _action(store.isSaved(spot.id) ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                'Zur Liste', 'Liste', () => showAddToListSheet(context, spot), fg),
            _action(Icons.groups_outlined, 'Mit wem?', 'Wer?', () => LoclRoutes.spot(context, spot.id), fg),
            _action(Icons.ios_share_rounded, 'Teilen', 'Teilen',
                () => showLoclSnack(context, 'Link zu ${spot.name} kopiert'), fg),
          ]),
        ),
        Positioned(
          left: 20, right: 84, bottom: tabBarSpace(context) + 4,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(spot.meta, style: LoclType.textStrong.copyWith(fontSize: 14, color: fg.withValues(alpha: 0.85))),
            const SizedBox(height: 8),
            Text(spot.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.title.copyWith(fontSize: 36, color: fg)),
            if (note != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
                decoration: BoxDecoration(color: LoclColors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(18)),
                child: Row(children: [
                  personAvatar(note.friend, size: 32),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      note.quote == null ? spot.friendLine! : '${note.headline}: „${note.quote}“',
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: LoclType.meta.copyWith(color: LoclColors.ink, fontSize: 13),
                    ),
                  ),
                ]),
              ),
            ],
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                flex: 6,
                child: LoclButton(label: 'Spot ansehen', height: 44, expand: true, variant: LoclButtonVariant.dark,
                    onPressed: () => LoclRoutes.spot(context, spot.id)),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: LoclButton(label: 'Weiter', icon: Icons.keyboard_arrow_down_rounded, height: 44, expand: true,
                    variant: LoclButtonVariant.soft, onPressed: onNext),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _modeChip(String label, bool active, VoidCallback onTap, Color fg) => Semantics(
        button: true,
        selected: active,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? LoclColors.white.withValues(alpha: 0.92) : LoclColors.ink.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(label, style: LoclType.textStrong.copyWith(fontSize: 13, color: active ? LoclColors.ink : fg)),
          ),
        ),
      );

  Widget _action(IconData icon, String label, String caption, VoidCallback onTap, Color fg) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: onTap,
            child: Column(children: [
              Container(
                width: 48, height: 48,
                decoration: BoxDecoration(color: LoclColors.white.withValues(alpha: 0.35), shape: BoxShape.circle),
                child: Icon(icon, size: 24, color: fg),
              ),
              const SizedBox(height: 4),
              Text(caption, style: LoclType.meta.copyWith(color: fg, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      );
}

import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import 'cards.dart';
import 'common.dart';
import 'meetup_card.dart';

/// "Glocke": was andere mit mir gemacht haben. Neue Follower, Zusagen zu
/// meinen Aktivitäten, Reaktionen auf meine Momente, neue Spots in Listen,
/// denen ich folge.
class ActivityList extends StatefulWidget {
  const ActivityList({super.key});
  @override
  State<ActivityList> createState() => _ActivityListState();
}

class _ActivityListState extends State<ActivityList> {
  bool _loading = true;
  int _newCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final store = context.store;
      await store.loadActivity();
      if (!mounted) return;
      // Neu = seit dem letzten Öffnen (Liste ist neueste zuerst); danach gilt alles als gesehen.
      setState(() {
        _newCount = store.newActivity;
        _loading = false;
      });
      await store.markActivitySeen();
    });
  }

  String _ago(DateTime t, DateTime now) {
    final d = now.difference(t);
    if (d.inMinutes < 1) return 'gerade';
    if (d.inMinutes < 60) return '${d.inMinutes} Min.';
    if (d.inHours < 24) return '${d.inHours} Std.';
    if (d.inDays < 7) return '${d.inDays} T.';
    return '${t.day}.${t.month}.';
  }

  String _text(ActivityItem a) => switch (a.kind) {
        'follow' => 'folgt dir jetzt',
        'join' => 'kommt mit${a.label != null && a.label!.isNotEmpty ? ': ${a.label}' : ''}',
        'reaction' => 'hat auf deinen Moment reagiert ${a.label ?? ''}'.trim(),
        'list_spot' => 'hat einen Spot zu „${a.label ?? 'Liste'}“ hinzugefügt',
        _ => '',
      };

  Future<void> _open(ActivityItem a) async {
    final store = context.store;
    switch (a.kind) {
      case 'follow':
        return LoclRoutes.person(context, a.actor);
      case 'join':
        final m = store.meetups.where((x) => x.id == a.refId).firstOrNull;
        if (m != null) return showMeetup(context, m);
        return LoclRoutes.person(context, a.actor);
      case 'list_spot':
        final l = a.refId == null ? null : await store.api.list(a.refId!);
        if (l != null && mounted) return LoclRoutes.list(context, l);
        return;
      default:
        final s = a.spotId == null ? null : store.spot(a.spotId!);
        if (s != null) return LoclRoutes.spot(context, s);
        return LoclRoutes.person(context, a.actor);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    if (_loading && store.activity.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: LoclColors.pink));
    }
    final items = store.activity;
    if (items.isEmpty) {
      return ListView(children: [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text('Noch nichts los. Hier siehst du neue Follower, Zusagen zu deinen Aktivitäten, Reaktionen und neue Spots in Listen, denen du folgst.',
              textAlign: TextAlign.center, style: LoclType.text.copyWith(color: LoclColors.grey)),
        ),
      ]);
    }
    return RefreshIndicator(
      onRefresh: store.loadActivity,
      child: ListView.builder(
        padding: const EdgeInsets.only(top: 4, bottom: 24),
        itemCount: items.length,
        itemBuilder: (_, i) {
          final a = items[i];
          final isNew = i < _newCount;
          final spot = a.spotId == null ? null : store.spot(a.spotId!);
          final cover = spot == null ? null : store.coverFor(spot);
          return Container(
            color: isNew ? LoclColors.pink.withValues(alpha: 0.05) : null,
            child: ListTile(
              onTap: () => _open(a),
              leading: personAvatarOf(a.actor, size: 44),
              title: Text.rich(
                TextSpan(children: [
                  TextSpan(text: a.actor.firstName, style: LoclType.textStrong),
                  TextSpan(text: ' ${_text(a)}', style: LoclType.text),
                ]),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                  [_ago(a.at, store.now), if (spot != null && spot.hasName) spot.name].join(' · '),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta),
              trailing: cover != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(cover, width: 44, height: 44, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox(width: 44)),
                    )
                  : null,
            ),
          );
        },
      ),
    );
  }
}

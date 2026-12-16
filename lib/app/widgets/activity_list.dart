import 'package:flutter/material.dart';
import '../data/cached_http.dart';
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

  /// Neue Orte in derselben gespeicherten Liste zu einem Eintrag bündeln
  /// (wie bei Playlists: "3 neue Orte in …"). Liste ist neueste zuerst.
  static List<(ActivityItem, int)> _bundle(List<ActivityItem> items) {
    final out = <(ActivityItem, int)>[];
    final at = <String, int>{};
    for (final a in items) {
      final key = a.kind == 'list_spot' && a.refId != null ? a.refId! : null;
      final i = key == null ? null : at[key];
      if (i != null && out[i].$1.at.difference(a.at).inHours < 24) {
        out[i] = (out[i].$1, out[i].$2 + 1);
        continue;
      }
      if (key != null) at[key] = out.length;
      out.add((a, 1));
    }
    return out;
  }

  String _text(ActivityItem a, [int n = 1]) => switch (a.kind) {
        'follow' => 'hat dir ein 🙌 High Five gegeben',
        'join' => 'kommt mit${a.label != null && a.label!.isNotEmpty ? ': ${a.label}' : ''}',
        'reaction' => 'hat auf deinen Moment reagiert ${a.label ?? ''}'.trim(),
        'list_spot' => n > 1
            ? 'hat $n neue Orte zu „${a.label ?? 'Liste'}“ hinzugefügt'
            : 'hat einen neuen Ort zu „${a.label ?? 'Liste'}“ hinzugefügt',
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
      return const SingleChildScrollView(child: SkeletonList(count: 8));
    }
    final raw = store.activity;
    final items = _bundle(raw);
    // "Neu" nach Zeit statt Position, weil gebündelte Einträge die Positionen verschieben.
    final newFrom = _newCount > 0 && _newCount <= raw.length ? raw[_newCount - 1].at : null;
    if (items.isEmpty) {
      return ListView(children: [
        const EmptyCenter('Noch keine Mitteilungen', icon: DaleIcons.bell),
      ]);
    }
    return RefreshIndicator(
      onRefresh: freshThen(store.loadActivity),
      child: ListView.builder(
        padding: const EdgeInsets.only(top: 4, bottom: 24),
        itemCount: items.length,
        itemBuilder: (_, i) {
          final (a, n) = items[i];
          final isNew = newFrom != null && !a.at.isBefore(newFrom);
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
                  TextSpan(text: ' ${_text(a, n)}', style: LoclType.text),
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
                      child: NetImage(cover, width: 44, height: 44, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox(width: 44)),
                    )
                  : null,
            ),
          );
        },
      ),
    );
  }
}

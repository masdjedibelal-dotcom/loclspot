import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'locl_store.dart';
import 'models.dart';

/// Schreibt die wichtigsten Zahlen für das Homescreen-Widget in die App Group.
/// Das Widget (ios/DaleWidget) liest sie und zeigt sie an, ohne die App zu öffnen.
class HomeWidgetSync {
  static const appGroup = 'group.com.masdjedi.locl';
  static const iosName = 'DaleWidget';
  static bool _ready = false;

  static Future<void> push(LoclStore store) async {
    if (kIsWeb) return;
    try {
      if (!Platform.isIOS) return;
      if (!_ready) {
        await HomeWidget.setAppGroupId(appGroup);
        _ready = true;
      }
      int heat(LoclSpot s) => (store.live[s.id] ?? 0) * 2 + (store.momentsBySpot[s.id]?.length ?? 0) * 3;
      final pool = store.forYou.where((s) => s.hasName && !s.isVenue).toList()..sort((a, b) => heat(b).compareTo(heat(a)));
      final top = pool.take(3).toList();
      final live = store.live.values.fold<int>(0, (a, b) => a + b);
      // Freunde, die in den letzten 2 Stunden vor Ort gepostet haben.
      final friendsOut = {
        for (final m in store.moments)
          if (store.following.contains(m.author.id) && store.now.difference(m.createdAt).inMinutes < 120) m.author.id,
      }.length;
      final headline = friendsOut > 0
          ? (friendsOut == 1 ? '1 Freund gerade unterwegs' : '$friendsOut Freunde gerade unterwegs')
          : (live > 0 || store.moments.isNotEmpty)
              ? 'Um dich ist gerade was los'
              : 'Schau, was um dich los ist';
      String signal(LoclSpot s) {
        final l = store.live[s.id] ?? 0;
        final m = store.momentsBySpot[s.id]?.length ?? 0;
        return [
          if (l > 0) l == 1 ? '1 da' : '$l da',
          if (m > 0) m == 1 ? '1 Moment' : '$m Momente',
          if (l == 0 && m == 0) [s.categoryLabel, s.distanceText].where((x) => x.isNotEmpty).join(' · '),
        ].join(' · ');
      }

      await Future.wait([
        HomeWidget.saveWidgetData<String>('headline', headline),
        for (var k = 0; k < 3; k++) ...[
          HomeWidget.saveWidgetData<String>('top${k + 1}', k < top.length ? top[k].name : ''),
          HomeWidget.saveWidgetData<String>('top${k + 1}_meta', k < top.length ? signal(top[k]) : ''),
          HomeWidget.saveWidgetData<bool>('top${k + 1}_live', k < top.length && heat(top[k]) > 0),
        ],
      ]);
      await HomeWidget.updateWidget(iOSName: iosName);
    } catch (e) {
      debugPrint('HomeWidget: $e');
    }
  }
}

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
      final pool = store.forYou.where((s) => s.hasName).toList()..sort((a, b) => heat(b).compareTo(heat(a)));
      final top = pool.firstOrNull;
      final live = store.live.values.fold<int>(0, (a, b) => a + b);
      await Future.wait([
        HomeWidget.saveWidgetData<String>('hot_name', top?.name ?? 'Entdecke deine Stadt'),
        HomeWidget.saveWidgetData<String>('hot_meta', top == null ? '' : [top.categoryLabel, top.distanceText].where((x) => x.isNotEmpty).join(' · ')),
        HomeWidget.saveWidgetData<int>('hot_heat', top == null ? 0 : heat(top)),
        HomeWidget.saveWidgetData<int>('live', live),
        HomeWidget.saveWidgetData<int>('meetups', store.meetups.length),
        HomeWidget.saveWidgetData<int>('streak', store.streak),
        HomeWidget.saveWidgetData<int>('moments', store.momentsBySpot.values.fold<int>(0, (a, b) => a + b.length)),
      ]);
      await HomeWidget.updateWidget(iOSName: iosName);
    } catch (e) {
      debugPrint('HomeWidget: $e');
    }
  }
}

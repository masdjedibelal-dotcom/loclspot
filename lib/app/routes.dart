import 'widgets/common.dart' show StoreGate, StoreScope;
import 'data/spot_page_cache.dart';
import 'package:flutter/material.dart';
import 'data/analytics.dart';
import 'data/models.dart';
import 'screens/bell_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/city_list_screen.dart';
import 'screens/event_screen.dart';
import 'screens/events_screen.dart';
import 'screens/friends_screen.dart';
import 'screens/group_screen.dart';
import 'screens/list_screen.dart';
import 'screens/lists_screen.dart';
import 'screens/map_screen.dart';
import 'screens/moment_viewer.dart';
import 'screens/person_screen.dart';
import 'screens/post_moment_screen.dart';
import 'screens/search_screen.dart';
import 'screens/shell_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/spot_screen.dart';
import 'screens/trip_screen.dart';

/// Navigation zwischen den Seiten. Alles hier liegt über der Tab-Leiste.
class LoclRoutes {
  LoclRoutes._();

  static Future<T?> _push<T>(BuildContext c, Widget page, {bool fullscreen = false}) {
    final before = Analytics.currentScreen;
    Analytics.screen(screenName(page));
    return Navigator.of(c, rootNavigator: true)
        .push<T>(MaterialPageRoute(builder: (_) => StoreGate(child: page), fullscreenDialog: fullscreen))
        .whenComplete(() => Analytics.restoreScreen(before));
  }

  /// Fester Seitenname für die Statistik (unabhängig von Klassennamen).
  static String screenName(Widget page) => switch (page) {
        SpotScreen() => 'spot',
        ListScreen() => 'list',
        EventScreen() => 'event',
        GroupScreen() => 'group',
        PersonScreen() => 'person',
        PostMomentScreen() => 'post_moment',
        SearchScreen() => 'search',
        MapScreen() => 'map',
        TripScreen() => 'day_plan',
        CityListScreen() => 'city_list',
        ListsScreen() => 'lists',
        EventsScreen() => 'events',
        FriendsScreen() => 'friends',
        SettingsScreen() => 'settings',
        InboxScreen() => 'inbox',
        BellScreen() => 'bell',
        ChatScreen() => 'chat',
        _ => 'other',
      };

  static Future<void> spot(BuildContext c, LoclSpot s) {
    Analytics.capture('spot_opened', {'category': s.category});
    // Paket 1: Supabase-Teile der Seite schon jetzt laden (Google erst auf der Seite).
    final scope = c.getInheritedWidgetOfExactType<StoreScope>();
    if (scope != null) SpotPageCache.warm(scope.store, s);
    return _push(c, SpotScreen(spot: s));
  }
  static Future<void> list(BuildContext c, LoclList l, {bool draft = false}) => _push(c, ListScreen(list: l, draft: draft));
  static Future<void> event(BuildContext c, LoclEvent e) => _push(c, EventScreen(event: e));
  static Future<void> group(BuildContext c, LoclGroup g) => _push(c, GroupScreen(group: g));
  static Future<void> person(BuildContext c, LoclPerson p) => _push(c, PersonScreen(person: p));
  static Future<void> moments(BuildContext c, List<String> spotIds, {int start = 0, String? authorId}) {
    Analytics.capture('moments_viewed', {'count': spotIds.length});
    Analytics.screen('moments');
    return
      // Durchsichtige Route mit Überblendung: die Kachel wächst per Hero ins
      // Vollbild, beim Runterziehen sieht man das Home dahinter.
      Navigator.of(c, rootNavigator: true).push(PageRouteBuilder(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 320),
        pageBuilder: (_, __, ___) => MomentViewer(spotIds: spotIds, start: start, authorId: authorId),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
      ));
  }
  static Future<void> postMoment(BuildContext c, {LoclSpot? spot}) => _push(c, PostMomentScreen(preselected: spot), fullscreen: true);

  /// Kamera-Knopf in der Mitte der Tab-Leiste.
  static Future<void> camera(BuildContext c, {LoclSpot? spot}) => _push(c, PostMomentScreen(preselected: spot), fullscreen: true);
  static Future<void> search(BuildContext c) => _push(c, const SearchScreen());

  /// Karte: im Tab, wenn wir in der Hauptansicht sind, sonst als eigene Seite.
  static Future<void> map(BuildContext c) async {
    if (ShellScreen.goTo(c, ShellTab.home)) return;
    await _push(c, const MapScreen());
  }

  static Future<void> trip(BuildContext c, {String? prompt}) => _push(c, TripScreen(prompt: prompt));
  static Future<void> cityList(BuildContext c, {required String title, required String category, required Color color, double maxKm = 25, double minKm = 0}) =>
      _push(c, CityListScreen(title: title, category: category, color: color, maxKm: maxKm, minKm: minKm));
  static Future<void> lists(BuildContext c) => _push(c, const ListsScreen(pushed: true));
  static Future<void> events(BuildContext c) => _push(c, const EventsScreen(pushed: true));
  static Future<void> friends(BuildContext c) => _push(c, const FriendsScreen());
  static Future<void> settings(BuildContext c) => _push(c, const SettingsScreen());
  static Future<void> inbox(BuildContext c) => _push(c, const InboxScreen());
  static Future<void> bell(BuildContext c, {bool notifications = false}) => _push(c, BellScreen(notifications: notifications));
  static Future<void> dm(BuildContext c, LoclPerson p) => _push(c, ChatScreen.dm(partner: p));
}

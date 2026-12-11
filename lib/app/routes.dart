import 'package:flutter/material.dart';
import 'data/models.dart';
import 'screens/chat_screen.dart';
import 'screens/event_screen.dart';
import 'screens/friends_screen.dart';
import 'screens/group_screen.dart';
import 'screens/list_screen.dart';
import 'screens/map_screen.dart';
import 'screens/moment_viewer.dart';
import 'screens/person_screen.dart';
import 'screens/post_moment_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/spot_screen.dart';
import 'screens/trip_screen.dart';

/// Navigation zwischen den Seiten. Alles hier liegt über der Tab-Leiste.
class LoclRoutes {
  LoclRoutes._();

  static Future<T?> _push<T>(BuildContext c, Widget page, {bool fullscreen = false}) =>
      Navigator.of(c, rootNavigator: true).push<T>(MaterialPageRoute(builder: (_) => page, fullscreenDialog: fullscreen));

  static Future<void> spot(BuildContext c, LoclSpot s) => _push(c, SpotScreen(spot: s));
  static Future<void> list(BuildContext c, LoclList l) => _push(c, ListScreen(list: l));
  static Future<void> event(BuildContext c, LoclEvent e) => _push(c, EventScreen(event: e));
  static Future<void> group(BuildContext c, LoclGroup g) => _push(c, GroupScreen(group: g));
  static Future<void> person(BuildContext c, LoclPerson p) => _push(c, PersonScreen(person: p));
  static Future<void> moments(BuildContext c, List<String> spotIds, {int start = 0}) =>
      _push(c, MomentViewer(spotIds: spotIds, start: start), fullscreen: true);
  static Future<void> postMoment(BuildContext c, {LoclSpot? spot}) => _push(c, PostMomentScreen(preselected: spot), fullscreen: true);
  static Future<void> search(BuildContext c) => _push(c, const SearchScreen());
  static Future<void> map(BuildContext c) => _push(c, const MapScreen());
  static Future<void> trip(BuildContext c) => _push(c, const TripScreen());
  static Future<void> friends(BuildContext c) => _push(c, const FriendsScreen());
  static Future<void> settings(BuildContext c) => _push(c, const SettingsScreen());
  static Future<void> inbox(BuildContext c) => _push(c, const InboxScreen());
  static Future<void> dm(BuildContext c, LoclPerson p) => _push(c, ChatScreen.dm(partner: p));
  static Future<void> groupChat(BuildContext c, LoclGroup g) => _push(c, ChatScreen.group(group: g));
}

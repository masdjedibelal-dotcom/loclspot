import 'package:flutter/material.dart';
import 'screens/creator_screen.dart';
import 'screens/list_screen.dart';
import 'screens/meetup_screen.dart';
import 'screens/spot_screen.dart';
import 'screens/trip_screen.dart';

/// Navigation zwischen den Detailseiten.
class LoclRoutes {
  LoclRoutes._();

  static Future<void> _push(BuildContext c, Widget page) =>
      Navigator.of(c).push(MaterialPageRoute(builder: (_) => page));

  static Future<void> spot(BuildContext c, String id) => _push(c, SpotScreen(spotId: id));
  static Future<void> list(BuildContext c, String id) => _push(c, ListScreen(listId: id));
  static Future<void> creator(BuildContext c, String id) => _push(c, CreatorScreen(personId: id));
  static Future<void> meetup(BuildContext c, String id) => _push(c, MeetupScreen(meetupId: id));
  static Future<void> trip(BuildContext c) => _push(c, const TripScreen());
}

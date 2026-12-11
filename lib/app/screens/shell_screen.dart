import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import 'community_screen.dart';
import 'feed_screen.dart';
import 'lists_screen.dart';
import 'map_screen.dart';
import 'profile_screen.dart';

/// Hauptansicht mit der schwebenden Tab-Leiste.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<ShellScreen> createState() => ShellScreenState();
}

class ShellScreenState extends State<ShellScreen> {
  late int _tab = widget.initialTab;

  void selectTab(int i) => setState(() => _tab = i);

  static const _pages = [FeedScreen(), MapScreen(), ListsScreen(), CommunityScreen(), ProfileScreen()];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: Stack(children: [
        Positioned.fill(child: IndexedStack(index: _tab, children: _pages)),
        Positioned(
          left: 14, right: 14,
          bottom: 14 + MediaQuery.paddingOf(context).bottom * 0.5,
          child: LoclTabBar(items: LoclTabBar.defaultItems, currentIndex: _tab, onTap: selectTab),
        ),
      ]),
    );
  }
}

/// Abstand unten, damit Inhalte nicht unter der Tab-Leiste verschwinden.
double tabBarSpace(BuildContext context) => 100 + MediaQuery.paddingOf(context).bottom * 0.5;

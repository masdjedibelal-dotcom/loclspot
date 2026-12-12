import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../routes.dart';
import 'home_screen.dart';
import 'groups_screen.dart';
import 'lists_screen.dart';
import 'profile_screen.dart';

/// Die vier Tabs neben dem Kamera-Knopf.
enum ShellTab { home, discover, community, profile }

/// Hauptansicht mit der schwebenden Tab-Leiste:
/// Home (Karte) · Entdecken · (Kamera) · Community · Profil.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key, this.initialTab = 0});
  final int initialTab;

  /// Wechselt zum Tab, wenn [c] in der Hauptansicht liegt. false, wenn nicht
  /// (z. B. auf einer geöffneten Seite darüber).
  static bool goTo(BuildContext c, ShellTab tab) {
    final shell = c.findAncestorStateOfType<ShellScreenState>();
    if (shell == null) return false;
    shell.selectTab(tab.index);
    return true;
  }

  @override
  State<ShellScreen> createState() => ShellScreenState();
}

class ShellScreenState extends State<ShellScreen> {
  late int _tab = widget.initialTab.clamp(0, ShellTab.values.length - 1);

  void selectTab(int i) => setState(() => _tab = i);

  static const _pages = [HomeScreen(), ListsScreen(), GroupsScreen(), ProfileScreen()];

  @override
  Widget build(BuildContext context) {
    // Bei offener Tastatur verschwindet die Tab-Leiste.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      extendBody: true,
      resizeToAvoidBottomInset: false,
      body: Stack(children: [
        Positioned.fill(child: IndexedStack(index: _tab, children: _pages)),
        if (!keyboard)
          Positioned(
            left: 14, right: 14,
            bottom: 14 + MediaQuery.paddingOf(context).bottom * 0.5,
            child: LoclTabBar(
              items: LoclTabBar.defaultItems,
              currentIndex: _tab,
              onTap: selectTab,
              onCenter: () => LoclRoutes.camera(context),
            ),
          ),
      ]),
    );
  }
}

/// Abstand unten, damit Inhalte nicht unter der Tab-Leiste verschwinden.
double tabBarSpace(BuildContext context) => 100 + MediaQuery.paddingOf(context).bottom * 0.5;

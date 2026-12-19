import '../data/analytics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import '../data/push.dart';
import '../data/share_links.dart';
import '../widgets/common.dart';
import '../../design/locl_design.dart';
import '../routes.dart';
import 'home_screen.dart';
import 'groups_screen.dart';
import 'lists_screen.dart';
import 'profile_screen.dart';
import '../widgets/coach.dart';

/// Die vier Tabs neben dem Kamera-Knopf.
enum ShellTab { home, discover, community, profile }

/// Hauptansicht mit der schwebenden Tab-Leiste:
/// Home (Karte) · Picks · (Kamera) · Community · Profil.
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

  /// Beim Runterscrollen wird die Leiste kleiner, beim Hochscrollen wieder groß.
  bool _small = false;

  int get tab => _tab;

  /// Tabs werden erst beim ersten Öffnen gebaut (und laden erst dann).
  late final Set<int> _seen = {_tab};

  void selectTab(int i) => setState(() {
        if (i != _tab) Analytics.screen('tab_${ShellTab.values[i.clamp(0, ShellTab.values.length - 1)].name}');
        _tab = i;
        _seen.add(i);
        _small = false;
      });

  bool _onScroll(ScrollUpdateNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    final d = n.scrollDelta ?? 0;
    final small = n.metrics.pixels <= 8 ? false : (d > 4 ? true : (d < -4 ? false : _small));
    if (small != _small) setState(() => _small = small);
    return false;
  }

  static const _pages = [HomeScreen(), ListsScreen(), GroupsScreen(), ProfileScreen()];

  void _mapChanged() => setState(() {});

  @override
  void dispose() {
    homeMapOpen.removeListener(_mapChanged);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    Analytics.screen('tab_${ShellTab.values[_tab].name}');
    homeMapOpen.addListener(_mapChanged);
    // Push: nach dem ersten Bild fragen, damit die App schon zu sehen ist.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) PushService.start(context.getInheritedWidgetOfExactType<StoreScope>()!.store, () => context);
      // Teilen-Links (dale.app/a/…) erst nach dem ersten Bild öffnen.
      if (mounted) ShareLinks.start();
    });
  }

  @override
  Widget build(BuildContext context) {
    // Bei offener Tastatur verschwindet die Tab-Leiste.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      extendBody: true,
      resizeToAvoidBottomInset: false,
      body: Stack(children: [
        Positioned.fill(
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: _onScroll,
            child: PauseWhenCovered(
              child: IndexedStack(index: _tab, children: [
                for (final (i, p) in _pages.indexed) _seen.contains(i) ? StoreGate(active: i == _tab, child: p) : const SizedBox.shrink(),
              ]),
            ),
          ),
        ),
        // Belal 16.12.: Karten, die unter der Tab-Leiste durchlaufen, haben
        // neben und unter der Leiste noch auf Tipps reagiert. Der Streifen
        // schluckt alles, was dort ankommt. Auf der großen Karte bleibt er weg,
        // damit man sie auch am unteren Rand verschieben kann.
        if (!keyboard && !(homeMapOpen.value && _tab == 0))
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: (_small ? 8 + 54 : 14 + 64) + MediaQuery.paddingOf(context).bottom * 0.5,
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {}),
          ),
        if (!keyboard)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            // Liquid Glass (Belal 18.12.): Die Leiste bleibt immer breit, auch
            // auf der Karte und beim Scrollen. Vorher rückte sie auf 54 pt je
            // Seite ein und wirkte klein und mittig gedrängt.
            left: 16,
            right: 16,
            bottom: (_small ? 8 : 14) + MediaQuery.paddingOf(context).bottom * 0.5,
            child: ValueListenableBuilder<bool>(
              valueListenable: homeMapOpen,
              // Eigener Kontext: nur die Leiste hört auf den Store, nicht die ganze
              // Hauptansicht (die sonst bei jeder Änderung neu baut, auch verdeckt).
              builder: (bar, _, __) => TourTarget(id: 'tabs', child: LoclTabBar(
                // Beim Runterscrollen flacher (ohne Text), aber gleich breit.
                small: _small,
                items: [
                  for (final (i, it) in LoclTabBar.defaultItems.indexed)
                    // Community-Punkt: jemand fragt für dein Gesuch an.
                    i == 2 && bar.store.openRequests > 0 ? LoclTabItem(icon: it.icon, label: it.label, dot: true) : it,
                ],
                currentIndex: _tab,
                onTap: (i) {
                  HapticFeedback.selectionClick();
                  // Belal 15.12.: Toast verschwindet beim Tab-Wechsel.
                  if (i != _tab) clearLoclSnack();
                  selectTab(i);
                },
                onCenter: () => LoclRoutes.camera(context),
              )),
            ),
          ),
      ]),
    );
  }
}

/// Abstand unten, damit Inhalte nicht unter der Tab-Leiste verschwinden.
double tabBarSpace(BuildContext context) => 100 + MediaQuery.paddingOf(context).bottom * 0.5;

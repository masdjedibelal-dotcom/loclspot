import '../data/analytics.dart';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/locl_store.dart';
import '../data/models.dart';
import 'spot_map.dart' show categoryIcon;

/// Stellt den [LoclStore] im Baum bereit und baut bei Änderungen neu.
/// [notifier] erlaubt ein Tor (siehe [StoreGate]): verdeckte Seiten hören
/// dann nicht mehr mit.
class StoreScope extends InheritedNotifier<Listenable> {
  StoreScope({super.key, required this.store, Listenable? notifier, required super.child}) : super(notifier: notifier ?? store);
  final LoclStore store;

  static LoclStore of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StoreScope>()!.store;
}

/// Performance (Belal 14.12.): Nur sichtbare Seiten bauen bei neuen Daten neu.
/// Verdeckte Tabs und Seiten unter der aktuellen merken sich nur, dass sich
/// etwas geändert hat, und zeichnen einmal, sobald sie wieder sichtbar sind.
/// Animationen pausieren dort ebenfalls.
class StoreGate extends StatefulWidget {
  const StoreGate({super.key, this.active, required this.child});

  /// null = sichtbar, solange die eigene Seite oben liegt.
  final bool? active;
  final Widget child;

  @override
  State<StoreGate> createState() => _StoreGateState();
}

class _GateNotifier extends ChangeNotifier {
  void fire() => notifyListeners();
}

class _StoreGateState extends State<StoreGate> {
  final _gate = _GateNotifier();
  LoclStore? _store;
  bool _dirty = false;
  bool _active = true;

  /// Ruckeln beim Seitenwechsel (Belal 14.12., Build 74): Solange die Seite
  /// hinein- oder hinausfährt oder gerade wieder freigelegt wird, kein
  /// Neuaufbau. Neue Daten werden gemerkt und erst danach gezeichnet, also
  /// nicht mitten in der Animation (z. B. Home, wenn ein Chat geschlossen wird).
  late final _motion = RouteMotionWatcher(_settle);

  void _changed() {
    if (_active && _motion.settled) {
      _gate.fire();
    } else {
      _dirty = true;
    }
  }

  void _settle() {
    if (_dirty && _active && _motion.settled && mounted) {
      _dirty = false;
      _gate.fire();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = context.getInheritedWidgetOfExactType<StoreScope>()!.store;
    if (!identical(s, _store)) {
      _store?.removeListener(_changed);
      _store = s..addListener(_changed);
    }
    _motion.attach(ModalRoute.of(context));
  }

  @override
  void dispose() {
    _motion.detach();
    _store?.removeListener(_changed);
    _gate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = (widget.active ?? true) && (ModalRoute.isCurrentOf(context) ?? true);
    final wake = active && !_active && _dirty;
    _active = active;
    // Nach diesem Bild einmal nachzeichnen, was verpasst wurde. Fährt die
    // Seite noch (Zurück-Wischen), holt [_settle] das am Ende nach.
    if (wake) WidgetsBinding.instance.addPostFrameCallback((_) => _settle());
    return TickerMode(enabled: active, child: StoreScope(store: _store!, notifier: _gate, child: widget.child));
  }
}

extension StoreContext on BuildContext {
  LoclStore get store => StoreScope.of(this);
}

/// Runder Icon-Button, 44 px. [glass] für Knöpfe über Bildern.
class RoundIconButton extends StatelessWidget {
  RoundIconButton({
    super.key,
    required this.icon,
    required this.label,
    this.onPressed,
    this.glass = false,
    Color? background,
    Color? foreground,
    // Einheitlich: neutraler, leicht grauer Kreis (kein Pink) für Zurück, Schließen, Teilen, Speichern.
  })  : background = background ?? LoclColors.ink.withValues(alpha: 0.06),
        foreground = foreground ?? LoclColors.ink;

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool glass;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: glass ? LoclColors.white.withValues(alpha: 0.75) : background,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(width: 44, height: 44, child: DaleIcon(icon, size: 22, color: foreground)),
      ),
    );
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      // Unschärfe nur, wenn die Seite ruhig liegt (nicht im Seitenwechsel).
      child: glass
          ? ClipOval(child: RouteSettledBuilder(builder: (_, settled) => BackdropFilter(enabled: settled, filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20), child: button)))
          : button,
    );
  }
}

class BackButtonRound extends StatelessWidget {
  const BackButtonRound({super.key, this.glass = false});
  final bool glass;
  @override
  Widget build(BuildContext context) => RoundIconButton(
        icon: Icons.arrow_back_ios_new_rounded,
        label: 'Zurück',
        glass: glass,
        onPressed: () => Navigator.of(context).maybePop(),
      );
}

/// Große Farbfläche mit Stichwort oder Foto für Hero-Bereiche.
class SpotHero extends StatelessWidget {
  SpotHero({super.key, required this.spot, this.imageUrl, this.height = 330, this.wordSize = 132});
  final LoclSpot spot;
  final String? imageUrl;
  final double height;
  final double wordSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      color: spotTileColor,
      child: imageUrl != null ? NetImage(imageUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _word()) : _word(),
    );
  }

  Widget _word() => ClipRect(
        child: OverflowBox(
          maxWidth: double.infinity,
          alignment: Alignment.centerLeft,
          child: Transform.rotate(
            angle: -0.12,
            child: ExcludeSemantics(
              child: Text(spot.moodWord, style: LoclType.title.copyWith(fontSize: wordSize, letterSpacing: -6, color: LoclColors.ink.withValues(alpha: 0.2))),
            ),
          ),
        ),
      );
}

/// Kleine Info-Pille (Bewertung, Öffnungszeit, Entfernung).
class InfoPill extends StatelessWidget {
  InfoPill(this.text, {super.key, Color? color}) : color = color ?? LoclColors.lilac;
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700, fontSize: 13)),
      );
}

LoclAvatar personAvatar(LoclPerson p, {double size = 36, bool ring = false}) => LoclAvatar(
      initials: p.initials,
      imageUrl: p.avatarUrl,
      background: p.color,
      size: size,
      storyRing: ring,
    );

/// Weißer Kasten mit weichem Schatten.
class SoftCard extends StatelessWidget {
  SoftCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), Color? color, this.onTap, this.radius = 22})
      : color = color ?? LoclColors.card; // Belal 14.12.: im Dunkeln erhöhtes Grau statt Schwarz
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final VoidCallback? onTap;
  final double radius;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        scale: 0.975,
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(radius),
            // Im Dunkelmodus trägt ein feiner Rand statt eines unsichtbaren Schattens.
            border: LoclColors.dark && color == LoclColors.card ? Border.all(color: LoclColors.line) : null,
            boxShadow: color == LoclColors.card && !LoclColors.dark ? const [BoxShadow(color: Color(0x0F111111), blurRadius: 14, offset: Offset(0, 4))] : null,
          ),
          child: child,
        ),
      );
}

/// Belal 15.12.: Toasts verschwinden sofort, sobald man die Seite wechselt.
/// Gehört an MaterialApp (scaffoldMessengerKey + navigatorObservers).
final loclMessengerKey = GlobalKey<ScaffoldMessengerState>();
DateTime _lastSnackAt = DateTime.fromMillisecondsSinceEpoch(0);

/// Entfernt den aktuellen Toast. Einer, der gerade erst gezeigt wurde
/// (z. B. "Gelöscht" direkt vor dem Zurückgehen), ist für die neue Seite
/// gedacht und bleibt.
void clearLoclSnack() {
  if (DateTime.now().difference(_lastSnackAt) < const Duration(milliseconds: 400)) return;
  loclMessengerKey.currentState?.removeCurrentSnackBar();
}

/// Räumt Toasts bei jedem Seitenwechsel weg (nur ganze Seiten, nicht
/// Dialoge oder Blätter, sonst wäre z. B. "Gesendet" nach einem Blatt weg).
class SnackOnRouteChange extends NavigatorObserver {
  void _check(Route<dynamic>? r) {
    if (r is PageRoute) clearLoclSnack();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _check(route);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _check(route);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _check(newRoute);
}

void showLoclSnack(BuildContext context, String text) {
  _lastSnackAt = DateTime.now();
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text, style: LoclType.textStrong.copyWith(color: LoclColors.white)),
      backgroundColor: LoclColors.ink,
      behavior: SnackBarBehavior.floating,
      shape: const StadiumBorder(),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 100),
    ));
}

/// Eingabefeld im locl-Look (Flieder, rund).
InputDecoration loclInput(String label, {String? hint}) => InputDecoration(
      labelText: label,
      hintText: hint,
      // Belal 14.12.: mehrzeilige Felder wie in anderen Apps, Label oben links.
      alignLabelWithHint: true,
      // Zeichenzähler sichtbar (z. B. 12/140), klein und grau.
      counterStyle: LoclType.meta.copyWith(fontSize: 11),
      filled: true,
      fillColor: LoclColors.ink.withValues(alpha: 0.05),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    );

/// Hinweis-Kachel, wenn es noch nichts zu zeigen gibt.
class EmptyCard extends StatelessWidget {
  const EmptyCard({super.key, required this.title, this.action, this.onAction, this.icon = Icons.info_outline_rounded});

  /// Ein Satz, ohne Punkt: "Noch keine …" (selbst anlegen) oder
  /// "Gerade keine … in deiner Nähe" (live). Keine Erklärtexte.
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final IconData icon;

  // Belal 14.12.: keine farbigen oder grauen Leer-Kästen mehr. Nur ein
  // schlichter Satz wie in anderen Apps, dahinter höchstens ein Textlink.
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: title.endsWith('.') ? title : '$title.'),
            if (action != null && onAction != null) ...[
              const TextSpan(text: ' '),
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: GestureDetector(
                  onTap: onAction,
                  child: Text('${action!} ›', style: LoclType.textStrong.copyWith(fontSize: 15, color: LoclColors.pink)),
                ),
              ),
            ],
          ]),
          style: LoclType.text.copyWith(fontSize: 15, color: LoclColors.grey),
        ),
      );
}

/// Schräger dale-Sticker für Leer-Zustände (fremde Symbole → Aktivitäts-Sticker).
class EmptySticker extends StatelessWidget {
  const EmptySticker(this.icon, {super.key, this.size = 40});
  final IconData icon;
  final double size;
  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: -0.12,
        child: DaleIcon(icon.fontFamily == 'DaleIcons' ? icon : DaleIcons.activity, size: size, color: LoclColors.pink),
      );
}

/// Leer-Zustand ohne Karte: graues Symbol + ein Satz. Überall gleich.
class EmptyLine extends StatelessWidget {
  const EmptyLine(this.text, {super.key, this.icon = Icons.info_outline_rounded, this.center = false});
  final String text;
  final IconData icon;
  final bool center;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: center ? MainAxisSize.min : MainAxisSize.max,
        mainAxisAlignment: center ? MainAxisAlignment.center : MainAxisAlignment.start,
        children: [
          DaleIcon(icon, size: 20, color: LoclColors.grey),
          const SizedBox(width: 10),
          Flexible(child: Text(text, style: LoclType.textStrong.copyWith(fontSize: 15, color: LoclColors.grey))),
        ],
      );
}

/// Leer-Zustand mittig auf einer leeren Seite/Liste.
class EmptyCenter extends StatelessWidget {
  const EmptyCenter(this.text, {super.key, this.icon = Icons.info_outline_rounded});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            EmptySticker(icon, size: 52),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: LoclType.textStrong.copyWith(fontSize: 15, color: LoclColors.grey)),
          ]),
        ),
      );
}

/// Quellenhinweis unter Orten. Mit [osm]: Name/Art/Öffnungszeiten aus
/// OpenStreetMap (ODbL verlangt "© OpenStreetMap-Mitwirkende"), Bewertung von
/// Google. Fotos kommen von Wikimedia Commons, wo es eines gibt, sonst von
/// Google. Mit [photo] nennt die Zeile Urheber und Lizenz dieses Fotos und
/// führt per Tipp zur Seite des Fotos (Belal 15.12.: Nachweise hinten).
class GoogleAttribution extends StatelessWidget {
  const GoogleAttribution({super.key, this.osm = false, this.photo, this.onPhotoTap});
  final bool osm;
  final SpotPhoto? photo;
  final VoidCallback? onPhotoTap;
  @override
  Widget build(BuildContext context) {
    final style = LoclType.meta.copyWith(fontSize: 10, color: LoclColors.grey.withValues(alpha: 0.6));
    if (photo == null) {
      return Text(osm ? 'Ortsdaten © OpenStreetMap-Mitwirkende · Fotos Google und Wikimedia Commons' : 'Google', style: style);
    }
    final line = Text('${osm ? 'Ortsdaten © OpenStreetMap-Mitwirkende\n' : ''}${photo!.line}',
        textAlign: TextAlign.center, style: style);
    if (onPhotoTap == null || photo!.page == null) return line;
    return Semantics(
      link: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPhotoTap,
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12), child: line),
      ),
    );
  }
}

/// Abzeichen „dale Team“ für Profile der dale-Redaktion (profiles.is_demo).
class DemoBadge extends StatelessWidget {
  const DemoBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: LoclColors.ink.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(6)),
        child: Text('dale Team', style: LoclType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w800, color: LoclColors.ink)),
      );
}

/// Grüner Live-Punkt mit "3 gerade hier".
/// Pulsierender grüner Punkt: hier passiert gerade etwas.
class LiveDot extends StatefulWidget {
  const LiveDot({super.key, this.size = 9, this.color = LoclColors.mint, this.gradient = false});
  final double size;
  final Color color;

  /// dale-Verlauf statt einer Farbe (Belal 13.12.: Weiß sieht man nicht).
  final bool gradient;
  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void initState() {
    super.initState();
    // Bei "Bewegung reduzieren" ruhig bleiben.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) _c.repeat(reverse: true);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 1.0, end: 0.35).animate(_c),
        child: Container(
            width: widget.size,
            height: widget.size,
            decoration:
                BoxDecoration(color: widget.gradient ? null : widget.color, gradient: widget.gradient ? LoclColors.gradient : null, shape: BoxShape.circle)),
      );
}

class LivePill extends StatelessWidget {
  const LivePill({super.key, required this.count, this.compact = false, this.onPhoto = false});
  final int count;
  final bool compact;

  /// Auf Fotos: dunkle Pille mit weißer Schrift, damit sie nicht untergeht.
  final bool onPhoto;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 10, vertical: compact ? 3 : 5),
        decoration: BoxDecoration(
            color: onPhoto ? Colors.black.withValues(alpha: 0.5) : LoclColors.mint.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          LiveDot(size: onPhoto ? 8 : 7),
          const SizedBox(width: 6),
          Text(compact ? '$count' : (count == 1 ? '1 Person gerade hier' : '$count gerade hier'),
              style: LoclType.meta.copyWith(color: onPhoto ? Colors.white : LoclColors.ink, fontWeight: FontWeight.w800, fontSize: compact ? 11 : 13)),
        ]),
      );
}

/// Wischkarten: eine Karte im Fokus, die Nachbarn schauen klein hervor.
class SwipeCards extends StatefulWidget {
  const SwipeCards({super.key, required this.count, required this.itemBuilder, this.height = 190, this.fraction = 0.86});
  final int count;
  final IndexedWidgetBuilder itemBuilder;
  final double height;
  final double fraction;
  @override
  State<SwipeCards> createState() => _SwipeCardsState();
}

class _SwipeCardsState extends State<SwipeCards> {
  late final PageController _ctrl = PageController(viewportFraction: widget.fraction);
  double _page = 0;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() => setState(() => _page = _ctrl.page ?? 0));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          height: widget.height,
          child: PageView.builder(
            controller: _ctrl,
            padEnds: widget.count == 1,
            itemCount: widget.count,
            itemBuilder: (c, i) {
              final d = (_page - i).abs().clamp(0.0, 1.0);
              return Transform.scale(
                scale: 1 - 0.06 * d,
                child: Opacity(
                  opacity: 1 - 0.35 * d,
                  child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: widget.itemBuilder(c, i)),
                ),
              );
            },
          ),
        ),
        if (widget.count > 1) ...[
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < widget.count && i < 8; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: _page.round() == i ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: _page.round() == i ? LoclColors.ink : LoclColors.ink.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ]),
        ],
      ]);
}

/// Einheitliche Kopfzeile: runder Zurück-Knopf links, Titel mittig, Aktionen rechts.
PreferredSizeWidget loclAppBar(String title, {List<Widget> actions = const [], Color? background, Widget? titleWidget, bool back = true}) => AppBar(
      automaticallyImplyLeading: false,
      leadingWidth: back ? 64 : 0,
      leading: back ? const Padding(padding: EdgeInsets.only(left: 12), child: Center(child: BackButtonRound())) : null,
      backgroundColor: background ?? LoclColors.white,
      surfaceTintColor: Colors.transparent,
      foregroundColor: LoclColors.ink,
      centerTitle: true,
      titleSpacing: back ? 0 : 16,
      title: titleWidget ?? Text(title, style: LoclType.pageTitle),
      actions: [for (final a in actions) Padding(padding: const EdgeInsets.only(left: 6), child: a), const SizedBox(width: 12)],
    );

/// Einheitlicher "Alle ›"-Link rechts neben Bereichs-Titeln (Belal 14.12.).
/// Erstellen gibt es nur auf der "Alle"-Seite, oben rechts als rundes Plus.
class AllLink extends StatelessWidget {
  const AllLink({super.key, required this.onPressed, this.label = 'Alle'});
  final VoidCallback onPressed;
  final String label;
  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(foregroundColor: LoclColors.ink),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: LoclType.textStrong.copyWith(color: LoclColors.ink, fontSize: 14)),
          Icon(Icons.chevron_right_rounded, size: 18, color: LoclColors.ink),
        ]),
      );
}

/// Letztes Element einer Wischreihe ("Mehr sehen", "Alle ansehen"): keine
/// Karte, nur rundes Icon mit Text darunter wie "Posten" bei den Momenten
/// (Belal 14.12.). Bleibt so auch im Dunkelmodus ohne helle Fläche.
class MoreTile extends StatelessWidget {
  const MoreTile({super.key, required this.icon, required this.label, this.sub, required this.onTap, this.semantics});
  final IconData icon;
  final String label;
  final String? sub;
  final VoidCallback onTap;
  final String? semantics;
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          button: true,
          label: semantics ?? label,
          excludeSemantics: true,
          child: Pressable(
            onTap: onTap,
            child: SizedBox(
              width: 112,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: LoclColors.ink, shape: BoxShape.circle),
                  child: Center(child: DaleIcon(icon, size: 24, color: LoclColors.white)),
                ),
                const SizedBox(height: 8),
                Text(label,
                    textAlign: TextAlign.center,
                    style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w800)),
                if (sub != null)
                  Text(sub!, textAlign: TextAlign.center, style: LoclType.meta.copyWith(color: LoclColors.grey, fontSize: 12)),
              ]),
            ),
          ),
        ),
      );
}

/// Einheitlicher "Neu"-Knopf in Kopfzeilen (rundes Plus).
class AddButtonRound extends StatelessWidget {
  const AddButtonRound({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => RoundIconButton(icon: Icons.add_rounded, label: label, onPressed: onPressed);
}

/// Menüeintrag für Popup-Menüs: Symbol + normale Schrift, Gefährliches rot.
PopupMenuItem<T> loclMenuItem<T>(T value, IconData icon, String label, {bool destructive = false}) {
  final color = destructive ? const Color(0xFFE5484D) : LoclColors.ink;
  return PopupMenuItem<T>(
    value: value,
    height: 46,
    child: Row(children: [
      Expanded(child: Text(label, style: LoclType.menu.copyWith(color: color))),
      const SizedBox(width: 16),
      DaleIcon(icon, size: 20, color: color),
    ]),
  );
}

/// Milchglas wie bei iOS (Liquid Glass): für Menüs, Blätter und Overlays.
class LoclGlass extends StatelessWidget {
  const LoclGlass({super.key, required this.child, this.radius = 16, this.padding = EdgeInsets.zero, this.borderRadius});
  final Widget child;
  final double radius;
  final EdgeInsets padding;
  final BorderRadius? borderRadius;
  @override
  Widget build(BuildContext context) {
    final br = borderRadius ?? BorderRadius.circular(radius);
    // Belal 14.12.: echtes Liquid Glass, milchig mit glitzernder Kante.
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: br,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.10), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: LiquidGlass(borderRadius: br, padding: padding, milk: 0.66, child: child),
      ),
    );
  }
}

/// Eintrag für [showGlassMenu].
class GlassMenuItem<T> {
  const GlassMenuItem(this.value, this.icon, this.label, {this.destructive = false, this.selected = false, this.subtitle});
  final T value;
  final IconData icon;
  final String label;
  final bool destructive;
  final bool selected;

  /// Kleine graue Zeile unter dem Namen (z. B. "Geht nur an deine Freunde").
  final String? subtitle;
}

/// Menü wie die iOS-Kontextmenüs (Belal 14.12.: hochwertiger): Glas mit
/// weichem Schatten, Einträge mit feinen Trennlinien, Symbol rechts,
/// optional eine graue Unterzeile. Öffnet am Knopf [anchor], rechtsbündig
/// wenn der Knopf rechts sitzt, und nach oben, wenn unten kein Platz ist.
Future<T?> showGlassMenu<T>(BuildContext anchor, List<GlassMenuItem<T>> items, {double width = 250}) {
  final box = anchor.findRenderObject() as RenderBox?;
  final origin = box == null ? Offset.zero : box.localToGlobal(Offset.zero);
  final size = box?.size ?? Size.zero;
  return showGeneralDialog<T>(
    context: anchor,
    barrierDismissible: true,
    barrierLabel: 'Schließen',
    barrierColor: Colors.black.withValues(alpha: 0.18),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, __) {
      final screen = MediaQuery.sizeOf(ctx);
      final pad = MediaQuery.paddingOf(ctx);
      final rightSide = origin.dx + size.width / 2 > screen.width / 2;
      final left = (rightSide ? origin.dx + size.width - width : origin.dx).clamp(12.0, screen.width - width - 12);
      final estH = items.fold<double>(0, (h, it) => h + (it.subtitle == null ? 48 : 64));
      final below = origin.dy + size.height + 8 + estH < screen.height - pad.bottom - 90;
      final align = Alignment(rightSide ? 1 : -1, below ? -1 : 1);
      return Stack(children: [
        Positioned(
          left: left,
          width: width,
          top: below ? origin.dy + size.height + 8 : null,
          bottom: below ? null : screen.height - origin.dy + 8,
          child: _MenuScale(alignment: align, child: ContextMenuList<T>(items: items, onPick: (v) => Navigator.pop(ctx, v))),
        ),
      ]);
    },
    transitionBuilder: (_, a, __, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
  );
}

/// Die eine Menü-Fläche für alle Popover (Belal 14.12.): klar wie bei iOS,
/// fast deckendes Weiß mit Unschärfe dahinter, weicher Schatten, feine
/// Trennlinien, Symbol rechts, gefährliche Einträge kräftig rot.
class ContextMenuList<T> extends StatelessWidget {
  const ContextMenuList({super.key, required this.items, required this.onPick});
  final List<GlassMenuItem<T>> items;
  final ValueChanged<T> onPick;

  static const red = Color(0xFFE0281E);

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 32, offset: const Offset(0, 12)),
            BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 2),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Material(
              color: LoclColors.dark ? const Color(0xF02A2A2C) : const Color(0xF5FFFFFF),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, it) in items.indexed) ...[
                  if (i > 0) Divider(height: 0.5, thickness: 0.5, color: LoclColors.ink.withValues(alpha: 0.12)),
                  InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onPick(it.value);
                    },
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: it.subtitle == null ? 13 : 11),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                            Text(it.label,
                                style: LoclType.menu.copyWith(
                                    fontSize: 16,
                                    color: it.destructive ? red : LoclColors.ink,
                                    fontWeight: it.selected || it.subtitle != null ? FontWeight.w600 : FontWeight.w400)),
                            if (it.subtitle != null) ...[
                              const SizedBox(height: 2),
                              Text(it.subtitle!, style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.grey)),
                            ],
                          ]),
                        ),
                        const SizedBox(width: 12),
                        it.icon.fontFamily == 'DaleIcons'
                            ? DaleIcon(it.icon, size: 21, color: it.destructive ? red : LoclColors.ink)
                            : Icon(it.selected ? Icons.check_rounded : it.icon, size: 21, color: it.destructive ? red : LoclColors.ink),
                      ]),
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ),
      );
}

/// Federndes Aufgehen vom Knopf aus, wie bei iOS.
class _MenuScale extends StatelessWidget {
  const _MenuScale({required this.alignment, required this.child});
  final Alignment alignment;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final a = ModalRoute.of(context)?.animation;
    if (a == null) return child;
    return ScaleTransition(
      alignment: alignment,
      scale: Tween(begin: 0.6, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn)),
      child: child,
    );
  }
}

/// Belal 14.12.: Liegt ein Blatt, Menü oder eine andere Seite über diesem
/// Inhalt, läuft im Hintergrund nichts weiter (Laufbänder, Storys, Puls).
/// Timer fragen das vor jedem Schritt ab.
bool isCovered(BuildContext context) => ModalRoute.isCurrentOf(context) == false || !TickerMode.valuesOf(context).enabled;

/// Hält Animationen im Hintergrund an, solange etwas darüber offen ist.
class PauseWhenCovered extends StatelessWidget {
  const PauseWhenCovered({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TickerMode(enabled: ModalRoute.isCurrentOf(context) ?? true, child: child);
}

/// Blatt von unten in Liquid Glass.
Future<T?> showGlassSheet<T>(BuildContext context, {required WidgetBuilder builder, bool scrollControlled = true}) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: scrollControlled,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
      // Hintergrund deutlich abdunkeln, wie bei anderen Apps.
      barrierColor: Colors.black.withValues(alpha: 0.45),
      // Belal 14.12.: Blätter und Karten deckend, Glas nur für Leisten,
      // Popover und Kreise um Symbole.
      builder: (c) => Container(
        decoration: BoxDecoration(
          color: LoclColors.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 24, offset: const Offset(0, -4))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            margin: const EdgeInsets.only(top: 10, bottom: 8),
            width: 38,
            height: 5,
            decoration: BoxDecoration(color: LoclColors.ink.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(3)),
          ),
          Flexible(child: _PullToClose(child: builder(c))),
        ]),
      ),
    );

/// Belal 14.12.: Blätter ließen sich nicht mit einem Wisch schließen, weil der
/// Inhalt den Wisch als Scrollen geschluckt hat. Jetzt: oben angekommen und
/// weiter nach unten gezogen (oder schnell gewischt) = Blatt zu.
class _PullToClose extends StatefulWidget {
  const _PullToClose({required this.child});
  final Widget child;
  @override
  State<_PullToClose> createState() => _PullToCloseState();
}

class _PullToCloseState extends State<_PullToClose> {
  double _pull = 0;
  bool _closing = false;

  void _close() {
    if (_closing) return;
    _closing = true;
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n is OverscrollNotification && n.overscroll < 0 && n.dragDetails != null) {
            _pull -= n.overscroll;
            if (_pull > 60) _close();
          } else if (n is ScrollEndNotification) {
            final v = n.dragDetails?.primaryVelocity ?? 0;
            if (n.metrics.pixels <= 0 && v > 700) _close();
            _pull = 0;
          } else if (n is ScrollUpdateNotification && n.metrics.pixels > 0) {
            _pull = 0;
          }
          return false;
        },
        child: SingleChildScrollView(physics: const ClampingScrollPhysics(), child: widget.child),
      );
}

/// "1 Mitglied" / "5 Mitglieder".
String membersText(int n) => n == 1 ? '1 Mitglied' : '$n Mitglieder';

/// Für Gruppen-Karten: unter 5 Mitgliedern "Neue Gruppe" statt "1 Mitglied",
/// das wirkte leer (Simulator-Test 14.12.).
String groupSizeText(int n) => n < 5 ? 'Neue Gruppe' : membersText(n);

/// Rückfrage in Liquid Glass statt Material-Dialog. Destruktive Aktion in Rot.
Future<bool> showGlassConfirm(BuildContext context,
    {required String title, String? text, required String action, bool destructive = true, String cancel = 'Abbrechen'}) async {
  final r = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: cancel,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 180),
    transitionBuilder: (c, a, _, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOut)), child: child),
    ),
    pageBuilder: (c, _, __) => Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36),
        child: Material(
          color: LoclColors.card,
          borderRadius: BorderRadius.circular(26),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
              child: Column(children: [
                Text(title, textAlign: TextAlign.center, style: LoclType.heading.copyWith(fontSize: 19)),
                if (text != null) ...[
                  const SizedBox(height: 8),
                  Text(text, textAlign: TextAlign.center, style: LoclType.text.copyWith(fontSize: 15, color: LoclColors.ink.withValues(alpha: 0.75))),
                ],
              ]),
            ),
            Divider(height: 1, color: LoclColors.ink.withValues(alpha: 0.08)),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), shape: const RoundedRectangleBorder()),
                    onPressed: () => Navigator.pop(c, false),
                    child: Text(cancel, style: LoclType.textStrong.copyWith(color: LoclColors.ink)),
                  ),
                ),
                VerticalDivider(width: 1, color: LoclColors.ink.withValues(alpha: 0.08)),
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), shape: const RoundedRectangleBorder()),
                    onPressed: () => Navigator.pop(c, true),
                    child: Text(action, style: LoclType.textStrong.copyWith(color: destructive ? const Color(0xFFE5484D) : LoclColors.ink)),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    ),
  );
  return r ?? false;
}

/// Ruhige Ersatz-Kachel ohne Foto: neutrale Fläche mit Kategorie-Symbol
/// (statt bunter Farbfläche).
class SpotFallback extends StatelessWidget {
  const SpotFallback(this.spot, {super.key, this.iconSize = 22});
  final LoclSpot? spot;
  final double iconSize;
  @override
  Widget build(BuildContext context) => Container(
        color: LoclColors.ink.withValues(alpha: 0.06),
        alignment: Alignment.center,
        child: spot == null ? null : DaleIcon(categoryIcon(spot!.category), size: iconSize, color: LoclColors.ink.withValues(alpha: 0.35)),
      );
}

/// Neutrale Hintergrundfarbe für Spot-Kacheln ohne Foto.
Color get spotTileColor => LoclColors.ink.withValues(alpha: 0.06);

/// "1 Spot" / "3 Spots".
String plural(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// Verständlicher Text für Fehler aus der Datenbank (Limits, Regeln).
String errorText(Object e) {
  final m = e.toString();
  if (m.contains('limit_')) {
    Analytics.capture('limit_hit', {'limit': RegExp(r'limit_[a-z_]+').firstMatch(m)?.group(0)});
    if (m.contains('limit_dm_requests')) return 'Du hast heute schon viele neue Leute angeschrieben. Morgen geht es weiter.';
    return 'Für heute ist das Limit erreicht. Morgen geht es weiter.';
  }
  if (m.contains('event_full')) return 'Das Event ist schon voll.';
  if (m.contains('meetup_full')) return 'Alle Plätze sind schon vergeben.';
  if (m.contains('bad_url')) return 'Dieses Bild können wir nicht laden. Wähl es bitte aus deiner Mediathek.';
  if (m.contains('name_reserved')) return 'Dieser Name ist reserviert. Nimm bitte einen anderen.';
  if (m.contains('Tageslimit')) return 'Tageslimit erreicht. Morgen geht es weiter.';
  // Unerwarteter Fehler, den jemand gesehen hat: für die Fehlerberichte merken.
  Analytics.exception(e, StackTrace.current, handled: true, where: 'shown_to_user');
  return 'Das hat nicht geklappt. Versuch es gleich nochmal.';
}

/// Feste Höhe, die mit der Schriftgröße (Dynamic Type) mitwächst.
double textScaled(BuildContext context, double h) => h * MediaQuery.textScalerOf(context).scale(16) / 16;

/// Linke Auswahl-Pille einer Filterzeile (dunkel, mit Pfeil): öffnet ein Menü.
/// Überall gleich: Home-Umkreis, Community-Aktivitäten, Gruppen.
class SelectPill extends StatelessWidget {
  const SelectPill({super.key, required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final void Function(BuildContext) onTap;

  @override
  Widget build(BuildContext context) => Builder(
        builder: (b) => Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: () => onTap(b),
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: LoclColors.ink, borderRadius: BorderRadius.circular(16)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                DaleIcon(icon, size: 15, color: LoclColors.white),
                const SizedBox(width: 5),
                Text(label, style: LoclType.textStrong.copyWith(fontSize: 13, color: LoclColors.white)),
                Icon(Icons.expand_more_rounded, size: 18, color: LoclColors.white),
              ]),
            ),
          ),
        ),
      );
}

/// Kleiner Filter-Chip rechts neben der [SelectPill].
class SmallChip extends StatelessWidget {
  const SmallChip({super.key, required this.label, required this.selected, required this.onTap, this.leading});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Kleines Bild vor dem Text (z. B. Event-Art), Belal 15.12.
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 32,
            padding: EdgeInsets.fromLTRB(leading != null ? 4 : 12, 0, 12, 0),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? LoclColors.ink : LoclColors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: selected ? LoclColors.ink : LoclColors.line),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (leading != null) ...[leading!, const SizedBox(width: 6)],
              Text(label, style: LoclType.textStrong.copyWith(fontSize: 13, color: selected ? LoclColors.white : LoclColors.ink)),
            ]),
          ),
        ),
      );
}

/// Trenner zwischen Auswahl-Pille und Chips.
class FilterDivider extends StatelessWidget {
  const FilterDivider({super.key});
  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), color: LoclColors.line);
}

/// Zeitfilter für Aktivitäten und Events (Belal 13.12.).
const whenFilters = ['Jederzeit', 'Heute', 'Morgen', 'Wochenende'];

/// Passt [t] in den Zeitfilter [when]? Ohne Zeit nur bei "Jederzeit".
bool fitsWhen(DateTime? t, String when, DateTime now) {
  if (when == 'Jederzeit') return true;
  if (t == null) return false;
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day).difference(today).inDays;
  return switch (when) {
    'Heute' => day == 0,
    'Morgen' => day == 1,
    // Das kommende (oder laufende) Wochenende: Freitag bis Sonntag.
    'Wochenende' => day >= 0 && day < 7 && t.weekday >= DateTime.friday,
    _ => true,
  };
}

/// Auswahl-Pille für den Zeitfilter.
class WhenPill extends StatelessWidget {
  const WhenPill({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => SelectPill(
        icon: DaleIcons.clock,
        label: value,
        onTap: (b) async {
          final w = await showGlassMenu<String>(b, [
            for (final w in whenFilters) GlassMenuItem(w, w == 'Jederzeit' ? Icons.all_inclusive_rounded : DaleIcons.today, w, selected: w == value),
          ]);
          if (w != null) onChanged(w);
        },
      );
}

/// „Bin dabei“ → „Dabei ✓“ springt kurz auf: der kleine Erleb-Moment beim Mitmachen.
Widget joinPop(bool joined, Widget child) => AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.elasticOut,
      transitionBuilder: (c, a) => ScaleTransition(scale: Tween(begin: 0.6, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: c)),
      child: KeyedSubtree(key: ValueKey(joined), child: child),
    );

/// Höhe der Statusleiste (Uhrzeit, Notch). Auch dann richtig, wenn eine
/// Route das Padding entfernt hat (z. B. aus einem Blatt geöffnet).
double safeTop(BuildContext context) {
  final mq = MediaQuery.paddingOf(context).top;
  final view = View.of(context);
  final raw = view.viewPadding.top / view.devicePixelRatio;
  return mq > raw ? mq : raw;
}

/// Unscharfer Streifen hinter der Statusleiste (wie in der Claude-App),
/// sobald Inhalt darunter scrollt. [show] blendet ihn weich ein.
class StatusBarBlur extends StatelessWidget {
  const StatusBarBlur({super.key, required this.show, this.extra = 0});
  final bool show;

  /// Zusätzliche Höhe unter der Statusleiste (z. B. für schwebende Knöpfe).
  final double extra;

  @override
  Widget build(BuildContext context) {
    final h = safeTop(context) + extra;
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      height: h,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: show ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: ClipRect(
            child: RouteSettledBuilder(
              builder: (_, settled) => BackdropFilter(
                enabled: settled,
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: ColoredBox(color: Colors.white.withValues(alpha: settled ? 0.72 : 0.9)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Scrollbereich über einem festen Knopf (Onboarding, Belal 15.12.): der
/// Inhalt läuft oben und unten weich in die Hintergrundfarbe aus, statt
/// hart am Knopf abgeschnitten zu werden. [child] sollte unten mindestens
/// [bottom] Innenabstand haben, damit das Letzte frei über dem Verlauf steht.
class ScrollFade extends StatelessWidget {
  const ScrollFade({super.key, required this.child, required this.color, this.top = 14, this.bottom = 36});
  final Widget child;
  final Color color;
  final double top;
  final double bottom;

  Widget _fade(bool down) => IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: down ? Alignment.topCenter : Alignment.bottomCenter,
              end: down ? Alignment.bottomCenter : Alignment.topCenter,
              colors: [color.withValues(alpha: 0), color],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(child: child),
        if (top > 0) Positioned(left: 0, right: 0, top: 0, height: top, child: _fade(false)),
        Positioned(left: 0, right: 0, bottom: 0, height: bottom, child: _fade(true)),
      ]);
}

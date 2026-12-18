import 'liquid_glass.dart';
import 'package:flutter/material.dart';
import '../../design/dale_icons.dart';
import 'pressable.dart';
import '../locl_colors.dart';
import '../locl_type.dart';

class LoclTabItem {
  const LoclTabItem({required this.icon, required this.label, this.dot = false});
  final IconData icon;
  final String label;
  /// Kleiner pinker Punkt: hier wartet etwas auf dich.
  final bool dot;
}

/// Schwebende Tab-Leiste aus Glas (Liquid Glass, Belal 18.12.): breite
/// Kapsel mit den Tabs, der aktive Tab sitzt in einer eigenen Glas-Pille.
/// Mit [onCenter] steht rechts daneben ein eigener runder Kamera-Knopf, so
/// wie iOS 26 die Hauptaktion neben die Leiste setzt. Die Leiste bleibt immer
/// breit; beim Scrollen ([small]) wird sie nur flacher und ohne Text.
class LoclTabBar extends StatelessWidget {
  const LoclTabBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.onCenter,
    this.centerLabel = 'Kamera',
    this.small = false,
  });

  /// Flachere Leiste beim Scrollen (ohne Beschriftung, gleich breit).
  final bool small;

  /// Standard-Tabs: Home · Picks · Community · Profil (Kamera rechts daneben).
  static const defaultItems = [
    LoclTabItem(icon: DaleIcons.home, label: 'Home'),
    LoclTabItem(icon: DaleIcons.discover, label: 'Picks'),
    LoclTabItem(icon: DaleIcons.groups, label: 'Community'),
    LoclTabItem(icon: DaleIcons.profile, label: 'Profil'),
  ];

  final List<LoclTabItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback? onCenter;
  final String centerLabel;

  static const double height = 64;
  static const double smallHeight = 54;

  /// Abstand zwischen Leiste und Kamera-Kreis.
  static const double gap = 10;

  /// Innenrand der Kapsel (Platz um die Auswahl-Pille).
  static const double inset = 4;

  /// Ausschnitt eines Tabs in der Leiste (für die Einführungs-Tour).
  /// [slot] = Tab-Index; [slot] == [slots] meint den Kamera-Kreis rechts.
  static Rect slotRect(Rect bar, int slot, int slots, {bool camera = true}) {
    final capsuleW = camera ? bar.width - bar.height - gap : bar.width;
    if (camera && slot >= slots) {
      return Rect.fromLTWH(bar.right - bar.height, bar.top, bar.height, bar.height);
    }
    final w = (capsuleW - 2 * inset) / slots;
    return Rect.fromLTWH(bar.left + inset + w * slot, bar.top, w, bar.height);
  }

  @override
  Widget build(BuildContext context) {
    // Senior-Check 14.12.: Bei großer Schrift (iOS "Größerer Text") wurden die
    // Beschriftungen abgeschnitten. Die Leiste hat feste Höhe: Schrift hier
    // höchstens 115 %, wie es iOS bei seiner eigenen Tab-Leiste auch macht.
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.15)),
      child: Builder(builder: _bar),
    );
  }

  static List<BoxShadow> shadow(bool dark) => [
        BoxShadow(color: dark ? const Color(0x66000000) : const Color(0x22111111), blurRadius: 28, offset: const Offset(0, 10)),
      ];

  Widget _bar(BuildContext context) {
    final h = small ? smallHeight : height;
    final dark = LoclColors.dark;
    final capsule = AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      height: h,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), boxShadow: shadow(dark)),
      child: LiquidGlass(
        borderRadius: BorderRadius.circular(999),
        padding: const EdgeInsets.all(inset),
        blur: 30,
        milk: 0.6,
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth / items.length;
          return Stack(children: [
            // Auswahl-Pille: gleitet zum aktiven Tab.
            AnimatedPositioned(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutBack,
              left: w * currentIndex.clamp(0, items.length - 1),
              top: 0,
              bottom: 0,
              width: w,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: dark ? Colors.white.withValues(alpha: 0.14) : LoclColors.ink.withValues(alpha: 0.075),
                    border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.10 : 0.7), width: 0.8),
                  ),
                ),
              ),
            ),
            Row(children: [for (var i = 0; i < items.length; i++) Expanded(child: _tab(i))]),
          ]);
        }),
      ),
    );
    if (onCenter == null) return capsule;
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(child: capsule),
      const SizedBox(width: gap),
      _center(h, dark),
    ]);
  }

  Widget _center(double h, bool dark) => Semantics(
        button: true,
        label: centerLabel,
        excludeSemantics: true,
        child: Pressable(
          scale: 0.9,
          onTap: onCenter!,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            width: h,
            height: h,
            decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: shadow(dark)),
            child: LiquidGlass(
              borderRadius: BorderRadius.circular(999),
              blur: 30,
              milk: 0.6,
              child: Center(
                child: DaleIcon(DaleIcons.camera, color: dark ? LoclColors.hotPink : LoclColors.pink, size: small ? 24 : 27),
              ),
            ),
          ),
        ),
      );

  Widget _tab(int i) {
    final item = items[i];
    final active = i == currentIndex;
    final color = active ? LoclColors.ink : LoclColors.ink.withValues(alpha: 0.5);
    return Semantics(
      button: true,
      selected: active,
      label: item.label,
      excludeSemantics: true,
      child: Pressable(
        scale: 0.9,
        onTap: () => onTap(i),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Stack(clipBehavior: Clip.none, children: [
            DaleIcon(item.icon, size: small ? 24 : 25, color: color),
            if (item.dot)
              Positioned(
                right: -3, top: -2,
                child: Container(
                  width: 9, height: 9,
                  decoration: BoxDecoration(color: LoclColors.pink, shape: BoxShape.circle, border: Border.all(color: LoclColors.white, width: 1.5)),
                ),
              ),
          ]),
          if (!small) ...[
            const SizedBox(height: 3),
            Text(item.label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: LoclType.meta.copyWith(fontSize: 11, fontWeight: active ? FontWeight.w800 : FontWeight.w600, color: color)),
          ],
        ]),
      ),
    );
  }
}

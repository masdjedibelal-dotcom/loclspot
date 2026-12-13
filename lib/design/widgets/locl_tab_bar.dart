import 'dart:ui';
import 'package:flutter/material.dart';
import '../../design/dale_icons.dart';
import 'pressable.dart';
import '../locl_colors.dart';
import '../locl_type.dart';

class LoclTabItem {
  const LoclTabItem({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

/// Schwebende Tab-Leiste aus Glas. Alle Tabs gleich: Symbol mit kleinem
/// Text darunter, der aktive Tab dunkel, die anderen grau. Mit [onCenter]
/// sitzt in der Mitte ein Kamera-Knopf im selben Stil.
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

  /// Kleinere Leiste beim Scrollen.
  final bool small;

  /// Standard-Tabs: Home · Entdecken · (Kamera) · Community · Profil.
  static const defaultItems = [
    LoclTabItem(icon: DaleIcons.home, label: 'Home'),
    LoclTabItem(icon: DaleIcons.discover, label: 'Entdecken'),
    LoclTabItem(icon: DaleIcons.groups, label: 'Community'),
    LoclTabItem(icon: DaleIcons.profile, label: 'Profil'),
  ];

  final List<LoclTabItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback? onCenter;
  final String centerLabel;

  @override
  Widget build(BuildContext context) {
    final half = items.length ~/ 2;
    final h = small ? 54.0 : 64.0;
    final dark = LoclColors.dark;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      height: h,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(color: dark ? const Color(0x66000000) : const Color(0x24111111), blurRadius: 30, offset: const Offset(0, 10)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter,
                colors: dark
                    ? [const Color(0xB82A2A2E), const Color(0x991A1A1D)]
                    : [const Color(0xD9FFFFFF), const Color(0x99FFFFFF)],
              ),
              border: Border.all(color: dark ? const Color(0x33FFFFFF) : const Color(0xCCFFFFFF), width: 1),
            ),
            child: Row(children: [
              for (var i = 0; i < items.length; i++) ...[
                if (onCenter != null && i == half) Expanded(child: _center()),
                Expanded(child: _tab(i)),
              ],
            ]),
          ),
        ),
      ),
    );
  }

  Widget _center() => Semantics(
        button: true,
        label: centerLabel,
        excludeSemantics: true,
        child: Pressable(
          scale: 0.9,
          onTap: onCenter!,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              width: small ? 40 : 46, height: small ? 40 : 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: LoclColors.ink.withValues(alpha: 0.06),
                border: Border.all(color: LoclColors.ink, width: 1.8),
              ),
              child: DaleIcon(DaleIcons.camera, color: LoclColors.ink, size: small ? 20 : 22),
            ),
          ),
        ),
      );

  Widget _tab(int i) {
    final item = items[i];
    final active = i == currentIndex;
    final color = active ? LoclColors.ink : LoclColors.ink.withValues(alpha: 0.45);
    return Semantics(
      button: true,
      selected: active,
      label: item.label,
      excludeSemantics: true,
      child: Pressable(
        scale: 0.9,
        onTap: () => onTap(i),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          AnimatedScale(
            duration: const Duration(milliseconds: 200),
            scale: active ? 1.08 : 1,
            child: DaleIcon(item.icon, size: small ? 22 : 24, color: color),
          ),
          if (!small) ...[
            const SizedBox(height: 2),
            Text(item.label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: LoclType.meta.copyWith(fontSize: 10.5, fontWeight: active ? FontWeight.w800 : FontWeight.w600, color: color)),
          ],
        ]),
      ),
    );
  }
}

import 'dart:ui';
import 'package:flutter/material.dart';
import 'pressable.dart';
import '../locl_colors.dart';
import '../locl_type.dart';

class LoclTabItem {
  const LoclTabItem({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

/// Schwebende Tab-Leiste aus Glas. Der aktive Tab ist eine dunkle Pille
/// mit Text, die anderen zeigen nur ihr Icon. Mit [onCenter] sitzt in der
/// Mitte ein runder, erhöhter Kamera-Knopf.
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
    LoclTabItem(icon: Icons.home_rounded, label: 'Home'),
    LoclTabItem(icon: Icons.lightbulb_outline_rounded, label: 'Ideen'),
    LoclTabItem(icon: Icons.groups_outlined, label: 'Community'),
    LoclTabItem(icon: Icons.person_outline_rounded, label: 'Profil'),
  ];

  final List<LoclTabItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback? onCenter;
  final String centerLabel;

  @override
  Widget build(BuildContext context) {
    final half = items.length ~/ 2;
    Widget slot(int i) => onCenter == null && i == currentIndex ? Flexible(child: _tab(i)) : _tab(i);
    final h = small ? 52.0 : 64.0;
    final dark = LoclColors.dark;
    // Flüssiges Glas: starke Unschärfe, halbdurchsichtiger Verlauf, heller
    // Rand oben (Lichtkante) und weicher Schatten.
    final bar = AnimatedContainer(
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
            padding: EdgeInsets.symmetric(horizontal: small ? 4 : 8),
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
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (onCenter != null && i == half) SizedBox(width: small ? 52 : 64),
                  slot(i),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    if (onCenter == null) return bar;
    return SizedBox(
      height: h,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Positioned.fill(child: bar),
        Positioned(top: small ? -8 : -14, child: _center()),
      ]),
    );
  }

  Widget _center() => Semantics(
        button: true,
        label: centerLabel,
        excludeSemantics: true,
        child: Pressable(
          scale: 0.9,
          onTap: onCenter!,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            width: small ? 56 : 68, height: small ? 56 : 68,
            decoration: BoxDecoration(
              // Im Dunkelmodus weiß statt Beere: weniger Pink, mehr Ruhe.
              color: LoclColors.dark ? LoclColors.pureWhite : LoclColors.pink,
              shape: BoxShape.circle,
              border: Border.all(color: LoclColors.white, width: small ? 3 : 4),
              boxShadow: [
                BoxShadow(
                  color: LoclColors.dark ? const Color(0x66000000) : LoclColors.pink.withValues(alpha: 0.4),
                  blurRadius: 18, offset: const Offset(0, 8)),
              ],
            ),
            child: Icon(Icons.photo_camera_rounded, color: LoclColors.dark ? const Color(0xFF111111) : LoclColors.pureWhite, size: small ? 24 : 30),
          ),
        ),
      );

  Widget _tab(int i) {
    final item = items[i];
    final active = i == currentIndex;
    final compact = onCenter != null;
    return Semantics(
      button: true,
      selected: active,
      label: item.label,
      excludeSemantics: true,
      child: Pressable(
        scale: 0.9,
        onTap: () => onTap(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          height: small ? 40 : 48,
          width: active && !compact ? null : (small ? 42 : 48),
          constraints: BoxConstraints(minWidth: small ? 42 : 48),
          padding: EdgeInsets.symmetric(horizontal: active && !compact ? 16 : 0),
          decoration: BoxDecoration(
            color: active ? LoclColors.ink : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(item.icon,
                  size: active && !compact ? 20 : (small ? 21 : 24),
                  color: active ? LoclColors.white : LoclColors.ink),
              if (active && !compact) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LoclType.textStrong
                          .copyWith(fontSize: 14, color: LoclColors.white)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

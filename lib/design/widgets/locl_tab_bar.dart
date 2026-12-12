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
  });

  /// Standard-Tabs: Home · Entdecken · (Kamera) · Community · Profil.
  static const defaultItems = [
    LoclTabItem(icon: Icons.home_rounded, label: 'Home'),
    LoclTabItem(icon: Icons.explore_outlined, label: 'Entdecken'),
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
    final bar = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(color: Color(0x29111111), blurRadius: 32, offset: Offset(0, 10)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            color: LoclColors.white.withValues(alpha: 0.86),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (onCenter != null && i == half) const SizedBox(width: 64),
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
      height: 64,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Positioned.fill(child: bar),
        Positioned(top: -14, child: _center()),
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
          child: Container(
            width: 68, height: 68,
            decoration: BoxDecoration(
              color: LoclColors.pink,
              shape: BoxShape.circle,
              border: Border.all(color: LoclColors.white, width: 4),
              boxShadow: [BoxShadow(color: LoclColors.pink.withValues(alpha: 0.45), blurRadius: 18, offset: const Offset(0, 8))],
            ),
            child: Icon(Icons.photo_camera_rounded, color: LoclColors.white, size: 30),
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
          height: 48,
          width: active && !compact ? null : 48,
          constraints: const BoxConstraints(minWidth: 48),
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
                  size: active && !compact ? 20 : 24,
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

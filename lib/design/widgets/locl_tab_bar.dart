import 'dart:ui';
import 'package:flutter/material.dart';
import '../locl_colors.dart';
import '../locl_type.dart';

class LoclTabItem {
  const LoclTabItem({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

/// Schwebende Tab-Leiste aus Glas. Der aktive Tab ist eine dunkle Pille
/// mit Text, die anderen zeigen nur ihr Icon.
class LoclTabBar extends StatelessWidget {
  const LoclTabBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  /// Standard-Tabs laut Prototyp.
  static const defaultItems = [
    LoclTabItem(icon: Icons.home_rounded, label: 'Für dich'),
    LoclTabItem(icon: Icons.map_outlined, label: 'Karte'),
    LoclTabItem(icon: Icons.format_list_bulleted_rounded, label: 'Listen'),
    LoclTabItem(icon: Icons.groups_outlined, label: 'Community'),
    LoclTabItem(icon: Icons.person_outline_rounded, label: 'Profil'),
  ];

  final List<LoclTabItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(color: Color(0x291B1230), blurRadius: 32, offset: Offset(0, 10)),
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
                for (var i = 0; i < items.length; i++)
                  i == currentIndex ? Flexible(child: _tab(i)) : _tab(i),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(int i) {
    final item = items[i];
    final active = i == currentIndex;
    return Semantics(
      button: true,
      selected: active,
      label: item.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          height: 48,
          width: active ? null : 48,
          constraints: const BoxConstraints(minWidth: 48),
          padding: EdgeInsets.symmetric(horizontal: active ? 16 : 0),
          decoration: BoxDecoration(
            color: active ? LoclColors.ink : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(item.icon,
                  size: active ? 20 : 24,
                  color: active ? LoclColors.white : LoclColors.ink),
              if (active) ...[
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

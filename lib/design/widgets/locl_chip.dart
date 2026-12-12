import 'package:flutter/material.dart';
import '../locl_colors.dart';
import '../locl_type.dart';

/// Filter- oder Tag-Chip. Ohne [color] weiß mit Rahmen,
/// mit [color] als gefüllte Kategorie-Pille.
class LoclChip extends StatelessWidget {
  const LoclChip({
    super.key,
    required this.label,
    this.color,
    this.selected = false,
    this.onTap,
    this.tilt = false,
    this.height = 38,
  });

  final String label;
  final Color? color;
  final bool selected;
  final VoidCallback? onTap;

  /// Leicht gedreht, wenn ausgewählt (Sticker-Look im Onboarding).
  final bool tilt;
  final double height;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? (color ?? LoclColors.ink) : LoclColors.white;
    final fg = selected ? LoclColors.onColor(bg) : LoclColors.ink;
    final border = selected ? bg : LoclColors.line;
    Widget chip = Material(
      color: bg,
      shape: StadiumBorder(side: BorderSide(color: border, width: 1.5)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          height: height,
          constraints: const BoxConstraints(minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Center(
            widthFactor: 1,
            child: Text(label, style: LoclType.textStrong.copyWith(fontSize: 14, color: fg)),
          ),
        ),
      ),
    );
    if (tilt && selected) {
      chip = Transform.rotate(angle: -0.035, child: chip);
    }
    return Semantics(selected: selected, button: onTap != null, child: chip);
  }
}

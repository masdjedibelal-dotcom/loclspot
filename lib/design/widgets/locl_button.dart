import 'package:flutter/material.dart';
import '../dale_icons.dart';
import '../locl_colors.dart';
import '../locl_type.dart';

enum LoclButtonVariant { primary, dark, soft, success, light, glass }

/// Runder Pillen-Button. [primary] = Pink, [dark] = Tinte,
/// [soft] = Flieder, [success] = Mint (z. B. „Du bist dabei“).
class LoclButton extends StatelessWidget {
  const LoclButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = LoclButtonVariant.primary,
    this.expand = false,
    this.height = 52,
    this.leading,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final LoclButtonVariant variant;
  final bool expand;
  final double height;

  /// Eigenes Bild statt [icon], z. B. das bunte Google-„G“.
  final Widget? leading;

  (Color, Color) get _colors => switch (variant) {
        LoclButtonVariant.primary => LoclColors.dark ? (LoclColors.pureWhite, const Color(0xFF111111)) : (LoclColors.pink, LoclColors.pureWhite),
        LoclButtonVariant.dark => (LoclColors.ink, LoclColors.white),
        LoclButtonVariant.soft => (LoclColors.lilac, LoclColors.ink),
        LoclButtonVariant.success => (LoclColors.mint, LoclColors.ink),
        // Auf Fotos (Story-Login): weiß mit Schwarz, bzw. Glas mit Weiß.
        LoclButtonVariant.light => (LoclColors.pureWhite, const Color(0xFF111111)),
        LoclButtonVariant.glass => (const Color(0x2EFFFFFF), LoclColors.pureWhite),
      };

  @override
  Widget build(BuildContext context) {
    var (bg, fg) = _colors;
    // Senior-Check 14.12.: Im Dunkelmodus war der graue Knopf (weiß 40 %)
    // mit fast schwarzer Schrift kaum lesbar. Dunkel: dunkelgraue Fläche,
    // graue Schrift. Hell bleibt wie bisher.
    final off = onPressed == null;
    if (off && LoclColors.dark) {
      bg = const Color(0xFF2C2C2E);
      fg = const Color(0xFF8E8E93);
    } else if (off) {
      bg = bg.withValues(alpha: 0.4);
    }
    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 10)] else if (icon != null) ...[DaleIcon(icon, size: 20, color: fg), const SizedBox(width: 8)],
        Flexible(
          child: Text(label,
              overflow: TextOverflow.ellipsis,
              style: LoclType.button.copyWith(color: fg)),
        ),
      ],
    );
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      enabled: onPressed != null,
      child: Material(
        color: bg,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            alignment: Alignment.center,
            child: child,
          ),
        ),
      ),
    );
  }
}

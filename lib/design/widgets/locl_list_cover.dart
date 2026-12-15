import 'package:flutter/material.dart';
import 'pressable.dart';
import '../locl_colors.dart';
import '../locl_tokens.dart';
import '../locl_type.dart';
import 'locl_avatar.dart';

/// Kachel für eine Liste (eigene Liste oder Creator-Liste) im Raster.
class LoclListCover extends StatelessWidget {
  const LoclListCover({
    super.key,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.owner,
    this.height = 170,
    this.onTap,
    this.imageUrl,
  });

  /// Titelbild (z. B. Foto des ersten Spots). Ohne Bild bleibt die Farbfläche.
  final String? imageUrl;

  final String title;
  final String subtitle;
  final Color color;
  final LoclAvatar owner;
  final double height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null;
    final fg = hasImage ? LoclColors.pureWhite : LoclColors.onColor(color);
    return Semantics(
      button: onTap != null,
      label: '$title, $subtitle',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(LoclRadius.m),
            image: hasImage
                ? DecorationImage(
                    image: NetworkImage(imageUrl!),
                    fit: BoxFit.cover,
                    onError: (_, __) {},
                    colorFilter: const ColorFilter.mode(
                        Color(0x22000000), BlendMode.darken),
                  )
                : null,
          ),
          child: DecoratedBox(
            // Dunkler Verlauf unten, damit der Titel auf jedem Foto lesbar ist.
            decoration: BoxDecoration(
              gradient: hasImage
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.35, 1],
                      colors: [Color(0x00000000), Color(0xD9000000)],
                    )
                  : null,
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  LoclAvatar(
                      initials: owner.initials,
                      background: owner.background,
                      imageUrl: owner.imageUrl,
                      size: 30),
                  // Titel ganz lesbar (Belal 15.12.): bis 3 Zeilen, etwas
                  // kleinere Schrift statt "Kneipen, in denen man h…".
                  Flexible(
                   child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        child: Text(title,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: LoclType.card
                                .copyWith(fontSize: 17, color: fg, height: 1.1)),
                      ),
                      const SizedBox(height: 4),
                      Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: LoclType.meta.copyWith(
                              color: fg.withValues(alpha: 0.85),
                              fontWeight: FontWeight.w700)),
                    ],
                   ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

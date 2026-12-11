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
  });

  final String title;
  final String subtitle;
  final Color color;
  final LoclAvatar owner;
  final double height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = LoclColors.onColor(color);
    return Semantics(
      button: onTap != null,
      label: '$title, $subtitle',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          height: height,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(LoclRadius.m),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              LoclAvatar(
                  initials: owner.initials,
                  background: owner.background,
                  imageUrl: owner.imageUrl,
                  size: 30),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: LoclType.card.copyWith(fontSize: 20, color: fg, height: 1.05)),
                  const SizedBox(height: 4),
                  Text(subtitle,
                      style: LoclType.meta.copyWith(
                          color: fg.withValues(alpha: 0.85), fontWeight: FontWeight.w700)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

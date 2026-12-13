import 'package:flutter/material.dart';
import '../locl_colors.dart';
import '../locl_type.dart';

/// Rundes Avatar mit Initialen oder Bild. [storyRing] zeigt den Hot-Pink-Ring
/// (neue Story bzw. Empfehlung).
class LoclAvatar extends StatelessWidget {
  const LoclAvatar({
    super.key,
    required this.initials,
    this.imageUrl,
    this.background = const Color(0xFFFFD6E4),
    this.size = 36,
    this.storyRing = false,
  });

  final String initials;
  final String? imageUrl;
  final Color background;
  final double size;
  final bool storyRing;

  @override
  Widget build(BuildContext context) {
    final core = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: background,
        image: imageUrl == null
            ? null
            : DecorationImage(image: NetworkImage(imageUrl!), fit: BoxFit.cover),
      ),
      alignment: Alignment.center,
      child: imageUrl == null
          ? Text(initials,
              style: LoclType.card.copyWith(fontSize: size * 0.36))
          : null,
    );
    if (!storyRing) {
      return Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: LoclColors.white, width: 2),
        ),
        child: core,
      );
    }
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: LoclColors.hotPink, width: 3),
      ),
      child: core,
    );
  }
}

/// Überlappende Avatare, z. B. „Lena und Tom waren hier“.
class LoclAvatarStack extends StatelessWidget {
  const LoclAvatarStack({super.key, required this.avatars, this.size = 28});

  final List<LoclAvatar> avatars;
  final double size;

  @override
  Widget build(BuildContext context) {
    final step = size * 0.65;
    return SizedBox(
      height: size + 4,
      width: avatars.isEmpty ? 0 : step * (avatars.length - 1) + size + 4,
      child: Stack(
        children: [
          for (var i = 0; i < avatars.length; i++)
            Positioned(
              left: i * step,
              child: LoclAvatar(
                initials: avatars[i].initials,
                imageUrl: avatars[i].imageUrl,
                background: avatars[i].background,
                size: size,
              ),
            ),
        ],
      ),
    );
  }
}

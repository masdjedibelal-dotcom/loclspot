import 'package:flutter/material.dart';
import 'net_image.dart';
import 'pressable.dart';
import '../locl_colors.dart';
import '../locl_tokens.dart';
import '../locl_type.dart';
import 'locl_avatar.dart';

/// Karte für einen Spot im Karussell. Ohne Foto zeigt die Kachel
/// die Stimmungsfarbe mit großem Stichwort (Sticker-Look).
class LoclSpotCard extends StatelessWidget {
  const LoclSpotCard({
    super.key,
    required this.name,
    required this.meta,
    required this.mood,
    required this.moodWord,
    this.imageUrl,
    this.friend,
    this.friendText,
    this.width = 230,
    this.onTap,
    this.liveDot = false,
  });

  final String name;
  final String meta;
  final LoclMood mood;
  final String moodWord;
  final String? imageUrl;
  final LoclAvatar? friend;
  final String? friendText;
  final double width;
  final VoidCallback? onTap;
  /// Grüner Punkt vor [friendText], wenn gerade etwas los ist.
  final bool liveDot;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: '$name, $meta',
      child: Pressable(
        onTap: onTap,
        child: Container(
          width: width,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: LoclColors.white,
            borderRadius: BorderRadius.circular(LoclRadius.m),
            boxShadow: const [
              BoxShadow(color: Color(0x14111111), blurRadius: 18, offset: Offset(0, 6)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              LoclMoodTile(mood: mood, word: moodWord, imageUrl: imageUrl, height: 96),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: LoclType.card, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Text(meta, style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                    if (friend == null && friendText != null) ...[
                      const SizedBox(height: 6),
                      Row(children: [
                        if (liveDot) ...[
                          Container(width: 7, height: 7, decoration: const BoxDecoration(color: LoclColors.mint, shape: BoxShape.circle)),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(friendText!, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ],
                    if (friend != null && friendText != null) ...[
                      const SizedBox(height: 6),
                      Row(children: [
                        LoclAvatar(
                            initials: friend!.initials,
                            background: friend!.background,
                            imageUrl: friend!.imageUrl,
                            size: 24),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(friendText!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: LoclType.meta.copyWith(
                                  color: LoclColors.ink, fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Farbfläche mit Stichwort, Platzhalter bis echte Fotos da sind.
class LoclMoodTile extends StatelessWidget {
  const LoclMoodTile({
    super.key,
    required this.mood,
    required this.word,
    this.imageUrl,
    this.height = 96,
    this.radius = LoclRadius.s,
    this.wordSize = 34,
  });

  final LoclMood mood;
  final String word;
  final String? imageUrl;
  final double height;
  final double radius;
  final double wordSize;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        height: height,
        width: double.infinity,
        color: mood.color,
        child: imageUrl != null
            ? NetImage(imageUrl!, fit: BoxFit.cover)
            : Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                  child: ExcludeSemantics(
                    child: Text(word,
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: LoclType.title.copyWith(
                            fontSize: wordSize, color: mood.onColor)),
                  ),
                ),
              ),
      ),
    );
  }
}

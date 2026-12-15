import '../data/share_track.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import '../../design/locl_design.dart';
import 'common.dart';

/// Teilen als Bild im Story-Format (9:16). Das Bild geht über das
/// System-Teilen-Menü, dort stehen Instagram-, WhatsApp- und Snapchat-Story.
/// Direkt als Instagram-Sticker (mit Link) bräuchte eine Facebook-App-ID.
Future<void> shareAsStory(
  BuildContext context, {
  required String title,
  required Widget card,
  required String text,
  required String fileName,
}) async {
  final key = GlobalKey();
  await showGlassSheet(
    context,
    builder: (c) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(title, style: LoclType.pageTitle),
        const SizedBox(height: 14),
        RepaintBoundary(key: key, child: card),
        const SizedBox(height: 16),
        LoclButton(
          label: 'In Story teilen',
          icon: Icons.ios_share_rounded,
          expand: true,
          onPressed: () async {
            try {
              final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
              final img = await ro.toImage(pixelRatio: 4);
              final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
              await SharePlus.instance.shareAs('story', ShareParams(
                files: [XFile.fromData(bytes!.buffer.asUint8List(), mimeType: 'image/png', name: '$fileName.png')],
              ));
            } catch (_) {
              await SharePlus.instance.shareAs('story', ShareParams(text: text));
            }
          },
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => SharePlus.instance.shareAs('story', ShareParams(text: text)),
          child: Text('Als Text teilen', style: LoclType.textStrong.copyWith(fontSize: 14)),
        ),
      ]),
    ),
  );
}

/// Story-Bild: Titelbild oben, dunkler Verlauf, dale-Zeichen, Titel, Zeilen.
class StoryCard extends StatelessWidget {
  const StoryCard({super.key, this.imageUrl, required this.kicker, required this.title, this.subtitle, this.lines = const [], this.cta = 'Entdeckt auf dale'});
  final String? imageUrl;
  final String kicker;
  final String title;
  final String? subtitle;
  final List<String> lines;
  final String cta;

  @override
  Widget build(BuildContext context) {
    const berry = Color(0xFFC8466E);
    final h = (MediaQuery.sizeOf(context).height * 0.5).clamp(320.0, 440.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        width: h * 9 / 16,
        height: h,
        child: Stack(fit: StackFit.expand, children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1C1C1E), Color(0xFF3A1424)]),
            ),
          ),
          if (imageUrl != null) NetImage(imageUrl!, fit: BoxFit.cover),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter,
                colors: [Color(0x33000000), Color(0x00000000), Color(0xCC000000), Color(0xF2000000)],
                stops: [0, 0.3, 0.7, 1],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Image.asset('assets/brand/dale-glyph-beere.png', width: 22, height: 22, errorBuilder: (_, __, ___) => const SizedBox()),
                const SizedBox(width: 5),
                Text('dale', style: LoclType.heading.copyWith(color: Colors.white, fontSize: 16)),
              ]),
              const Spacer(),
              Text(kicker.toUpperCase(), style: LoclType.label.copyWith(color: Colors.white70, letterSpacing: 1.2, fontSize: 11)),
              const SizedBox(height: 4),
              Text(title, maxLines: 3, overflow: TextOverflow.ellipsis, style: LoclType.heading.copyWith(color: Colors.white, fontSize: 22, height: 1.15)),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.text.copyWith(color: Colors.white70, fontSize: 13)),
              ],
              if (lines.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final l in lines.take(4))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(children: [
                      const DaleIcon(DaleIcons.place, size: 14, color: berry),
                      const SizedBox(width: 5),
                      Expanded(child: Text(l, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(color: Colors.white, fontSize: 13))),
                    ]),
                  ),
              ],
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(color: berry, borderRadius: BorderRadius.circular(12)),
                child: Text(cta, textAlign: TextAlign.center, style: LoclType.textStrong.copyWith(color: Colors.white, fontSize: 13)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

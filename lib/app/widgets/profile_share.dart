import '../data/share_track.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import '../../config/app_config.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import 'cards.dart';
import 'common.dart';

/// Link zum Profil (wird zum Deep Link, sobald die Domain steht).
String profileLink(LoclPerson p) => '${AppConfig.legalBaseUrl}/@${p.username ?? p.id}';

/// Profil nach außen teilen: schönes Bild für Story/WhatsApp plus Link.
Future<void> shareProfile(BuildContext context) async {
  final store = context.store;
  final me = store.me;
  if (me == null) return;
  final key = GlobalKey();
  final spots = [for (final id in store.visited.take(12)) if (store.spot(id)?.hasName == true) store.spot(id)!].take(3).toList();
  await showGlassSheet(
    context,
    builder: (c) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Profil teilen', style: LoclType.pageTitle),
        const SizedBox(height: 14),
        RepaintBoundary(key: key, child: _ShareCard(me: me, spots: spots, places: store.visited.length)),
        const SizedBox(height: 16),
        LoclButton(
          label: 'Teilen',
          icon: Icons.ios_share_rounded,
          expand: true,
          onPressed: () async {
            final text = 'Folg mir auf dale: ${profileLink(me)}';
            try {
              final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
              final img = await ro.toImage(pixelRatio: 3);
              final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
              await SharePlus.instance.shareAs('profile', ShareParams(
                text: text,
                files: [XFile.fromData(bytes!.buffer.asUint8List(), mimeType: 'image/png', name: 'dale-${me.username ?? 'profil'}.png')],
              ));
            } catch (_) {
              await SharePlus.instance.shareAs('profile', ShareParams(text: text));
            }
          },
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => SharePlus.instance.shareAs('profile', ShareParams(text: 'Folg mir auf dale: ${profileLink(me)}')),
          child: Text('Nur Link teilen', style: LoclType.textStrong.copyWith(fontSize: 14)),
        ),
      ]),
    ),
  );
}

class _ShareCard extends StatelessWidget {
  const _ShareCard({required this.me, required this.spots, required this.places});
  final LoclPerson me;
  final List<LoclSpot> spots;
  final int places;

  @override
  Widget build(BuildContext context) {
    const berry = Color(0xFFC8466E);
    return Container(
      width: 280,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1C1C1E), Color(0xFF3A1424)]),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Image.asset('assets/brand/dale-glyph-beere.png', width: 26, height: 26, errorBuilder: (_, __, ___) => const SizedBox()),
          const SizedBox(width: 6),
          Text('dale', style: LoclType.heading.copyWith(color: Colors.white, fontSize: 18)),
          const Spacer(),
          Text(places == 1 ? '1 Spot' : '$places Spots', style: LoclType.meta.copyWith(color: Colors.white70)),
        ]),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: const BoxDecoration(shape: BoxShape.circle, color: berry),
          child: personAvatarOf(me, size: 92),
        ),
        const SizedBox(height: 12),
        Text(me.name, textAlign: TextAlign.center, style: LoclType.heading.copyWith(color: Colors.white, fontSize: 22)),
        if (me.username != null) Text('@${me.username}', style: LoclType.text.copyWith(color: Colors.white70)),
        if (spots.isNotEmpty) ...[
          const SizedBox(height: 18),
          Align(alignment: Alignment.centerLeft, child: Text('ZULETZT UNTERWEGS', style: LoclType.label.copyWith(color: Colors.white54, letterSpacing: 1.2))),
          const SizedBox(height: 6),
          for (final s in spots)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                const DaleIcon(DaleIcons.place, size: 16, color: berry),
                const SizedBox(width: 6),
                Expanded(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(color: Colors.white, fontSize: 14))),
              ]),
            ),
        ],
        const SizedBox(height: 18),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
          child: Text('Folg mir auf dale', textAlign: TextAlign.center, style: LoclType.textStrong.copyWith(color: Colors.white, fontSize: 14)),
        ),
      ]),
    );
  }
}

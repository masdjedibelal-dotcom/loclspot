import '../data/share_track.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import 'cards.dart';
import 'common.dart';
import 'meetup_card.dart';

/// Aktivität nach außen teilen (Go-live-Liste Punkt 5, Belal 13.12.):
/// schönes Bild für WhatsApp/Instagram-Story plus Link. Bis die Domain steht,
/// trägt das Bild die Vorschau, die sonst der Link liefern würde.
Future<void> shareMeetupCard(BuildContext context, LoclMeetup m) async {
  final store = context.store;
  final spot = m.spotId == null ? null : store.spot(m.spotId!);
  final img = m.imageUrl ?? (spot == null ? null : store.coverFor(spot));
  final what = m.activity ?? 'Aktivität';
  final when = meetupWhenWhere(context, m);
  final text = 'Kommst du mit? $what · $when\nAuf dale: ${meetupLink(m)}';
  final key = GlobalKey();
  await showGlassSheet(
    context,
    builder: (c) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Aktivität teilen', style: LoclType.pageTitle),
        const SizedBox(height: 14),
        RepaintBoundary(key: key, child: MeetupShareCard(meetup: m, image: img, when: when)),
        const SizedBox(height: 16),
        LoclButton(
          label: 'Teilen',
          icon: Icons.ios_share_rounded,
          expand: true,
          onPressed: () async {
            try {
              final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
              final shot = await ro.toImage(pixelRatio: 3);
              final bytes = await shot.toByteData(format: ui.ImageByteFormat.png);
              await SharePlus.instance.shareAs('activity', ShareParams(
                text: text,
                files: [XFile.fromData(bytes!.buffer.asUint8List(), mimeType: 'image/png', name: 'dale-aktivitaet.png')],
              ));
            } catch (_) {
              await SharePlus.instance.shareAs('activity', ShareParams(text: text));
            }
          },
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => SharePlus.instance.shareAs('activity', ShareParams(text: text)),
          child: Text('Nur Link teilen', style: LoclType.textStrong.copyWith(fontSize: 14)),
        ),
      ]),
    ),
  );
}

/// Das Bild zum Teilen: Foto oben, Aktivität groß, Zeit/Ort, wer dabei ist.
class MeetupShareCard extends StatelessWidget {
  const MeetupShareCard({super.key, required this.meetup, required this.when, this.image});
  final LoclMeetup meetup;
  final String when;
  final String? image;

  @override
  Widget build(BuildContext context) {
    final m = meetup;
    final bg = activityColor(m.activity);
    final people = [m.host, ...m.joiners];
    final left = m.spotsLeft;
    return Container(
      width: 280,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(28)),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: 150,
          width: double.infinity,
          child: Stack(fit: StackFit.expand, children: [
            if (image != null)
              NetImage(image!, fit: BoxFit.cover)
            else
              Center(child: Icon(m.activity != null ? activityIcon(m.activity!) : Icons.celebration_rounded, size: 64, color: const Color(0xFF111111))),
            Positioned(
              left: 12,
              top: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Image.asset('assets/brand/dale-glyph-beere.png', width: 16, height: 16, errorBuilder: (_, __, ___) => const SizedBox()),
                  const SizedBox(width: 4),
                  Text('dale', style: LoclType.textStrong.copyWith(fontSize: 13, color: const Color(0xFF111111))),
                ]),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('KOMMST DU MIT?', style: LoclType.label.copyWith(letterSpacing: 1.2, color: const Color(0xFF111111).withValues(alpha: 0.6))),
            const SizedBox(height: 4),
            Text(m.activity ?? 'Aktivität', maxLines: 2, overflow: TextOverflow.ellipsis,
                style: LoclType.heading.copyWith(fontSize: 26, height: 1.1, color: const Color(0xFF111111))),
            const SizedBox(height: 8),
            Text(when, maxLines: 2, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 14, color: const Color(0xFF111111))),
            const SizedBox(height: 14),
            Row(children: [
              LoclAvatarStack(avatars: [for (final p in people.take(4)) personAvatarOf(p, size: 28)], size: 28),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  people.length == 1 ? '${m.host.firstName} startet' : '${people.length} dabei',
                  style: LoclType.textStrong.copyWith(fontSize: 13, color: const Color(0xFF111111)),
                ),
              ),
              if (left != null && left > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(999)),
                  child: Text('Noch $left frei', style: LoclType.textStrong.copyWith(fontSize: 12, color: Colors.white)),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

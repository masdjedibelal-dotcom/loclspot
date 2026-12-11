import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../design/locl_design.dart';
import '../routes.dart';
import '../widgets/add_to_list_sheet.dart';
import '../widgets/common.dart';

/// Spot-Detail: Infos, was Freunde sagen, in welchen Listen er steht.
class SpotScreen extends StatelessWidget {
  const SpotScreen({super.key, required this.spotId});
  final String spotId;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final spot = store.spot(spotId);
    if (spot == null) {
      return const Scaffold(body: Center(child: Text('Spot nicht gefunden', style: LoclType.text)));
    }
    final lists = store.listsContaining(spot.id);
    final saved = store.isSaved(spot.id);
    final meetup = store.upcomingMeetups.where((m) => m.spotId == spot.id).firstOrNull;
    return Scaffold(
      body: Stack(children: [
        ListView(padding: EdgeInsets.zero, children: [
          Stack(children: [
            SpotHero(spot: spot),
            if (spot.imageUrl != null)
              const Positioned(left: 20, bottom: 50, child: InfoPill('Fotos aus Google Maps', color: Color(0xCCFFFFFF))),
          ]),
          Transform.translate(
            offset: const Offset(0, -30),
            child: Container(
              decoration: const BoxDecoration(
                color: LoclColors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 40),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(spot.name, style: LoclType.title),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (spot.ratingText.isNotEmpty) InfoPill('${spot.ratingText} bei Google', color: LoclColors.butter),
                  if (spot.openText != null) InfoPill(spot.openText!, color: LoclColors.mintLight),
                  InfoPill([spot.distanceText, spot.area].where((e) => e.isNotEmpty).join(' · ').ifEmpty(spot.category)),
                ]),
                const SizedBox(height: 16),
                if (spot.friendNotes.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(24)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const LoclSectionLabel('Deine Freunde'),
                      const SizedBox(height: 10),
                      for (final n in spot.friendNotes)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            personAvatar(n.friend, size: 38, ring: true),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text.rich(TextSpan(style: LoclType.text.copyWith(fontSize: 14), children: [
                                  TextSpan(text: n.headline, style: const TextStyle(fontWeight: FontWeight.w800)),
                                  if (n.quote != null)
                                    TextSpan(text: '\n„${n.quote}“', style: const TextStyle(color: LoclColors.grey)),
                                ])),
                              ),
                            ),
                          ]),
                        ),
                    ]),
                  ),
                if (lists.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  LoclSectionLabel('In ${lists.length} ${lists.length == 1 ? 'Liste' : 'Listen'}'),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final l in lists) LoclChip(label: l.title, onTap: () => LoclRoutes.list(context, l.id)),
                  ]),
                ],
                if (meetup != null) ...[
                  const SizedBox(height: 16),
                  SoftCard(
                    color: LoclColors.violet,
                    onTap: () => LoclRoutes.meetup(context, meetup.id),
                    child: Row(children: [
                      const Icon(Icons.event_rounded, color: LoclColors.white),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text('${meetup.title} · ${meetup.dayLong}, ${meetup.timeText}',
                            style: LoclType.textStrong.copyWith(color: LoclColors.white)),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: LoclColors.white),
                    ]),
                  ),
                ],
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(
                    child: LoclButton(
                      label: saved ? 'Gespeichert' : 'Zur Liste',
                      icon: saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                      expand: true,
                      variant: saved ? LoclButtonVariant.success : LoclButtonVariant.primary,
                      onPressed: () => saved ? store.toggleSave(spot.id) : showAddToListSheet(context, spot),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LoclButton(
                      label: meetup != null ? 'Zum Treffen' : 'Route',
                      icon: meetup != null ? Icons.event_rounded : Icons.directions_rounded,
                      expand: true,
                      variant: LoclButtonVariant.dark,
                      onPressed: () {
                        if (meetup != null) {
                          LoclRoutes.meetup(context, meetup.id);
                        } else {
                          _openRoute(spot.lat, spot.lng, spot.name);
                        }
                      },
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        ]),
        Positioned(
          left: 16, right: 16, top: MediaQuery.paddingOf(context).top + 8,
          child: Row(children: [
            const BackButtonRound(glass: true),
            const Spacer(),
            RoundIconButton(icon: Icons.ios_share_rounded, label: 'Teilen', glass: true,
                onPressed: () => showLoclSnack(context, 'Link zu ${spot.name} kopiert')),
          ]),
        ),
      ]),
    );
  }

  Future<void> _openRoute(double? lat, double? lng, String name) async {
    final q = lat != null && lng != null ? '$lat,$lng' : Uri.encodeComponent(name);
    await launchUrl(Uri.parse('https://maps.apple.com/?daddr=$q'), mode: LaunchMode.externalApplication);
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import 'common.dart' show StoreContext;
import '../data/models.dart';
import 'home_parts.dart' show askFriendsIcon, askFriendsLabel, startActivityIcon, startActivityLabel;
import 'invite.dart' show inviteFriends;
import 'meetup_card.dart' show startMeetup;

/// Zwei kleine Symbole unten rechts in Karten (Belal 14.12., statt Plus + Menü außerhalb der Karte):
/// "Freunde fragen" und "Aktivität starten", direkt ohne Zwischenmenü.
class PlanIcons extends StatelessWidget {
  const PlanIcons({super.key, required this.spot, this.event, this.size = 34});
  final LoclSpot? spot;
  final LoclEvent? event;
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = spot ?? (event == null ? null : context.store.spot(event!.spotId));
    if (s == null) return const SizedBox.shrink();
    final e = event;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      _PlanIcon(
        icon: askFriendsIcon,
        label: askFriendsLabel,
        size: size,
        // Mehrtägige Events haben keine feste Uhrzeit: Zeit lässt man dann im Einladen offen.
        onTap: () => inviteFriends(context, s, what: e?.title, at: e == null || e.isMultiDay ? null : e.start),
      ),
      const SizedBox(width: 8),
      _PlanIcon(icon: startActivityIcon, label: startActivityLabel, size: size, onTap: () => startMeetup(context, s, event: e)),
    ]);
  }
}

class _PlanIcon extends StatelessWidget {
  const _PlanIcon({required this.icon, required this.label, required this.size, required this.onTap});
  final IconData icon;
  final String label;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Tooltip(
          message: label,
          child: Pressable(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(color: LoclColors.blush, shape: BoxShape.circle),
              child: Icon(icon, color: LoclColors.pink, size: size * 0.5),
            ),
          ),
        ),
      );
}

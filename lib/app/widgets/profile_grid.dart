import 'package:flutter/material.dart';
import '../../design/locl_design.dart';

class ProfileTile {
  const ProfileTile({required this.title, required this.color, required this.onTap});
  final String title;
  final Color color;
  final VoidCallback onTap;
}

/// Dreispaltiges Raster wie auf Profilseiten.
class ProfileGrid extends StatelessWidget {
  const ProfileGrid({super.key, required this.tiles});
  final List<ProfileTile> tiles;

  @override
  Widget build(BuildContext context) => GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: 1 / 1.15,
        children: [
          for (final t in tiles)
            Semantics(
              button: true,
              label: t.title,
              excludeSemantics: true,
              child: GestureDetector(
                onTap: t.onTap,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  alignment: Alignment.bottomLeft,
                  decoration: BoxDecoration(color: t.color, borderRadius: BorderRadius.circular(LoclRadius.s)),
                  child: Text(t.title, maxLines: 3, overflow: TextOverflow.ellipsis,
                      style: LoclType.card.copyWith(fontSize: 15, height: 1.05, color: LoclColors.onColor(t.color))),
                ),
              ),
            ),
        ],
      );
}

Widget profileStat(String value, String label) => Column(children: [
      Text(value, style: LoclType.heading.copyWith(fontSize: 22)),
      Text(label, style: LoclType.meta),
    ]);

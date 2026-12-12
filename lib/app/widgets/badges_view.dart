import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/badges.dart';
import '../data/models.dart';
import 'common.dart';

/// Kleines Level-Abzeichen neben Namen (ersetzt den Demo-Hinweis).
class LevelBadge extends StatelessWidget {
  const LevelBadge({super.key, required this.person});
  final LoclPerson person;
  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final mine = person.id == store.userId;
    final b = computeBadges(mine ? store.myStats : pseudoStats(person));
    final top = ([...b]..sort((x, y) => y.tier.compareTo(x.tier))).first;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: LoclColors.lilac, borderRadius: BorderRadius.circular(8)),
      child: Text('${top.tier > 0 ? '${top.def.emoji} ' : ''}Lvl ${levelOf(b)}',
          style: LoclType.meta.copyWith(fontSize: 10, fontWeight: FontWeight.w800, color: LoclColors.pink)),
    );
  }
}

/// Badge-Raster mit Fortschritt, für das eigene Profil und Profile anderer.
class BadgesSection extends StatelessWidget {
  const BadgesSection({super.key, required this.badges, this.streak, this.title = 'Deine Abzeichen'});
  final List<EarnedBadge> badges;
  final int? streak;
  final String title;

  @override
  Widget build(BuildContext context) {
    final level = levelOf(badges);
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title, style: LoclType.heading)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: LoclColors.pink, borderRadius: BorderRadius.circular(999)),
            child: Text('Level $level', style: LoclType.meta.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ]),
        if (streak != null) ...[
          const SizedBox(height: 8),
          Text(streak! > 0 ? '🔥 $streak ${streak == 1 ? 'Tag' : 'Tage'} in Folge unterwegs' : '🔥 Check heute irgendwo ein und starte deine Serie',
              style: LoclType.textStrong.copyWith(fontSize: 14)),
        ],
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 0.86 / MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6),
          children: [
            for (final b in badges)
              GestureDetector(
                onTap: () => showLoclSnack(context,
                    '${b.def.name}: ${b.value} ${b.def.what}${b.next != null ? ' · nächste Stufe bei ${b.next}' : ' · höchste Stufe'}'),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: b.tier == 0 ? LoclColors.white : LoclColors.lilac,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: b.tier == 3 ? LoclColors.pink : LoclColors.line, width: 1.5),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Opacity(opacity: b.tier == 0 ? 0.35 : 1, child: Text(b.def.emoji, style: const TextStyle(fontSize: 26))),
                    const SizedBox(height: 4),
                    Text(b.def.name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: LoclType.meta.copyWith(fontSize: 11, color: LoclColors.ink, fontWeight: FontWeight.w700)),
                    Text(b.tier == 0 ? 'noch offen' : tierNames[b.tier - 1], style: LoclType.meta.copyWith(fontSize: 10)),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: LinearProgressIndicator(value: b.progress, minHeight: 4, color: LoclColors.pink, backgroundColor: LoclColors.line),
                    ),
                  ]),
                ),
              ),
          ],
        ),
      ]),
    );
  }
}

/// Wochen-Quest: drei Aufgaben, die nur draußen gehen.
class WeeklyQuest extends StatelessWidget {
  const WeeklyQuest({super.key});
  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final st = store.myStats;
    final tasks = [
      ('Einen neuen Spot besuchen', st['kenner']! > 0),
      ('Einen Moment vor Ort posten', st['moment']! > 0),
      ('Bei einer Aktivität mitmachen', st['mitnehmer']! > 0),
    ];
    final done = tasks.where((t) => t.$2).length;
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Wochen-Quest', style: LoclType.heading)),
          Text('$done von 3', style: LoclType.meta),
        ]),
        const SizedBox(height: 8),
        for (final t in tasks)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              Icon(t.$2 ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: t.$2 ? LoclColors.pink : LoclColors.grey, size: 20),
              const SizedBox(width: 8),
              Text(t.$1, style: LoclType.text.copyWith(fontSize: 14)),
            ]),
          ),
        if (done == 3) Text('Geschafft! Der Wochen-Sticker gehört dir. 🎉', style: LoclType.textStrong.copyWith(color: LoclColors.pink)),
      ]),
    );
  }
}

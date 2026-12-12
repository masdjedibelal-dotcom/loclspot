import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../routes.dart';
import 'common.dart';

/// Der KI-Assistent "Tag planen": ein kleiner violetter Knopf unten rechts,
/// nur bei Listen und auf der Karte. Öffnet ein Fenster mit Ideen.
class AssistantButton extends StatelessWidget {
  const AssistantButton({super.key});

  static const ideas = [
    ('Entspannter Tag', 'Entspannter Tag mit Kaffee, Natur und abends Drinks. Nicht zu teuer.'),
    ('Regentag', 'Regentag: drinnen, gemütlich, gutes Essen und etwas Kultur.'),
    ('Date', 'Ein Date am Abend: schöner Ort für Drinks, dann gutes Essen.'),
    ('Mit Kindern', 'Ein Tag mit Kindern: draußen spielen, einfaches Essen, nicht zu weit laufen.'),
    ('Feierabend', 'Feierabend in der Nähe: ein Spaziergang und danach ein Bier draußen.'),
    ('Mit Besuch', 'Besuch von außerhalb: die schönsten Ecken in der Nähe an einem Tag.'),
  ];

  static Future<void> open(BuildContext context) {
    final text = TextEditingController();
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: LoclColors.white,
      builder: (c) {
        void go(String prompt) {
          Navigator.pop(c);
          LoclRoutes.trip(context, prompt: prompt);
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(c).bottom + 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 36, height: 36,
                decoration: BoxDecoration(color: LoclColors.violet, shape: BoxShape.circle),
                child: Icon(Icons.auto_awesome_rounded, color: LoclColors.white, size: 18),
              ),
              const SizedBox(width: 10),
              Text('Tag planen', style: LoclType.heading),
            ]),
            const SizedBox(height: 6),
            Text('Worauf hast du Lust? Ich stelle dir einen Plan aus Spots in deiner Nähe zusammen. Den kannst du als Liste speichern.',
                style: LoclType.meta.copyWith(fontSize: 14)),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final i in ideas) LoclChip(label: i.$1, onTap: () => go(i.$2)),
            ]),
            const SizedBox(height: 14),
            TextField(
              controller: text,
              inputFormatters: [LengthLimitingTextInputFormatter(300)],
              textInputAction: TextInputAction.go,
              onSubmitted: (v) {
                if (v.trim().isNotEmpty) go(v.trim());
              },
              decoration: loclInput('Oder schreib selbst', hint: 'z. B. Brunch und danach an die Isar'),
            ),
          ]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Tag planen',
        excludeSemantics: true,
        child: Pressable(
          scale: 0.92,
          onTap: () => open(context),
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: LoclColors.violet,
              borderRadius: BorderRadius.circular(999),
              boxShadow: [BoxShadow(color: LoclColors.violet.withValues(alpha: 0.4), blurRadius: 18, offset: const Offset(0, 8))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.auto_awesome_rounded, color: LoclColors.white, size: 20),
              const SizedBox(width: 8),
              Text('Tag planen', style: LoclType.textStrong.copyWith(color: LoclColors.white, fontSize: 14)),
            ]),
          ),
        ),
      );
}

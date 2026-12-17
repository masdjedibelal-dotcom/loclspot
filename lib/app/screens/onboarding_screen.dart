import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../widgets/common.dart';

/// Interessen wählen, daraus wird der Feed.
class InterestsScreen extends StatefulWidget {
  const InterestsScreen({super.key, required this.onDone, this.onBack});
  final VoidCallback onDone;
  final VoidCallback? onBack;

  @override
  State<InterestsScreen> createState() => _InterestsScreenState();
}

class _InterestsScreenState extends State<InterestsScreen> {
  late Set<String> _selected;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _selected = {...context.store.interests};
  }

  /// Belal 15.12.: Zähler steckt im Knopf ("Weiter · 7 gewählt"), statt
  /// allein darüber zu schweben. Unter drei sagt der Knopf, was fehlt.
  String get _buttonLabel {
    final n = _selected.length;
    if (n >= 3) return 'Weiter · $n gewählt';
    if (n == 0) return 'Wähl mindestens drei';
    return 'Noch ${3 - n} wählen';
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return Scaffold(
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (widget.onBack != null)
                  RoundIconButton(icon: Icons.arrow_back_ios_new_rounded, label: 'Zurück', onPressed: widget.onBack),
                const SizedBox(width: 12),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: 1 / 3, minHeight: 8,
                      backgroundColor: LoclColors.lilac, color: LoclColors.pink,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text('1 von 3', style: LoclType.meta.copyWith(fontSize: 14, fontWeight: FontWeight.w700)),
              ]),
            ]),
          ),
          const SizedBox(height: 4),
          // Liste läuft weich unter den festen Knopf aus (kein harter Schnitt).
          Expanded(
            child: ScrollFade(
              color: bg,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 36),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // Belal 17.12.: Überschrift scrollt mit, fest bleibt nur der Fortschritt.
                  Text('Worauf hast du Lust?', style: LoclType.title.copyWith(fontSize: 38, height: 1.02)),
                  const SizedBox(height: 10),
                  Text('Wähl mindestens drei. Dann findest du hier, was dazu um dich los ist, und erlebst es draußen.',
                      style: LoclType.text.copyWith(fontSize: 18, height: 1.4, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 18),
                  for (final (group, items) in loclInterestGroups) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 10),
                      child: Text(group, style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.grey)),
                    ),
                    // Belal 15.12.: gewählte Pillen gerade, nicht schräg (wirkte unruhig).
                    Wrap(spacing: 10, runSpacing: 10, children: [
                      for (final (name, color) in items)
                        LoclChip(
                          label: name, color: color, height: 44,
                          selected: _selected.contains(name),
                          onTap: () => setState(() => _selected.contains(name) ? _selected.remove(name) : _selected.add(name)),
                        ),
                    ]),
                    const SizedBox(height: 14),
                  ],
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: LoclButton(
              label: _buttonLabel, expand: true,
              onPressed: _selected.length < 3
                  ? null
                  : () {
                      store.setInterests(_selected);
                      widget.onDone();
                    },
            ),
          ),
        ]),
      ),
    );
  }
}

/// Interessen zur Auswahl (Belal 14.12.): Dinge, die man zusammen macht,
/// in vier Gruppen. Nur kräftige Farben, damit "ausgewählt" sichtbar ist.
final loclInterestGroups = [
  ('Bewegen', [
    ('Laufen', LoclColors.sky),
    ('Padel & Tennis', LoclColors.mint),
    ('Bouldern', LoclColors.sun),
    ('Fitness', LoclColors.sky),
    ('Yoga', LoclColors.hotPink),
    ('Ballsport', LoclColors.mint),
    ('Radfahren', LoclColors.sun),
    ('Tanzen', LoclColors.pink),
  ]),
  ('Draußen', [
    ('Wandern', LoclColors.mint),
    ('Baden & Sauna', LoclColors.sky),
    ('Biergarten', LoclColors.sun),
    ('Picknick & Park', LoclColors.mint),
  ]),
  ('Ausgehen', [
    ('Kaffee', LoclColors.sun),
    ('Brunch', LoclColors.hotPink),
    ('Essen gehen', LoclColors.pink),
    ('Wein & Drinks', LoclColors.violet),
    ('Clubbing', LoclColors.violet),
    ('Konzerte', LoclColors.pink),
    ('Pub-Quiz & Spieleabend', LoclColors.sky),
  ]),
  ('Kultur & Kreativ', [
    ('Ausstellungen', LoclColors.sky),
    ('Kino', LoclColors.violet),
    ('Comedy & Open Mic', LoclColors.sun),
    ('Töpfern & Workshops', LoclColors.hotPink),
    ('Flohmarkt & Vintage', LoclColors.mint),
  ]),
];

final loclInterests = [for (final (_, items) in loclInterestGroups) ...items];

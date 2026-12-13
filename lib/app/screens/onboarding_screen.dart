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

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (widget.onBack != null)
                RoundIconButton(icon: Icons.arrow_back_ios_new_rounded, label: 'Zurück', onPressed: widget.onBack),
              const SizedBox(width: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: 0.33, minHeight: 8,
                    backgroundColor: LoclColors.lilac, color: LoclColors.pink,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text('1 von 3', style: LoclType.meta.copyWith(fontSize: 14, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 18),
            Text('Worauf hast du Lust?', style: LoclType.title),
            const SizedBox(height: 10),
            Text('Wähl mindestens drei. Danach schlagen wir dir Spots, Aktivitäten und Gruppen vor.',
                style: LoclType.text.copyWith(color: LoclColors.grey)),
            const SizedBox(height: 18),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Wrap(spacing: 10, runSpacing: 10, children: [
              for (final (name, color) in loclInterests)
                LoclChip(
                  label: name, color: color, height: 48, tilt: true,
                  selected: _selected.contains(name),
                  onTap: () => setState(() => _selected.contains(name) ? _selected.remove(name) : _selected.add(name)),
                ),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            Center(child: Text('${_selected.length} ausgewählt', style: LoclType.meta.copyWith(fontSize: 14))),
            const SizedBox(height: 10),
            LoclButton(
              label: 'Weiter', expand: true,
              onPressed: _selected.length < 3
                  ? null
                  : () {
                      store.setInterests(_selected);
                      widget.onDone();
                    },
            ),
          ]),
        ),
      ),
    );
  }
}

/// Interessen zur Auswahl beim Start. Belal 13.12.: ausgewählt muss
/// man es sehen, deshalb nur kräftige Farben (keine hellen Pastelltöne).
final loclInterests = [
  ('Kaffee', LoclColors.sun),
  ('Brunch', LoclColors.hotPink),
  ('Natur', LoclColors.mint),
  ('Drinks', LoclColors.violet),
  ('Essen gehen', LoclColors.pink),
  ('Kultur', LoclColors.sky),
  ('Sport', LoclColors.mint),
  ('Neue Leute', LoclColors.pink),
  ('Musik', LoclColors.sun),
  ('Flohmarkt', LoclColors.mint),
  ('Laufen', LoclColors.sky),
  ('Rooftops', LoclColors.violet),
  ('Tennis', LoclColors.mint),
  ('Fitness', LoclColors.sky),
  ('Yoga', LoclColors.hotPink),
  ('Tanzen', LoclColors.pink),
  ('Bouldern', LoclColors.sun),
  ('Brettspiele', LoclColors.violet),
  ('Fotografie', LoclColors.sky),
  ('Konzerte', LoclColors.violet),
];

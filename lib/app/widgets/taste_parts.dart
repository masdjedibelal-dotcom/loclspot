import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import 'common.dart';

/// Lang drücken auf eine Ort-Karte (Personalisierung 16.12.): warum dale den
/// Ort zeigt, und "Nicht mein Ding".
Future<void> showSpotTasteSheet(BuildContext context, LoclSpot s) async {
  final store = context.store;
  final why = store.tasteNovel.contains(s.id) ? 'Mal was Neues: ein guter Ort, den du so noch nicht kennst.' : store.taste.reason(s);
  final hide = await showGlassSheet<bool>(
    context,
    builder: (c) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.heading.copyWith(fontSize: 19)),
          const SizedBox(height: 6),
          Text(why == null ? 'dale zeigt dir diesen Ort, weil er gut ist und gerade passt.' : 'Warum du das siehst: $why.',
              style: LoclType.meta.copyWith(fontSize: 14)),
          const SizedBox(height: 14),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.visibility_off_outlined, color: LoclColors.ink),
            title: Text('Nicht mein Ding', style: LoclType.textStrong),
            subtitle: Text('Ort ausblenden, ähnliche Orte kommen seltener.', style: LoclType.meta),
            onTap: () => Navigator.of(c).pop(true),
          ),
        ]),
      ),
    ),
  );
  if (hide != true || !context.mounted) return;
  await store.dismissSpot(s.id);
  if (context.mounted) showLoclSnack(context, 'Ausgeblendet. Zurückholen in Einstellungen > Für dich.');
}

/// Einstellungen > Für dich: Schalter, was dale über dich weiß, zurücksetzen.
class TasteScreen extends StatelessWidget {
  const TasteScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TasteScreen()));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: context.store,
        builder: (context, _) {
          final store = context.store;
          final t = store.taste;
          final subs = t.topSubs();
          final kinds = t.topEventKinds();
          Widget chips(List<String> l) => Wrap(spacing: 6, runSpacing: 6, children: [
                for (final x in l)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: LoclColors.pink.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
                    child: Text(x, style: LoclType.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w800, color: LoclColors.pink)),
                  ),
              ]);
          Widget block(String title, Widget child) => Padding(
                padding: const EdgeInsets.fromLTRB(4, 18, 4, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: LoclType.textStrong),
                  const SizedBox(height: 8),
                  child,
                ]),
              );
          final hidden = store.dismissedIds;
          return Scaffold(
            backgroundColor: LoclColors.white,
            appBar: loclAppBar('Für dich'),
            body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
              SwitchListTile(
                secondary: const Icon(Icons.auto_awesome_outlined),
                title: Text('Für dich anpassen', style: LoclType.textStrong),
                subtitle: Text(
                    'dale sortiert Orte, Events, Listen und Gruppen nach dem, was du magst. Aus: für alle gleich, dein Profil wird gelöscht.',
                    style: LoclType.meta),
                value: store.personalize,
                activeTrackColor: LoclColors.ink,
                onChanged: (v) => store.setPersonalize(v).catchError((_) {
                  if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
                }),
              ),
              if (store.personalize) ...[
                block(
                    'Was dale über dich weiß',
                    Text(
                        'Aus deinen Interessen, Lieblingsspots, gespeicherten Orten und Listen, Zusagen und Besuchen. '
                        'Nur du siehst das. Es geht nicht an andere Leute, nicht an Werbung und nicht an unsere Statistik.',
                        style: LoclType.meta.copyWith(fontSize: 14))),
                if (subs.isNotEmpty) block('Du magst', chips(subs)),
                if (kinds.isNotEmpty) block('Events, die dir gefallen', chips(kinds)),
                if (t.interests.isNotEmpty) block('Deine Interessen', chips(t.interests.take(8).toList())),
                if (subs.isEmpty && kinds.isEmpty)
                  block('Noch wenig bekannt',
                      Text('Speicher Orte, sag bei Events zu oder markier Lieblingsspots, dann wird es persönlicher.', style: LoclType.meta.copyWith(fontSize: 14))),
                if (hidden.isNotEmpty)
                  block(
                      'Ausgeblendet',
                      Row(children: [
                        Expanded(child: Text('${hidden.length} ${hidden.length == 1 ? 'Ort' : 'Orte'} als „Nicht mein Ding“', style: LoclType.meta.copyWith(fontSize: 14))),
                        TextButton(
                          onPressed: () async {
                            for (final id in hidden.toList()) {
                              await store.dismissSpot(id, on: false);
                            }
                          },
                          child: Text('Alle wieder zeigen', style: LoclType.textStrong.copyWith(color: LoclColors.pink)),
                        ),
                      ])),
                const SizedBox(height: 24),
                ListTile(
                  leading: const Icon(Icons.restart_alt_rounded),
                  title: Text('Zurücksetzen', style: LoclType.textStrong),
                  subtitle: Text('dale vergisst deinen Geschmack und fängt neu an.', style: LoclType.meta),
                  onTap: () async {
                    final ok = await showGlassConfirm(context,
                        title: 'Geschmack zurücksetzen?',
                        text: 'Gespeichertes, Listen und Zusagen bleiben. dale zählt sie für Vorschläge erst ab jetzt wieder.',
                        action: 'Zurücksetzen');
                    if (!ok || !context.mounted) return;
                    try {
                      await store.resetTaste();
                      if (context.mounted) showLoclSnack(context, 'Zurückgesetzt.');
                    } catch (_) {
                      if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
                    }
                  },
                ),
              ],
            ]),
          );
        },
      );
}

/// Kurzer Grund für eine Ort-Karte, oder null.
String? spotReason(BuildContext context, LoclSpot s) {
  final store = context.store;
  if (store.tasteNovel.contains(s.id)) return 'Mal was Neues';
  return store.taste.reason(s);
}

/// "Will ich hin" bekommt dieselbe Farbe wie im Onboarding (Lila).
Color? reasonColor(String? why) => why == 'Will ich hin' ? LoclColors.activity : null;

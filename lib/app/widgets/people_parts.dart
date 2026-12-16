import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import 'auth_gate.dart';
import 'avatar_stack.dart';
import 'cards.dart';
import 'common.dart';
import 'meetup_card.dart' show startMeetupAnywhere;

/// People (Belal 16.12.): Leute zum gemeinsamen Erleben finden.
/// Geste = 🙌 High Five, beidseitig = verbunden. Sprache schlicht:
/// "Gemeinsame Bekannte", "Gemeinsame Interessen", "Gemeinsame Lieblingsspots".

/// Karte "Zusammen was erleben?" im Profil einer anderen Person.
class TogetherCard extends StatelessWidget {
  const TogetherCard({super.key, required this.common});
  final PeopleCommon common;

  @override
  Widget build(BuildContext context) {
    final c = common;
    final names = c.people.map((p) => p.displayName.split(' ').first).toList();
    final more = c.peopleCount - names.length;
    final peopleText = names.isEmpty
        ? ''
        : more > 0
            ? '${names.join(', ')} und $more weitere'
            : names.length == 1
                ? names.first
                : '${names.sublist(0, names.length - 1).join(', ')} und ${names.last}';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: LoclColors.cream,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Zusammen was erleben?', style: LoclType.textStrong.copyWith(fontSize: 15)),
        if (c.peopleCount > 0) ...[
          const SizedBox(height: 10),
          _Label('Ihr kennt beide'),
          const SizedBox(height: 6),
          Row(children: [
            AvatarStack(people: c.people, total: c.peopleCount, size: 28, max: 3),
            const SizedBox(width: 10),
            Expanded(
              child: Text(peopleText, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.ink)),
            ),
          ]),
        ],
        if (c.interests.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Label('Gemeinsame Interessen'),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final i in c.interests) PeopleChip(i, highlight: true)]),
        ],
        if (c.activities > 0) ...[
          const SizedBox(height: 12),
          _Label('Schon zusammen erlebt'),
          const SizedBox(height: 4),
          Text(c.activities == 1 ? 'Ihr wart schon bei 1 Aktivität zusammen.' : 'Ihr wart schon bei ${c.activities} Aktivitäten zusammen.',
              style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.ink)),
        ],
        if (c.events.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Label('Gemeinsame Events'),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final e in c.events) PeopleChip('🎟 ${e.$2}')]),
        ],
        if (c.groups.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Label('Gemeinsame Gruppen'),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final g in c.groups) PeopleChip(g.$2)]),
        ],
        if (c.spots.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Label('Gemeinsame Lieblingsspots'),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final s in c.spots)
              PeopleChip('📍 ${s.$2}', onTap: () async {
                final found = await context.store.fetchSpots([s.$1]);
                if (found.isNotEmpty && context.mounted) LoclRoutes.spot(context, found.first);
              }),
          ]),
        ],
      ]),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Text(text, style: LoclType.meta.copyWith(fontSize: 12, color: LoclColors.grey, fontWeight: FontWeight.w600));
}

/// Kleine Pille für Interessen und Spots.
class PeopleChip extends StatelessWidget {
  const PeopleChip(this.text, {super.key, this.highlight = false, this.onTap});
  final String text;
  final bool highlight;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: highlight ? LoclColors.blush : LoclColors.card,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: highlight ? LoclColors.blush : LoclColors.line),
      ),
      child: Text(text,
          style: LoclType.meta.copyWith(
              fontSize: 12.5,
              color: highlight ? LoclColors.pink : LoclColors.ink,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w500)),
    );
    return onTap == null ? chip : GestureDetector(onTap: onTap, child: chip);
  }
}

/// Text auf dem High-Five-Knopf je nach Stand.
String highFiveLabel({required bool iGave, required bool theyGave}) {
  if (iGave && theyGave) return 'Connected';
  if (iGave) return '🙌 Angefragt';
  if (theyGave) return '🙌 Zurück connecten';
  return '🙌 Connecten';
}

/// Gibt ein High Five (mit Login-Prüfung und verständlichen Fehlern).
/// Liefert true, wenn es geklappt hat.
Future<bool> giveHighFive(BuildContext context, LoclPerson p, {bool theyGave = false}) async {
  if (!await ensureSignedIn(context)) return false;
  if (!context.mounted) return false;
  // Belal 16.12.: beim ersten High Five einmal kurz erklären, wie man sich verbindet.
  if (!await _explainHighFiveOnce(context, p)) return false;
  if (!context.mounted) return false;
  try {
    await context.store.highFive(p.id);
    if (context.mounted) {
      if (theyGave) {
        // Belal 17.12.: beide gedrückt -> direkt zusammen was starten.
        await _connectedSheet(context, p);
      } else {
        showLoclSnack(context, '🙌 Anfrage an ${p.firstName}. Connectet ${p.firstName} zurück, seid ihr connected.');
      }
    }
    return true;
  } catch (e) {
    if (context.mounted) showLoclSnack(context, errorText(e));
    return false;
  }
}

/// Beide haben gedrückt (Belal 17.12.): "¡dale! Ihr seid connected" und
/// direkt "Aktivität starten".
Future<void> _connectedSheet(BuildContext context, LoclPerson p) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            personAvatarOf(p, size: 72),
            const SizedBox(height: 12),
            Text('¡dale! Ihr seid connected', style: LoclType.card.copyWith(fontSize: 20), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text('Du und ${p.firstName} seht jetzt Momente, War hier und Listen. Lust, gleich was zusammen zu machen?',
                textAlign: TextAlign.center, style: LoclType.meta.copyWith(fontSize: 14)),
            const SizedBox(height: 16),
            LoclButton(
              label: 'Aktivität starten',
              expand: true,
              onPressed: () {
                Navigator.pop(ctx);
                startMeetupAnywhere(context);
              },
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Später', style: LoclType.textStrong.copyWith(color: LoclColors.grey))),
          ]),
        ),
      ),
    );

const highFiveExplainer =
    'Drückt ihr beide auf Connecten, seid ihr connected. Dann seht ihr Momente, War hier und Listen und könnt zusammen was unternehmen.';

const _explainedKey = 'connect_explained';

/// Zeigt beim allerersten High Five ein kurzes Info-Blatt. Liefert false,
/// wenn die Person abbricht.
Future<bool> _explainHighFiveOnce(BuildContext context, LoclPerson p) async {
  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_explainedKey) == true) return true;
  } catch (_) {
    return true;
  }
  if (!context.mounted) return false;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('So connectet ihr euch', style: LoclType.card.copyWith(fontSize: 20)),
          const SizedBox(height: 14),
          for (final (i, t) in const [
            ('1', 'Du drückst auf 🙌 Connecten.'),
            ('2', 'Drückt die andere Person auch, seid ihr connected.'),
            ('3', 'Dann seht ihr Momente, War hier und Listen, schreibt euch und startet zusammen was.'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 26, height: 26, alignment: Alignment.center,
                  decoration: BoxDecoration(color: LoclColors.blush, shape: BoxShape.circle),
                  child: Text(i, style: LoclType.meta.copyWith(color: LoclColors.pink, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(t, style: LoclType.text.copyWith(fontSize: 15))),
              ]),
            ),
          const SizedBox(height: 4),
          Text('Bis dahin seht ihr nur, was ihr gemeinsam habt.', style: LoclType.meta.copyWith(fontSize: 13)),
          const SizedBox(height: 16),
          LoclButton(
            label: '🙌 Mit ${p.firstName} connecten',
            expand: true,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ]),
      ),
    ),
  );
  if (ok == true) {
    try {
      await prefs.setBool(_explainedKey, true);
    } catch (_) {}
  }
  return ok == true;
}

/// Belal 16.12., Variante A "Zwei Hände": beide Hälften des High Fives
/// nebeneinander, damit klar ist, dass es beide braucht. Darunter der Knopf
/// und eine Zeile, wie man sich verbindet.
class HighFivePanel extends StatelessWidget {
  const HighFivePanel({super.key, required this.name, required this.iGave, required this.theyGave, required this.onTap});
  final String name;
  final bool iGave;
  final bool theyGave;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = iGave
        ? 'Wartet darauf, dass $name auch connectet'
        : theyGave
            ? '$name will sich mit dir connecten'
            : 'Noch nicht connected';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        decoration: BoxDecoration(color: LoclColors.cream, borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Hand(label: 'Du', done: iGave),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 21, 10, 0),
              child: SizedBox(width: 54, child: Divider(height: 2, thickness: 2, color: iGave && theyGave ? LoclColors.pink : LoclColors.line)),
            ),
            _Hand(label: name, done: theyGave),
          ]),
          const SizedBox(height: 10),
          Text(status, textAlign: TextAlign.center, style: LoclType.meta.copyWith(fontSize: 13, color: LoclColors.ink, fontWeight: FontWeight.w600)),
        ]),
      ),
      const SizedBox(height: 10),
      LoclButton(
        label: highFiveLabel(iGave: iGave, theyGave: theyGave),
        height: 44,
        variant: iGave ? LoclButtonVariant.soft : LoclButtonVariant.primary,
        expand: true,
        onPressed: onTap,
      ),
      const SizedBox(height: 8),
      Text(highFiveExplainer, textAlign: TextAlign.center, style: LoclType.meta.copyWith(fontSize: 12.5)),
    ]);
  }
}

class _Hand extends StatelessWidget {
  const _Hand({required this.label, required this.done});
  final String label;
  final bool done;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 84,
        child: Column(children: [
          Container(
            width: 44, height: 44, alignment: Alignment.center,
            decoration: BoxDecoration(
              color: done ? LoclColors.pink : LoclColors.card,
              shape: BoxShape.circle,
              border: Border.all(color: done ? LoclColors.pink : LoclColors.line, width: 2),
            ),
            child: Opacity(opacity: done ? 1 : 0.35, child: const Text('🙌', style: TextStyle(fontSize: 20))),
          ),
          const SizedBox(height: 4),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: done ? LoclColors.ink : LoclColors.grey)),
        ]),
      );
}

/// Geschlossenes Profil (Belal 16.12.): das Raster ist zu sehen, aber
/// verschwommen und mit Schloss, bis ihr verbunden seid. Zeigt nur Farben
/// als Platzhalter, keine echten Inhalte.
class LockedGrid extends StatelessWidget {
  const LockedGrid({super.key, required this.name, required this.iGave});
  final String name;
  final bool iGave;
  static const _tints = [Color(0xFFE7C9A9), Color(0xFFB9CBD9), Color(0xFFD7B8C6), Color(0xFFC6D8BE), Color(0xFFE2D3A8), Color(0xFFBFB5D9)];

  @override
  Widget build(BuildContext context) => Column(children: [
        Row(children: [
          for (final t in const ['War hier', 'Listen'])
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: t == 'War hier' ? LoclColors.ink : LoclColors.line, width: t == 'War hier' ? 2 : 1)),
                ),
                alignment: Alignment.center,
                child: Text(t, style: LoclType.textStrong.copyWith(fontSize: 14, color: t == 'War hier' ? LoclColors.ink : LoclColors.grey)),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(children: [
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
              child: GridView.count(
                crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 4, crossAxisSpacing: 4,
                children: [
                  for (final c in _tints)
                    DecoratedBox(decoration: BoxDecoration(color: LoclColors.soft(c), borderRadius: BorderRadius.circular(8))),
                ],
              ),
            ),
            Positioned.fill(
              child: Container(
                color: LoclColors.white.withValues(alpha: 0.4),
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.lock_outline_rounded, color: LoclColors.ink, size: 28),
                  const SizedBox(height: 8),
                  Text(
                    iGave ? 'Sichtbar, sobald $name auch connectet' : 'Sichtbar, sobald ihr connected seid',
                    textAlign: TextAlign.center,
                    style: LoclType.textStrong.copyWith(fontSize: 14),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ]);
}

/// Ein Vorschlag aus "Heute für dich" (People-Seite und Home-Karte).
class PeopleSuggestionTile extends StatelessWidget {
  const PeopleSuggestionTile({super.key, required this.s});
  final PeopleSuggestion s;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final p = s.person;
    final c = s.common;
    final gave = store.isFollowing(p.id);
    final reason = c.peopleLine ??
        (c.events.isNotEmpty
            ? 'Ihr seid beide bei ${c.events.first.$2}'
            : c.groups.isNotEmpty
                ? 'Ihr seid beide in ${c.groups.first.$2}'
                : c.spots.isNotEmpty
            ? 'Ihr mögt beide ${c.spots.first.$2}'
            : c.interests.isNotEmpty
                ? 'Ihr mögt beide ${c.interests.first}'
                : null);
    final chips = [
      ...c.interests.take(2),
      for (final sp in c.spots.take(c.peopleCount > 0 ? 1 : 0)) '📍 ${sp.$2}',
    ];
    return InkWell(
      onTap: () => LoclRoutes.person(context, p),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          personAvatarOf(p, size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.age != null ? '${p.displayName}, ${c.age}' : p.displayName,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 15)),
              if (reason != null)
                Text(reason, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12.5)),
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 5),
                Wrap(spacing: 5, runSpacing: 5, children: [for (final t in chips) PeopleChip(t, highlight: !t.startsWith('📍'))]),
              ],
            ]),
          ),
          const SizedBox(width: 8),
          LoclButton(
            label: gave ? '🙌 Angefragt' : '🙌 Connecten',
            height: 36,
            variant: gave ? LoclButtonVariant.soft : LoclButtonVariant.primary,
            onPressed: gave ? null : () => giveHighFive(context, p, theyGave: c.theyGave),
          ),
        ]),
      ),
    );
  }
}

/// "Leute, mit denen du was erleben könntest" als Karussell zum Wischen
/// (Belal 16.12.: in Entdecken und im Postfach, nicht im Home).
class PeopleCarousel extends StatefulWidget {
  const PeopleCarousel({super.key, this.padding = const EdgeInsets.symmetric(horizontal: 16)});
  final EdgeInsets padding;

  @override
  State<PeopleCarousel> createState() => _PeopleCarouselState();
}

class _PeopleCarouselState extends State<PeopleCarousel> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.store.signedIn) context.store.loadPeopleToday();
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final list = store.peopleToday;
    if (!store.signedIn || list.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: widget.padding.copyWith(top: 14, bottom: 8),
        child: Row(children: [
          Expanded(child: Text('Leute, die du kennen könntest', style: LoclType.textStrong.copyWith(fontSize: 16))),
          AllLink(label: 'Alle', onPressed: () => LoclRoutes.friends(context)),
        ]),
      ),
      SizedBox(
        height: textScaled(context, 212),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: widget.padding,
          clipBehavior: Clip.none,
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => _PeopleCard(s: list[i]),
        ),
      ),
    ]);
  }
}

class _PeopleCard extends StatelessWidget {
  const _PeopleCard({required this.s});
  final PeopleSuggestion s;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final p = s.person;
    final c = s.common;
    final gave = store.isFollowing(p.id);
    final reason = c.peopleLine ??
        (c.events.isNotEmpty
            ? 'Beide bei ${c.events.first.$2}'
            : c.groups.isNotEmpty
                ? 'Beide in ${c.groups.first.$2}'
                : c.spots.isNotEmpty
                    ? 'Mögt beide ${c.spots.first.$2}'
                    : c.interests.isNotEmpty
                        ? 'Mögt beide ${c.interests.first}'
                        : null);
    return Pressable(
      onTap: () => LoclRoutes.person(context, p),
      child: Container(
        width: 168,
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
        decoration: BoxDecoration(
          color: LoclColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: LoclColors.line),
        ),
        child: Column(children: [
          personAvatarOf(p, size: 64),
          const SizedBox(height: 8),
          Text(c.age != null ? '${p.displayName}, ${c.age}' : p.displayName,
              maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: LoclType.textStrong.copyWith(fontSize: 14)),
          const SizedBox(height: 2),
          Text(reason ?? ' ', maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
              style: LoclType.meta.copyWith(fontSize: 12)),
          const Spacer(),
          LoclButton(
            label: gave ? '🙌 Angefragt' : '🙌 Connecten',
            height: 34,
            expand: true,
            variant: gave ? LoclButtonVariant.soft : LoclButtonVariant.primary,
            onPressed: gave ? null : () => giveHighFive(context, p, theyGave: c.theyGave),
          ),
        ]),
      ),
    );
  }
}

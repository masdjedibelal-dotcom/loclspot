import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import 'auth_gate.dart';
import 'cards.dart';
import 'common.dart';
import 'report_sheet.dart';

String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Karte für ein "Wer kommt mit?"-Treffen.
class MeetupCard extends StatelessWidget {
  const MeetupCard({super.key, required this.meetup, this.showSpot = true, this.width = 260});
  final LoclMeetup meetup;
  final bool showSpot;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final m = meetup;
    final spot = store.spot(m.spotId);
    final mine = m.host.id == store.userId;
    final joined = m.joiners.any((p) => p.id == store.userId);
    final started = !m.startsAt.isAfter(store.now);
    final people = [m.host, ...m.joiners];
    return SizedBox(
      width: width,
      child: SoftCard(
        padding: const EdgeInsets.all(14),
        onTap: () => showMeetup(context, m),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            personAvatarOf(m.host, size: 34),
            const SizedBox(width: 8),
            Expanded(
              child: Text(mine ? 'Dein Treffen' : '${m.host.name} sucht Leute',
                  style: LoclType.textStrong.copyWith(fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ]),
          const SizedBox(height: 8),
          Text(
            '${started ? 'Seit' : 'Um'} ${_hm(m.startsAt)}${showSpot && spot != null ? ' · ${spot.name}' : ''}',
            style: LoclType.card.copyWith(fontSize: 17), maxLines: 2, overflow: TextOverflow.ellipsis,
          ),
          if (m.note != null) ...[
            const SizedBox(height: 4),
            Text(m.note!, style: LoclType.text.copyWith(fontSize: 14), maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Text(
                people.length == 1 ? 'Noch niemand dabei' : '${people.length} dabei',
                style: LoclType.meta,
              ),
            ),
            if (!mine)
              LoclButton(
                label: joined ? 'Bin dabei ✓' : 'Bin dabei',
                height: 38,
                variant: joined ? LoclButtonVariant.soft : LoclButtonVariant.primary,
                onPressed: () async {
                  if (!await ensureSignedIn(context, reason: 'Melde dich an, um mitzukommen.')) return;
                  try {
                    await store.toggleMeetup(m);
                    if (context.mounted && !joined) showLoclSnack(context, '${m.host.name} sieht, dass du kommst.');
                  } catch (_) {
                    if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
                  }
                },
              ),
          ]),
        ]),
      ),
    );
  }
}

/// Treffen ohne vorher gewählten Spot (z. B. das "+" bei "Wer kommt mit?"):
/// erst einen Ort in der Nähe wählen, dann Zeit und Notiz.
Future<bool> startMeetupAnywhere(BuildContext context) async {
  if (!await ensureSignedIn(context, reason: 'Melde dich an, um ein Treffen zu starten.')) return false;
  if (!context.mounted) return false;
  final store = context.store;
  final spots = store.namedNearby.where((s) => !s.isVenue).take(8).toList();
  final spot = await showModalBottomSheet<LoclSpot>(
    context: context,
    showDragHandle: true,
    backgroundColor: LoclColors.white,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Wo triffst du dich?', style: LoclType.heading),
          const SizedBox(height: 8),
          if (spots.isEmpty) Text('Wir finden gerade keine Orte in deiner Nähe.', style: LoclType.text),
          for (final s in spots)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.place_outlined),
              title: Text(s.name, style: LoclType.textStrong),
              subtitle: Text('${s.categoryLabel} · ${s.distanceText}', style: LoclType.meta),
              onTap: () => Navigator.pop(c, s),
            ),
        ]),
      ),
    ),
  );
  if (spot == null || !context.mounted) return false;
  return startMeetup(context, spot);
}

/// Fragt Zeit und Notiz ab und legt ein Treffen an. true, wenn es angelegt wurde.
Future<bool> startMeetup(BuildContext context, LoclSpot spot) async {
  if (!await ensureSignedIn(context, reason: 'Melde dich an, um ein Treffen zu starten.')) return false;
  if (!context.mounted) return false;
  final note = TextEditingController();
  final pick = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(c).bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Wer kommt mit?', style: LoclType.heading),
        const SizedBox(height: 4),
        Text('Leute in der Nähe sehen dein Treffen bei ${spot.name} und können zusagen. 3 Stunden nach Start ist es weg.',
            style: LoclType.meta),
        const SizedBox(height: 12),
        TextField(controller: note, maxLength: 140, decoration: loclInput('Was hast du vor?', hint: 'z. B. Ein Bier und quatschen, bin allein hier')),
        const SizedBox(height: 4),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final mnt in [0, 30, 60, 120])
            LoclChip(label: mnt == 0 ? 'Jetzt' : mnt < 60 ? 'In $mnt Min' : 'In ${mnt ~/ 60} Std', onTap: () => Navigator.pop(c, mnt)),
        ]),
      ]),
    ),
  );
  if (pick == null || !context.mounted) return false;
  try {
    await context.store.createMeetup(spot.id, DateTime.now().add(Duration(minutes: pick)), note.text);
    if (context.mounted) showLoclSnack(context, 'Dein Treffen ist drin. Wir sagen dir, wer mitkommt.');
    return true;
  } catch (_) {
    if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
    return false;
  }
}

/// Das "Inserat" eines Treffens: wer, wann, wo, was, wer schon dabei ist.
Future<void> showMeetup(BuildContext context, LoclMeetup m) => showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: LoclColors.white,
      builder: (c) => ListenableBuilder(
        listenable: context.store,
        builder: (c, _) {
          final store = context.store;
          final spot = store.spot(m.spotId);
          final mine = m.host.id == store.userId;
          final joined = m.joiners.any((p) => p.id == store.userId);
          final started = !m.startsAt.isAfter(store.now);
          final cover = spot == null ? null : store.coverFor(spot);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  GestureDetector(onTap: () => LoclRoutes.person(context, m.host), child: personAvatarOf(m.host, size: 54)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(mine ? 'Dein Treffen' : m.host.name, style: LoclType.heading.copyWith(fontSize: 22)),
                      Text('${started ? 'Seit' : 'Heute um'} ${_hm(m.startsAt)} · bis ${_hm(m.startsAt.add(const Duration(hours: 3)))}',
                          style: LoclType.meta.copyWith(fontSize: 14)),
                    ]),
                  ),
                ]),
                if (m.note != null) ...[
                  const SizedBox(height: 14),
                  // Der Text der Person als Zitat, ruhig in Schwarz (max. 140 Zeichen).
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.only(left: 12, top: 2, bottom: 2),
                    decoration: BoxDecoration(border: Border(left: BorderSide(color: LoclColors.ink, width: 3))),
                    child: Text('„${m.note!}“', style: LoclType.text.copyWith(fontSize: 17, fontWeight: FontWeight.w600, color: LoclColors.ink)),
                  ),
                ],
                if (spot != null) ...[
                  const SizedBox(height: 14),
                  SoftCard(
                    padding: const EdgeInsets.all(10),
                    onTap: () => LoclRoutes.spot(context, spot),
                    child: Row(children: [
                      Container(
                        width: 56, height: 56, clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(color: spot.mood.color, borderRadius: BorderRadius.circular(14)),
                        child: cover != null ? Image.network(cover, fit: BoxFit.cover) : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(spot.name, style: LoclType.textStrong),
                          Text(spot.meta, style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ]),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ]),
                  ),
                ],
                const SizedBox(height: 14),
                Text(m.joiners.isEmpty ? 'Noch niemand dabei. Sei die erste Person.' : '${m.joiners.length} kommen mit',
                    style: LoclType.textStrong),
                if (m.joiners.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final p in m.joiners)
                      GestureDetector(
                        onTap: () => LoclRoutes.person(context, p),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          personAvatarOf(p, size: 40),
                          Text(p.name, style: LoclType.meta.copyWith(fontSize: 11)),
                        ]),
                      ),
                  ]),
                ],
                const SizedBox(height: 6),
                Row(children: [
                  // Sicherheitstipps als kleines Popover hinter dem ⓘ statt als Kasten.
                  Tooltip(
                    triggerMode: TooltipTriggerMode.tap,
                    showDuration: const Duration(seconds: 6),
                    margin: const EdgeInsets.symmetric(horizontal: 24),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: LoclColors.ink, borderRadius: BorderRadius.circular(14)),
                    textStyle: LoclType.meta.copyWith(color: LoclColors.pureWhite, fontSize: 13),
                    message: 'Triff dich nur an öffentlichen Orten, sag jemandem Bescheid, wo du bist, und geh, wenn sich etwas falsch anfühlt.',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.info_outline_rounded, size: 18, color: LoclColors.grey),
                        const SizedBox(width: 6),
                        Text('Sicher treffen', style: LoclType.meta.copyWith(fontSize: 13)),
                      ]),
                    ),
                  ),
                  const Spacer(),
                  if (!mine)
                    TextButton.icon(
                      onPressed: () => reportContent(context, type: 'meetup', id: m.id, what: 'Treffen'),
                      icon: Icon(Icons.flag_outlined, size: 18, color: LoclColors.grey),
                      label: Text('Melden', style: LoclType.meta.copyWith(fontSize: 13)),
                    ),
                ]),
                const SizedBox(height: 8),
                if (!mine)
                  Row(children: [
                    Expanded(
                      child: LoclButton(
                        label: 'Nachricht', variant: LoclButtonVariant.soft, expand: true,
                        onPressed: () async {
                          if (!await ensureSignedIn(context, reason: 'Melde dich an, um zu schreiben.')) return;
                          if (context.mounted) LoclRoutes.dm(context, m.host);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: LoclButton(
                        label: joined ? 'Bin dabei ✓' : 'Bin dabei', expand: true,
                        variant: joined ? LoclButtonVariant.success : LoclButtonVariant.primary,
                        onPressed: () async {
                          if (!await ensureSignedIn(context, reason: 'Melde dich an, um mitzukommen.')) return;
                          try {
                            await store.toggleMeetup(m);
                          } catch (_) {
                            if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
                          }
                        },
                      ),
                    ),
                  ]),
              ]),
            ),
          );
        },
      ),
    );

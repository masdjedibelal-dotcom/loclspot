import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import '../widgets/avatar_stack.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/invite.dart';
import '../widgets/meetup_card.dart';
import 'meetup_chat_screen.dart';

/// "Leute gesucht" (Belal 14.12., Mock 2XTZaTGhTTKAx7YZ5gkKht):
/// Aufruf in einer Gruppe, Leute für etwas zu finden. Kein Termin nötig.
/// Modus "Alle direkt" (Bin dabei) oder "Ich wähle aus" (Anfragen).
/// Angenommene landen im Gesuch-Chat; der schließt bei "Erledigt" oder Ablauf.

String gesuchCount(LoclMeetup m) {
  final n = m.joiners.length;
  if (m.spotsNeeded == null) return n == 0 ? 'Noch niemand dabei' : '$n dabei';
  return '$n von ${m.spotsNeeded} gefunden';
}

/// Karte im Standard-Aktivitätslook: Ersteller, Text, Gesichter, Knopf.
class GesuchCard extends StatelessWidget {
  const GesuchCard({super.key, required this.m, this.width});
  final LoclMeetup m;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final mine = m.host.id == store.userId;
    final joined = m.joiners.any((p) => p.id == store.userId);
    final asked = store.requestedMeetup(m);
    const ink = Color(0xFF111111);
    final spot = m.spotId == null ? null : store.spot(m.spotId!);
    final card = Material(
      color: activityColor(m.activity),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => GesuchScreen.open(context, m),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              personAvatarOf(m.host, size: 22),
              const SizedBox(width: 6),
              Flexible(child: Text(mine ? 'Du' : m.host.firstName, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 13, color: ink))),
              const SizedBox(width: 6),
              Icon(activityIcon(m.activity ?? ''), size: 15, color: ink.withValues(alpha: 0.6)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(999)),
                child: Text(m.spotsNeeded == 1 ? 'Partner gesucht' : 'Leute gesucht',
                    style: LoclType.meta.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
            ]),
            const SizedBox(height: 10),
            Text(m.note?.isNotEmpty == true ? m.note! : m.headline,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: LoclType.heading.copyWith(fontSize: 17, height: 1.25, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: ink)),
            if (spot != null && spot.hasName) ...[
              const SizedBox(height: 6),
              Row(children: [
                Icon(DaleIcons.place, size: 13, color: ink.withValues(alpha: 0.6)),
                const SizedBox(width: 4),
                Flexible(child: Text(spot.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(color: ink.withValues(alpha: 0.7)))),
              ]),
            ],
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: Row(children: [
                  if (m.joiners.isNotEmpty) ...[
                    AvatarStack(people: m.joiners, total: m.joiners.length, size: 22, max: 3, textColor: ink),
                    const SizedBox(width: 6),
                  ],
                  Flexible(child: Text(gesuchCount(m), maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(color: ink, fontWeight: FontWeight.w700))),
                ]),
              ),
              const SizedBox(width: 8),
              _GesuchAction(m: m, mine: mine, joined: joined, asked: asked),
            ]),
          ]),
        ),
      ),
    );
    return width == null ? card : SizedBox(width: width, child: card);
  }
}

/// Knopf rechts unten: Bin dabei / Anfragen / Angefragt / N Anfragen.
class _GesuchAction extends StatelessWidget {
  const _GesuchAction({required this.m, required this.mine, required this.joined, required this.asked});
  final LoclMeetup m;
  final bool mine, joined, asked;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF111111);
    final store = context.store;
    String label;
    VoidCallback? tap;
    if (mine) {
      final n = m.requested.length;
      label = n > 0 ? '$n ${n == 1 ? 'Anfrage' : 'Anfragen'}' : 'Ansehen';
      tap = () => GesuchScreen.open(context, m);
    } else if (joined) {
      label = 'Zum Chat';
      tap = () => MeetupChatScreen.open(context, m);
    } else if (asked) {
      label = 'Angefragt';
      tap = () => _join(context, store, m, false);
    } else if (store.declinedMeetup(m)) {
      return Text('Nicht dabei', style: LoclType.button.copyWith(fontSize: 14, color: ink.withValues(alpha: 0.45)));
    } else if (m.isFull) {
      return Text('Voll', style: LoclType.button.copyWith(fontSize: 14, color: ink.withValues(alpha: 0.45)));
    } else {
      label = m.picks ? 'Anfragen' : 'Bin dabei';
      tap = () => _join(context, store, m, true);
    }
    return Material(
      color: (joined || asked) ? ink.withValues(alpha: 0.08) : LoclColors.chip,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: tap,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Text(label, style: LoclType.button.copyWith(fontSize: 14, color: ink)),
        ),
      ),
    );
  }
}

Future<void> _join(BuildContext context, dynamic store, LoclMeetup m, bool join) async {
  HapticFeedback.selectionClick();
  try {
    await store.setMeetupStatus(m, join ? 'going' : null);
    if (join && !m.picks && context.mounted) showLoclSnack(context, 'Du bist dabei. Schreibt euch im Chat zusammen.');
    if (join && m.picks && context.mounted) showLoclSnack(context, 'Angefragt. ${m.host.firstName} entscheidet.');
  } catch (_) {
    if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
  }
}

// ---------------------------------------------------------------------------
// Alle Gesuche einer Gruppe
// ---------------------------------------------------------------------------

class GesucheScreen extends StatefulWidget {
  const GesucheScreen({super.key, required this.group});
  final LoclGroup group;

  static Future<void> open(BuildContext context, LoclGroup g) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => GesucheScreen(group: g)));

  @override
  State<GesucheScreen> createState() => _GesucheScreenState();
}

class _GesucheScreenState extends State<GesucheScreen> {
  String _f = 'Alle';

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final all = store.gesucheForGroup(widget.group);
    final list = switch (_f) {
      'Meine' => [for (final m in all) if (m.host.id == store.userId) m],
      'Dabei' => [for (final m in all) if (m.host.id != store.userId && (store.joinedMeetup(m) || store.requestedMeetup(m))) m],
      _ => [for (final m in all) if (!m.isFull || store.joinedMeetup(m)) m],
    };
    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: loclAppBar('Leute gesucht'),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: LoclColors.pink,
        foregroundColor: Colors.white,
        onPressed: () => editGesuch(context, widget.group),
        icon: const Icon(Icons.add_rounded),
        label: Text('Leute suchen', style: LoclType.button.copyWith(color: Colors.white)),
      ),
      body: RefreshIndicator(
        onRefresh: store.loadMeetups,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
          SizedBox(
            height: 38,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final f in const ['Alle', 'Meine', 'Dabei'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: LoclChip(label: f, height: 36, selected: _f == f, onTap: () => setState(() => _f = f)),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          if (list.isEmpty)
            EmptyCard(
              icon: Icons.person_search_rounded,
              title: _f == 'Alle' ? 'Gerade sucht niemand Leute.' : 'Hier ist noch nichts.',
              action: 'Leute suchen',
              onAction: () => editGesuch(context, widget.group),
            ),
          for (final m in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: GesuchCard(m: m)),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Erstellen / Bearbeiten
// ---------------------------------------------------------------------------

Future<void> editGesuch(BuildContext context, LoclGroup group, {LoclMeetup? edit}) =>
    showGlassSheet(context, builder: (_) => _GesuchEditor(group: group, edit: edit));

class _GesuchEditor extends StatefulWidget {
  const _GesuchEditor({required this.group, this.edit});
  final LoclGroup group;
  final LoclMeetup? edit;
  @override
  State<_GesuchEditor> createState() => _GesuchEditorState();
}

class _GesuchEditorState extends State<_GesuchEditor> {
  late String _what = widget.edit?.activity ?? meetupActivities.first;
  late final _text = TextEditingController(text: widget.edit?.note ?? '');
  late int? _count = widget.edit == null ? 1 : widget.edit!.spotsNeeded;
  late bool _picks = widget.edit?.picks ?? false;
  LoclSpot? _spot;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final id = widget.edit?.spotId;
    if (id != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _spot = context.store.spot(id));
      });
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final note = _text.text.trim();
    if (note.isEmpty) {
      showLoclSnack(context, 'Schreib kurz, wen du suchst.');
      return;
    }
    setState(() => _busy = true);
    final store = context.store;
    try {
      if (widget.edit == null) {
        await store.createGesuch(group: widget.group, activity: _what, note: note, spotsNeeded: _count, picks: _picks, spotId: _spot?.id);
      } else {
        await store.updateGesuch(widget.edit!, activity: _what, note: note, spotsNeeded: _count, picks: _picks, spotId: _spot?.id);
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
      }
    }
  }

  Future<void> _delete() async {
    final ok = await showGlassConfirm(context, title: 'Gesuch löschen?', text: 'Es verschwindet für alle, auch der Chat.', action: 'Löschen');
    if (ok != true || !mounted) return;
    try {
      await context.store.deleteMeetup(widget.edit!);
      if (mounted) Navigator.pop(context, 'deleted');
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(t, style: LoclType.textStrong.copyWith(fontSize: 14)),
      );

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: h * 0.86),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
          Text(widget.edit == null ? 'Leute suchen' : 'Gesuch bearbeiten', style: LoclType.pageTitle),
          _label('Was'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final a in meetupActivities)
              LoclChip(label: a, height: 36, selected: _what == a, onTap: () => setState(() => _what = a)),
          ]),
          _label('Wen suchst du?'),
          TextField(
            controller: _text,
            minLines: 2,
            maxLines: 4,
            maxLength: 140,
            textCapitalization: TextCapitalization.sentences,
            decoration: loclInput('Text', hint: 'z. B. Suche Padel-Partnerin, Level Anfänger, eher abends'),
          ),
          _label('Wie viele'),
          Wrap(spacing: 8, children: [
            for (final (l, v) in const [('1', 1), ('2', 2), ('3', 3), ('4+', 4), ('Egal', null)])
              LoclChip(label: l, height: 36, selected: _count == v, onTap: () => setState(() => _count = v)),
          ]),
          _label('Wer darf mit'),
          Row(children: [
            Expanded(child: _mode('Alle direkt', '"Bin dabei"', !_picks, () => setState(() => _picks = false))),
            const SizedBox(width: 10),
            Expanded(child: _mode('Ich wähle aus', 'Leute fragen an', _picks, () => setState(() => _picks = true))),
          ]),
          _label('Ort (optional)'),
          Material(
            color: LoclColors.cream,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () async {
                if (_spot != null) {
                  setState(() => _spot = null);
                  return;
                }
                final r = await pickSpotForChat(context, withTime: false);
                if (r != null && mounted) setState(() => _spot = r.$1);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Row(children: [
                  Icon(DaleIcons.place, size: 18, color: LoclColors.ink),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_spot?.name ?? 'Spot wählen', maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 14))),
                  Icon(_spot == null ? Icons.chevron_right_rounded : Icons.close_rounded, color: LoclColors.grey),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 20),
          LoclButton(label: _busy ? 'Einen Moment …' : widget.edit == null ? 'Posten' : 'Speichern', onPressed: _busy ? null : _save),
          if (widget.edit != null) ...[
            const SizedBox(height: 6),
            TextButton(
              onPressed: _delete,
              child: Text('Gesuch löschen', style: LoclType.textStrong.copyWith(color: const Color(0xFFE5484D))),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _mode(String title, String sub, bool on, VoidCallback tap) => Material(
        color: on ? LoclColors.ink : LoclColors.cream,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: LoclType.textStrong.copyWith(fontSize: 14, color: on ? LoclColors.white : LoclColors.ink)),
              const SizedBox(height: 2),
              Text(sub, style: LoclType.meta.copyWith(fontSize: 12, color: on ? LoclColors.white.withValues(alpha: 0.75) : LoclColors.grey)),
            ]),
          ),
        ),
      );
}

// ---------------------------------------------------------------------------
// Detail
// ---------------------------------------------------------------------------

class GesuchScreen extends StatefulWidget {
  const GesuchScreen({super.key, required this.meetup});
  final LoclMeetup meetup;

  static Future<void> open(BuildContext context, LoclMeetup m) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => GesuchScreen(meetup: m)));

  @override
  State<GesuchScreen> createState() => _GesuchScreenState();
}

class _GesuchScreenState extends State<GesuchScreen> {
  LoclMeetup _current(BuildContext context) {
    for (final m in context.store.gesuche) {
      if (m.id == widget.meetup.id) return m;
    }
    return widget.meetup;
  }

  Future<void> _decide(LoclMeetup m, LoclPerson p, bool accept) async {
    HapticFeedback.selectionClick();
    try {
      await context.store.decideRequest(m, p, accept);
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }

  Future<void> _done(LoclMeetup m) async {
    final ok = await showGlassConfirm(context,
        title: 'Gesuch erledigt?', text: 'Es verschwindet aus der Gruppe, der Chat wird geschlossen.', action: 'Erledigt');
    if (ok != true || !mounted) return;
    try {
      await context.store.closeMeetup(m);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich nochmal.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final m = _current(context);
    final mine = m.host.id == store.userId;
    final joined = store.joinedMeetup(m);
    final asked = store.requestedMeetup(m);
    final spot = m.spotId == null ? null : store.spot(m.spotId!);
    final c = activityColor(m.activity);
    return Scaffold(
      backgroundColor: LoclColors.white,
      appBar: loclAppBar('Leute gesucht', actions: [
        if (mine)
          Builder(
            builder: (b) => IconButton(
              icon: const Icon(Icons.more_horiz_rounded),
              onPressed: () async {
                final pick = await showGlassMenu<String>(b, const [
                  GlassMenuItem('edit', Icons.edit_outlined, 'Bearbeiten'),
                  GlassMenuItem('done', Icons.check_circle_outline_rounded, 'Gesuch erledigt'),
                ], width: 220);
                if (!context.mounted || pick == null) return;
                if (pick == 'done') return _done(m);
                LoclGroup? g;
                for (final x in store.myGroups) {
                  if (x.id == m.groupId) { g = x; break; }
                }
                if (g != null) await editGesuch(context, g, edit: m);
                if (mounted) setState(() {});
              },
            ),
          ),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(22)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              GestureDetector(onTap: () => LoclRoutes.person(context, m.host), child: personAvatarOf(m.host, size: 28)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(mine ? 'Du suchst' : '${m.host.firstName} sucht',
                    style: LoclType.textStrong.copyWith(fontSize: 14, color: const Color(0xFF111111))),
              ),
              Icon(activityIcon(m.activity ?? ''), color: const Color(0xFF111111)),
            ]),
            const SizedBox(height: 12),
            Text(m.note?.isNotEmpty == true ? m.note! : m.headline,
                style: LoclType.heading.copyWith(fontSize: 22, height: 1.25, fontWeight: FontWeight.w800, color: const Color(0xFF111111))),
            if (spot != null && spot.hasName) ...[
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () => LoclRoutes.spot(context, spot),
                child: Row(children: [
                  const Icon(DaleIcons.place, size: 16, color: Color(0xFF111111)),
                  const SizedBox(width: 6),
                  Flexible(child: Text(spot.name, style: LoclType.textStrong.copyWith(fontSize: 14, color: const Color(0xFF111111)))),
                ]),
              ),
            ],
            const SizedBox(height: 12),
            Text('${gesuchCount(m)} · ${m.picks ? 'Ersteller wählt aus' : 'Jeder kann direkt mit'}',
                style: LoclType.meta.copyWith(color: const Color(0xFF111111), fontWeight: FontWeight.w700)),
          ]),
        ),
        const SizedBox(height: 16),
        if (m.joiners.isNotEmpty) ...[
          Text('Dabei', style: LoclType.heading.copyWith(fontSize: 17)),
          const SizedBox(height: 6),
          for (final p in m.joiners)
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () => LoclRoutes.person(context, p),
              leading: personAvatarOf(p, size: 40),
              title: Text(p.id == store.userId ? 'Du' : p.firstName, style: LoclType.textStrong),
            ),
        ],
        if (mine && m.requested.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Anfragen', style: LoclType.heading.copyWith(fontSize: 17)),
          const SizedBox(height: 6),
          for (final p in m.requested)
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () => LoclRoutes.person(context, p),
              leading: personAvatarOf(p, size: 40),
              title: Text(p.firstName, style: LoclType.textStrong),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                TextButton(onPressed: () => _decide(m, p, false), child: Text('Ablehnen', style: LoclType.textStrong.copyWith(color: LoclColors.grey, fontSize: 14))),
                const SizedBox(width: 4),
                LoclButton(label: 'Annehmen', onPressed: m.isFull ? null : () => _decide(m, p, true)),
              ]),
            ),
        ],
        const SizedBox(height: 16),
        if (joined) ...[
          LoclButton(label: 'Zum Chat', icon: Icons.chat_bubble_outline_rounded, variant: LoclButtonVariant.dark, onPressed: () => MeetupChatScreen.open(context, m)),
          const SizedBox(height: 8),
          Text('Schreibt euch zusammen und macht was aus.', textAlign: TextAlign.center, style: LoclType.meta),
        ] else if (asked)
          LoclButton(label: 'Angefragt · zurückziehen', variant: LoclButtonVariant.soft, onPressed: () => _join(context, store, m, false))
        else if (store.declinedMeetup(m))
          Text('Diesmal hat es nicht gepasst.', textAlign: TextAlign.center, style: LoclType.meta)
        else if (!m.isFull)
          LoclButton(label: m.picks ? 'Anfragen' : 'Bin dabei', onPressed: () => _join(context, store, m, true)),
        if (mine) ...[
          const SizedBox(height: 10),
          LoclButton(label: 'Gesuch erledigt', icon: Icons.check_rounded, variant: LoclButtonVariant.soft, onPressed: () => _done(m)),
        ],
      ]),
    );
  }
}

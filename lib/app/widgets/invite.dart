import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import 'auth_gate.dart';
import 'cards.dart';
import 'common.dart';

/// Einladung zu einem Spot steckt als unsichtbare Markierung am Ende einer
/// Direktnachricht: "Text\n⟦spot:<id>|<ISO-Zeit oder leer>⟧".
final _marker = RegExp(r'\n?⟦spot:([^|⟧]+)\|([^⟧]*)⟧');

/// (Text ohne Markierung, Spot-ID, Uhrzeit)
(String, String?, DateTime?) parseInvite(String body) {
  final m = _marker.firstMatch(body);
  if (m == null) return (body, null, null);
  return (body.replaceFirst(_marker, '').trim(), m.group(1), DateTime.tryParse(m.group(2) ?? '')?.toLocal());
}

/// Nachrichtentext ohne Einladungs-Markierung (für Vorschauen).
String plainMessage(String body) {
  final (t, id, _) = parseInvite(body);
  return id == null ? body : '📍 Einladung${t.isEmpty ? '' : ': $t'}';
}

String _when(DateTime? t, DateTime now) {
  if (t == null) return 'Zeit offen';
  final hm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  final d = DateTime(t.year, t.month, t.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (d == 0) return t.isBefore(now.add(const Duration(minutes: 20))) ? 'Jetzt' : 'Heute $hm';
  if (d == 1) return 'Morgen $hm';
  return '${const ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'][t.weekday - 1]} $hm';
}

/// Einladungskarte in der Chat-Blase.
class InviteBubble extends StatelessWidget {
  const InviteBubble({super.key, required this.body, required this.mine, required this.sender});
  final String body;
  final bool mine;
  final LoclPerson sender;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final (text, spotId, at) = parseInvite(body);
    final spot = spotId == null ? null : store.spot(spotId);
    if (spot == null && spotId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => store.fetchSpots([spotId]));
    }
    final cover = spot == null ? null : store.coverFor(spot);
    final fg = mine ? LoclColors.pureWhite : LoclColors.ink;
    return SizedBox(
      width: 230,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('📍 EINLADUNG', style: LoclType.meta.copyWith(fontSize: 10.5, fontWeight: FontWeight.w800, color: mine ? LoclColors.pureWhite : LoclColors.pink)),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: spot == null ? null : () => LoclRoutes.spot(context, spot),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                height: 110, width: double.infinity,
                child: cover != null
                    ? Image.network(cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: spot?.mood.color ?? LoclColors.lilac))
                    : Container(color: spot?.mood.color ?? LoclColors.lilac),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(spot?.name ?? 'Spot', maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(color: LoclColors.ink)),
                  Text('${_when(at, store.now)}${spot != null && spot.distanceText.isNotEmpty ? ' · ${spot.distanceText}' : ''}',
                      style: LoclType.meta.copyWith(fontWeight: FontWeight.w700, color: LoclColors.pink)),
                ]),
              ),
            ]),
          ),
        ),
        if (text.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(text, style: LoclType.text.copyWith(color: fg, fontSize: 15)),
        ],
        if (!mine) ...[
          const SizedBox(height: 8),
          Row(children: [
            _Quick(label: 'Bin dabei 🙌', onTap: () => _reply(context, 'Bin dabei 🙌')),
            const SizedBox(width: 6),
            _Quick(label: 'Heute nicht', onTap: () => _reply(context, 'Heute klappt es leider nicht.')),
          ]),
        ],
      ]),
    );
  }

  Future<void> _reply(BuildContext context, String text) async {
    try {
      await context.store.api.sendDm(sender.id, text);
      if (context.mounted) showLoclSnack(context, 'Gesendet.');
    } catch (_) {
      if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
    }
  }
}

class _Quick extends StatelessWidget {
  const _Quick({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: LoclColors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: LoclColors.line)),
          child: Text(label, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700)),
        ),
      );
}

/// "Mit Freunden hingehen": Spot als Einladung (Zeit + kurzer Text) an
/// eine oder mehrere Personen schicken, denen man folgt.
Future<void> inviteFriends(BuildContext context, LoclSpot spot) async {
  if (!await ensureSignedIn(context, reason: 'Melde dich an, um Freunde einzuladen.')) return;
  if (!context.mounted) return;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: LoclColors.white,
    builder: (_) => _InviteSheet(spot: spot),
  );
}

class _InviteSheet extends StatefulWidget {
  const _InviteSheet({required this.spot});
  final LoclSpot spot;
  @override
  State<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<_InviteSheet> {
  final _text = TextEditingController();
  final _search = TextEditingController();
  List<LoclPerson>? _people;
  final _picked = <String>{};
  final _pickedGroups = <String>{};
  String _when = 'Jetzt';
  bool _busy = false;

  static const _whens = ['Jetzt', 'In 1 Std', 'Heute Abend', 'Morgen', 'Offen'];

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _load(); });
  }

  /// Freunde laden; wem ich zuletzt geschrieben habe, steht vorne.
  Future<void> _load() async {
    final api = context.store.api;
    try {
      final res = await Future.wait([api.followingPeople(), api.inbox().catchError((_) => <Conversation>[])]);
      final people = res[0] as List<LoclPerson>;
      final recent = [for (final c in res[1] as List<Conversation>) c.partner.id];
      int rank(LoclPerson p) {
        final i = recent.indexOf(p.id);
        return i < 0 ? 1 << 20 : i;
      }
      people.sort((a, b) {
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      if (mounted) setState(() => _people = people);
    } catch (_) {
      if (mounted) setState(() => _people = []);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _search.dispose();
    super.dispose();
  }

  DateTime? _at() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (_when) {
      'Jetzt' => now,
      'In 1 Std' => now.add(const Duration(hours: 1)),
      'Heute Abend' => now.hour >= 19 ? now.add(const Duration(minutes: 30)) : today.add(const Duration(hours: 19)),
      'Morgen' => today.add(const Duration(days: 1, hours: 18)),
      _ => null,
    };
  }

  int get _count => _picked.length + _pickedGroups.length;

  Future<void> _send() async {
    if (_count == 0) return;
    setState(() => _busy = true);
    final at = _at();
    final body = '${_text.text.trim()}\n⟦spot:${widget.spot.id}|${at?.toUtc().toIso8601String() ?? ''}⟧';
    final api = context.store.api;
    try {
      for (final id in _picked) {
        await api.sendDm(id, body);
      }
      // Eine Gruppe bekommt die Einladung einmal in ihren Chat.
      for (final id in _pickedGroups) {
        await api.sendGroupMessage(id, body);
      }
      if (!mounted) return;
      Navigator.pop(context);
      showLoclSnack(context, _count == 1 ? 'Einladung geschickt.' : '$_count Einladungen geschickt.');
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showLoclSnack(context, 'Das hat nicht geklappt.');
      }
    }
  }

  void _toggle(String id) => setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id));
  void _toggleGroup(String id) => setState(() => _pickedGroups.contains(id) ? _pickedGroups.remove(id) : _pickedGroups.add(id));

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final people = _people;
    final q = _search.text.trim().toLowerCase();
    final groups = store.myGroups.where((g) => q.isEmpty || g.name.toLowerCase().contains(q)).toList();
    final shown = (people ?? const <LoclPerson>[])
        .where((p) => q.isEmpty || p.name.toLowerCase().contains(q) || (p.username?.toLowerCase().contains(q) ?? false))
        .toList();
    final pickedPeople = (people ?? const <LoclPerson>[]).where((p) => _picked.contains(p.id)).toList();
    final pickedGroups = store.myGroups.where((g) => _pickedGroups.contains(g.id)).toList();
    final maxList = MediaQuery.sizeOf(context).height * 0.34;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Freunde einladen', style: LoclType.heading),
          Text('Schick ${widget.spot.name} als Einladung.', style: LoclType.meta, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 14),
          Text('Wen?', style: LoclType.textStrong),
          const SizedBox(height: 8),
          if (people == null)
            const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator(color: LoclColors.pink)))
          else if (people.isEmpty && store.myGroups.isEmpty)
            Text('Du folgst noch niemandem. Finde Freunde über dein Profil.', style: LoclType.meta)
          else ...[
            TextField(
              controller: _search,
              inputFormatters: [LengthLimitingTextInputFormatter(40)],
              textInputAction: TextInputAction.search,
              decoration: loclInput('Suchen', hint: 'Name oder Gruppe').copyWith(
                counterText: '',
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
            if (pickedPeople.isNotEmpty || pickedGroups.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 34,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final g in pickedGroups) _Picked(label: g.name, icon: Icons.groups_rounded, onRemove: () => _toggleGroup(g.id)),
                  for (final p in pickedPeople) _Picked(label: p.firstName, person: p, onRemove: () => _toggle(p.id)),
                ]),
              ),
            ],
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxList),
              child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                if (groups.isNotEmpty) ...[
                  Padding(padding: const EdgeInsets.only(top: 4, bottom: 4), child: Text('Gruppen', style: LoclType.meta)),
                  for (final g in groups)
                    _PickRow(
                      leading: CircleAvatar(radius: 18, backgroundColor: LoclColors.lilac, child: Icon(Icons.groups_rounded, size: 18, color: LoclColors.ink)),
                      title: g.name,
                      subtitle: 'Ganze Gruppe',
                      selected: _pickedGroups.contains(g.id),
                      onTap: () => _toggleGroup(g.id),
                    ),
                ],
                if (shown.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 4),
                    child: Text(q.isEmpty ? 'Freunde · zuletzt geschrieben zuerst' : 'Freunde', style: LoclType.meta),
                  ),
                for (final p in shown)
                  _PickRow(
                    leading: personAvatarOf(p, size: 36),
                    title: p.name,
                    subtitle: p.username == null ? null : p.handle,
                    selected: _picked.contains(p.id),
                    onTap: () => _toggle(p.id),
                  ),
                if (shown.isEmpty && groups.isEmpty)
                  Padding(padding: const EdgeInsets.all(12), child: Text('Niemand gefunden.', style: LoclType.meta)),
              ]),
            ),
          ],
          const SizedBox(height: 12),
          Text('Wann?', style: LoclType.textStrong),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final w in _whens)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: LoclChip(label: w, height: 34, selected: _when == w, onTap: () => setState(() => _when = w)),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _text, maxLength: 140, minLines: 2, maxLines: 4,
            keyboardType: TextInputType.multiline, textCapitalization: TextCapitalization.sentences,
            decoration: loclInput('Nachricht (optional)', hint: 'z. B. Lust auf ein Bier? Ich bin um 7 da.'),
          ),
          const SizedBox(height: 6),
          LoclButton(
            label: _count == 0 ? 'Wähl jemanden aus' : (_count == 1 ? 'Einladung schicken' : '$_count Einladungen schicken'),
            expand: true,
            onPressed: _busy || _count == 0 ? null : _send,
          ),
        ]),
      ),
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({required this.leading, required this.title, this.subtitle, required this.selected, required this.onTap});
  final Widget leading;
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.textStrong.copyWith(fontSize: 15)),
                if (subtitle != null) Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: LoclType.meta.copyWith(fontSize: 12)),
              ]),
            ),
            Icon(selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                color: selected ? LoclColors.pink : LoclColors.line),
          ]),
        ),
      );
}

class _Picked extends StatelessWidget {
  const _Picked({required this.label, this.person, this.icon, required this.onRemove});
  final String label;
  final LoclPerson? person;
  final IconData? icon;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 3, 4, 3),
          decoration: BoxDecoration(color: LoclColors.blush, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (person != null) personAvatarOf(person!, size: 24) else Icon(icon, size: 18, color: LoclColors.pink),
            const SizedBox(width: 6),
            Text(label, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700)),
            GestureDetector(onTap: onRemove, child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.close_rounded, size: 14))),
          ]),
        ),
      );
}

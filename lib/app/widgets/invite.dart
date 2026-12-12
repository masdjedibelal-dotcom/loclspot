import 'package:flutter/material.dart';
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
  List<LoclPerson>? _people;
  final _picked = <String>{};
  String _when = 'Jetzt';
  bool _busy = false;

  static const _whens = ['Jetzt', 'In 1 Std', 'Heute Abend', 'Morgen', 'Offen'];

  @override
  void initState() {
    super.initState();
    context.store.api.followingPeople().then((p) {
      if (mounted) setState(() => _people = p);
    }).catchError((_) {
      if (mounted) setState(() => _people = []);
    });
  }

  @override
  void dispose() {
    _text.dispose();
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

  Future<void> _send() async {
    if (_picked.isEmpty) return;
    setState(() => _busy = true);
    final at = _at();
    final body = '${_text.text.trim()}\n⟦spot:${widget.spot.id}|${at?.toUtc().toIso8601String() ?? ''}⟧';
    final api = context.store.api;
    try {
      for (final id in _picked) {
        await api.sendDm(id, body);
      }
      if (!mounted) return;
      Navigator.pop(context);
      showLoclSnack(context, _picked.length == 1 ? 'Einladung geschickt.' : '${_picked.length} Einladungen geschickt.');
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showLoclSnack(context, 'Das hat nicht geklappt.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Mit Freunden hingehen', style: LoclType.heading),
          Text('Schick ${widget.spot.name} als Einladung.', style: LoclType.meta),
          const SizedBox(height: 14),
          Text('Wen?', style: LoclType.textStrong),
          const SizedBox(height: 8),
          SizedBox(
            height: 86,
            child: people == null
                ? const Center(child: CircularProgressIndicator(color: LoclColors.pink))
                : people.isEmpty
                    ? Text('Du folgst noch niemandem. Finde Freunde über dein Profil.', style: LoclType.meta)
                    : ListView(scrollDirection: Axis.horizontal, children: [
                        for (final p in people)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: GestureDetector(
                              onTap: () => setState(() => _picked.contains(p.id) ? _picked.remove(p.id) : _picked.add(p.id)),
                              child: Column(children: [
                                Stack(children: [
                                  personAvatarOf(p, size: 52, ring: _picked.contains(p.id)),
                                  if (_picked.contains(p.id))
                                    const Positioned(right: 0, bottom: 0, child: CircleAvatar(radius: 9, backgroundColor: LoclColors.pink, child: Icon(Icons.check, size: 12, color: Colors.white))),
                                ]),
                                const SizedBox(height: 4),
                                Text(p.firstName, style: LoclType.meta.copyWith(color: LoclColors.ink, fontWeight: FontWeight.w700)),
                              ]),
                            ),
                          ),
                      ]),
          ),
          const SizedBox(height: 10),
          Text('Wann?', style: LoclType.textStrong),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final w in _whens) LoclChip(label: w, height: 34, selected: _when == w, onTap: () => setState(() => _when = w)),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _text, maxLength: 140, decoration: loclInput('Nachricht', hint: 'z. B. Lust auf ein Bier? Ich bin um 7 da.')),
          const SizedBox(height: 6),
          LoclButton(
            label: _picked.isEmpty ? 'Wähl jemanden aus' : 'Einladung schicken',
            expand: true,
            onPressed: _busy || _picked.isEmpty ? null : _send,
          ),
        ]),
      ),
    );
  }
}

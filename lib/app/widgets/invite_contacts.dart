import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/app_config.dart';
import '../../design/locl_design.dart';
import '../data/locl_store.dart';
import 'common.dart';

/// Belal 14.12.: Freunde aus den Kontakten einladen. Mehrere auswählen, dann
/// bekommt jede Person eine eigene SMS (keine Gruppe, niemand sieht die
/// anderen). Kontakte bleiben auf dem iPhone, nichts geht an den Server.
/// [fallback] = normaler Teilen-Dialog, wenn Kontakte nicht erlaubt sind.
Future<void> inviteFromContacts(BuildContext context, {required Future<void> Function() fallback}) async {
  List<Contact> all;
  try {
    final st = await FlutterContacts.permissions.request(PermissionType.read);
    if (st != PermissionStatus.granted && st != PermissionStatus.limited) {
      await fallback();
      return;
    }
    all = await FlutterContacts.getAll(properties: {ContactProperty.name, ContactProperty.phone});
  } catch (_) {
    await fallback();
    return;
  }
  final people = [
    for (final c in all)
      if (c.phones.isNotEmpty && (c.displayName ?? '').trim().isNotEmpty) (name: c.displayName!.trim(), phone: c.phones.first.number),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  if (!context.mounted) return;
  final store = context.store;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: LoclColors.white,
    builder: (_) => _ContactsSheet(people: people, username: store.me?.username, fallback: fallback),
  );
}

typedef _Person = ({String name, String phone});

class _ContactsSheet extends StatefulWidget {
  const _ContactsSheet({required this.people, required this.username, required this.fallback});
  final List<_Person> people;
  final String? username;
  final Future<void> Function() fallback;
  @override
  State<_ContactsSheet> createState() => _ContactsSheetState();
}

class _ContactsSheetState extends State<_ContactsSheet> {
  final _picked = <_Person>[];
  final _q = TextEditingController();
  List<_Person>? _queue; // nach "Einladen": wer noch eine SMS bekommt
  int _sent = 0;
  String? _code;

  @override
  void initState() {
    super.initState();
    context.store.api.myInviteCode().then((c) {
      if (mounted) setState(() => _code = c);
    });
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  String get _link {
    final u = widget.username;
    if (u == null || u.isEmpty) return '${AppConfig.legalBaseUrl}/app';
    return '${AppConfig.legalBaseUrl}/@$u${_code != null ? '?i=$_code' : ''}';
  }

  String _text(_Person p) {
    final first = p.name.split(' ').first;
    return 'Hey $first, komm zu dale! Da sehen wir, wo was los ist und wo wir gerade so sind, und machen spontan was zusammen aus: $_link';
  }

  Future<void> _sms(_Person p) async {
    final number = p.phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('sms:$number&body=${Uri.encodeComponent(_text(p))}');
    await launchUrl(uri);
    if (mounted) setState(() => _sent++);
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height * 0.85;
    final queue = _queue;
    if (queue != null) {
      final done = _sent >= queue.length;
      final next = done ? null : queue[_sent];
      return SizedBox(
        height: 280,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(done ? 'Alle eingeladen.' : 'Weiter: ${next!.name}', style: LoclType.heading),
            const SizedBox(height: 6),
            Text(done ? '${queue.length} Einladungen sind raus.' : '${_sent + 1} von ${queue.length} · jede Person bekommt eine eigene SMS',
                style: LoclType.meta.copyWith(fontSize: 14)),
            const Spacer(),
            LoclButton(
              label: done ? 'Fertig' : 'SMS an ${next!.name.split(' ').first} öffnen',
              expand: true,
              onPressed: done ? () => Navigator.pop(context) : () => _sms(next!),
            ),
          ]),
        ),
      );
    }
    final q = _q.text.trim().toLowerCase();
    final list = q.isEmpty ? widget.people : widget.people.where((p) => p.name.toLowerCase().contains(q)).toList();
    return SizedBox(
      height: h,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Row(children: [
            Expanded(child: Text('Freunde einladen', style: LoclType.heading)),
            TextButton(
              onPressed: () async {
                Navigator.pop(context);
                await widget.fallback();
              },
              child: Text('Link teilen', style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.grey)),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _q,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Kontakt suchen',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: LoclColors.cream,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: widget.people.isEmpty
              ? const EmptyCenter('Keine Kontakte mit Telefonnummer')
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final p = list[i];
                    final on = _picked.contains(p);
                    return CheckboxListTile(
                      value: on,
                      activeColor: LoclColors.pink,
                      onChanged: (_) => setState(() => on ? _picked.remove(p) : _picked.add(p)),
                      title: Text(p.name, style: LoclType.textStrong),
                      subtitle: Text(p.phone, style: LoclType.meta),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: LoclButton(
              label: _picked.isEmpty ? 'Kontakte auswählen' : '${_picked.length} einladen',
              expand: true,
              onPressed: _picked.isEmpty ? null : () => setState(() => _queue = List.of(_picked)),
            ),
          ),
        ),
      ]),
    );
  }
}

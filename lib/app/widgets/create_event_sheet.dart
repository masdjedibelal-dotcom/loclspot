import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import 'auth_gate.dart';
import 'common.dart';

/// Event an einem Spot planen: Titel, Tag, Uhrzeit, optional Gruppe.
Future<void> showCreateEventSheet(BuildContext context, LoclSpot spot, {LoclGroup? group}) async {
  if (!await ensureSignedIn(context, reason: 'Melde dich an, um eine Aktivität zu starten.')) return;
  if (!context.mounted) return;
  final store = context.store;
  final event = await showModalBottomSheet<LoclEvent>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => StoreScope(store: store, child: _CreateEvent(spot: spot, group: group)),
  );
  if (event != null && context.mounted) {
    showLoclSnack(context, '„${event.title}“ steht. Du bist dabei.');
    LoclRoutes.event(context, event);
  }
}

class _CreateEvent extends StatefulWidget {
  const _CreateEvent({required this.spot, this.group});
  final LoclSpot spot;
  final LoclGroup? group;

  @override
  State<_CreateEvent> createState() => _CreateEventState();
}

class _CreateEventState extends State<_CreateEvent> {
  final _title = TextEditingController();
  final _about = TextEditingController();
  late DateTime _day;
  TimeOfDay _time = const TimeOfDay(hour: 19, minute: 0);
  String? _groupId;
  bool _open = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _day = DateTime(now.year, now.month, now.day);
    _groupId = widget.group?.id;
  }

  @override
  void dispose() {
    _title.dispose();
    _about.dispose();
    super.dispose();
  }

  DateTime get _start => DateTime(_day.year, _day.month, _day.day, _time.hour, _time.minute);

  Future<void> _save() async {
    if (_title.text.trim().length < 2) {
      showLoclSnack(context, 'Gib dem Event einen Namen.');
      return;
    }
    setState(() => _busy = true);
    try {
      final e = await context.store.createEvent(
        spot: widget.spot, title: _title.text, start: _start, description: _about.text, groupId: _groupId, isPublic: _groupId != null || _open,
      );
      if (mounted) Navigator.of(context).pop(e);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Event konnte nicht angelegt werden.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    const days = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Event starten', style: LoclType.heading),
          const SizedBox(height: 4),
          Text('bei ${widget.spot.name}', style: LoclType.meta.copyWith(fontSize: 14)),
          const SizedBox(height: 14),
          TextField(controller: _title, maxLength: 80, decoration: loclInput('Was ist geplant?', hint: 'z. B. Feierabend-Drinks')),
          const SizedBox(height: 10),
          TextField(controller: _about, maxLength: 1000, maxLines: 6, minLines: 3, keyboardType: TextInputType.multiline, decoration: loclInput('Beschreibung (optional)')),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: LoclButton(
                label: '${days[_day.weekday - 1]}, ${_day.day}.${_day.month}.', icon: Icons.calendar_today_rounded,
                variant: LoclButtonVariant.soft, height: 48,
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context, initialDate: _day, firstDate: DateTime.now().subtract(const Duration(days: 1)),
                    lastDate: DateTime.now().add(const Duration(days: 365)), locale: const Locale('de'),
                  );
                  if (d != null) setState(() => _day = d);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LoclButton(
                label: '${_time.hour}:${_time.minute.toString().padLeft(2, '0')} Uhr', icon: Icons.schedule_rounded,
                variant: LoclButtonVariant.soft, height: 48,
                onPressed: () async {
                  final t = await showTimePicker(context: context, initialTime: _time);
                  if (t != null) setState(() => _time = t);
                },
              ),
            ),
          ]),
          const SizedBox(height: 14),
          Text('WER SIEHT ES?', style: LoclType.label),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            LoclChip(label: 'Offen für alle', selected: _groupId == null && _open, onTap: () => setState(() { _groupId = null; _open = true; })),
            LoclChip(label: 'Nur Freunde', selected: _groupId == null && !_open, onTap: () => setState(() { _groupId = null; _open = false; })),
          ]),
          if (store.myGroups.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('FÜR EINE GRUPPE?', style: LoclType.label),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              LoclChip(label: 'Keine Gruppe', selected: _groupId == null, onTap: () => setState(() => _groupId = null)),
              for (final g in store.myGroups)
                LoclChip(label: g.name, selected: _groupId == g.id, onTap: () => setState(() => _groupId = g.id)),
            ]),
          ],
          const SizedBox(height: 18),
          LoclButton(label: _busy ? 'Wird angelegt …' : 'Event starten', expand: true, onPressed: _busy ? null : _save),
        ]),
      ),
    );
  }
}

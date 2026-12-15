import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../design/locl_design.dart';

/// Was bei "Wann?" gewählt ist. Belal 15.12.: keine Uhrzeit mehr still
/// vorbelegen ("Morgen" wurde zu "morgen 18:00"). Erst den Tag, dann bewusst
/// die Uhrzeit. Am Anfang ist nichts gewählt.
enum WhenKind { unset, now, open, event, day }

@immutable
class WhenValue {
  const WhenValue._(this.kind, {this.day, this.minutes, this.eventAt});

  /// Noch nichts gewählt.
  static const unset = WhenValue._(WhenKind.unset);
  static const now = WhenValue._(WhenKind.now);

  /// Bewusst "Zeit offen".
  static const open = WhenValue._(WhenKind.open);
  const WhenValue.event(DateTime at) : this._(WhenKind.event, eventAt: at);
  WhenValue.day(DateTime d, {int? minutes}) : this._(WhenKind.day, day: DateTime(d.year, d.month, d.day), minutes: minutes);

  final WhenKind kind;
  final DateTime? day;

  /// Minuten seit Mitternacht, null = Uhrzeit noch nicht gewählt.
  final int? minutes;
  final DateTime? eventAt;

  bool get needsDay => kind == WhenKind.unset;
  bool get needsTime => kind == WhenKind.day && minutes == null;
  bool get complete => !needsDay && !needsTime;

  WhenValue withMinutes(int m) => WhenValue.day(day!, minutes: m);

  /// Der Zeitpunkt, null = offen (oder noch unvollständig).
  DateTime? at(DateTime now) => switch (kind) {
        WhenKind.now => now,
        WhenKind.event => eventAt,
        WhenKind.day when minutes != null => day!.add(Duration(minutes: minutes!)),
        _ => null,
      };
}

String _two(int n) => n.toString().padLeft(2, '0');
String hmText(int minutes) => '${_two(minutes ~/ 60)}:${_two(minutes % 60)}';
const _wd = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

/// Tag-Chips (Jetzt, Heute, Morgen, die nächsten Wochentage, Offen) und,
/// sobald ein Tag gewählt ist, eine Zeile mit Uhrzeiten zum Antippen.
class WhenPicker extends StatefulWidget {
  const WhenPicker({super.key, required this.value, required this.onChanged, this.eventAt, this.now});
  final WhenValue value;
  final ValueChanged<WhenValue> onChanged;

  /// Gibt es ein Event, steht "Zum Event" vorne.
  final DateTime? eventAt;

  /// Nur für Tests.
  final DateTime? now;

  @override
  State<WhenPicker> createState() => _WhenPickerState();
}

class _WhenPickerState extends State<WhenPicker> {
  final _times = ScrollController();
  static const _slotW = 76.0, _gap = 8.0;

  DateTime get _now => widget.now ?? DateTime.now();
  DateTime get _today => DateTime(_now.year, _now.month, _now.day);

  /// Halbstündlich 6:00 bis 23:30, heute nur, was noch mindestens 15 Min. hin ist.
  List<int> _slots(DateTime day) {
    final isToday = day == _today;
    final earliest = _now.hour * 60 + _now.minute + 15;
    return [
      for (var m = 6 * 60; m <= 23 * 60 + 30; m += 30)
        if (!isToday || m >= earliest) m,
    ];
  }

  @override
  void didUpdateWidget(WhenPicker old) {
    super.didUpdateWidget(old);
    if (widget.value.day != old.value.day && widget.value.kind == WhenKind.day) _scrollToStart();
  }

  @override
  void initState() {
    super.initState();
    if (widget.value.kind == WhenKind.day) _scrollToStart();
  }

  /// Zeile so hinschieben, dass der Abend (18:00) bzw. die gewählte Zeit
  /// sichtbar ist. Nur Position, nichts wird gewählt.
  void _scrollToStart() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final v = widget.value;
      if (!_times.hasClients || v.day == null) return;
      final slots = _slots(v.day!);
      final target = v.minutes ?? 18 * 60;
      var i = slots.indexWhere((m) => m >= target);
      if (i < 0) i = 0;
      final off = ((i - 1).clamp(0, 999) * (_slotW + _gap)).toDouble();
      _times.jumpTo(off.clamp(0, _times.position.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _times.dispose();
    super.dispose();
  }

  Future<void> _otherTime() async {
    final v = widget.value;
    var picked = v.minutes ?? 18 * 60;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: LoclColors.white,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Um wie viel Uhr?', style: LoclType.heading),
            SizedBox(
              height: 180,
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.time,
                use24hFormat: true,
                minuteInterval: 5,
                initialDateTime: DateTime(2000, 1, 1, picked ~/ 60, (picked % 60) ~/ 5 * 5),
                onDateTimeChanged: (d) => picked = d.hour * 60 + d.minute,
              ),
            ),
            const SizedBox(height: 8),
            LoclButton(label: 'Übernehmen', expand: true, onPressed: () => Navigator.pop(c, true)),
          ]),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final d = v.day!;
    // Heute schon vorbei? Dann ist morgen gemeint.
    final at = d.add(Duration(minutes: picked));
    final day = d == _today && at.isBefore(_now) ? d.add(const Duration(days: 1)) : d;
    widget.onChanged(WhenValue.day(day, minutes: picked));
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) =>
      Padding(padding: const EdgeInsets.only(right: 8), child: LoclChip(label: label, height: 34, selected: selected, onTap: onTap));

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    final today = _today;
    // Nach 23:15 gibt es heute keine Uhrzeit mehr: dann "Heute" weglassen.
    final todayOk = _slots(today).isNotEmpty;
    final days = [
      if (todayOk) (today, 'Heute'),
      (today.add(const Duration(days: 1)), 'Morgen'),
      for (var i = 2; i <= 6; i++)
        () {
          final d = today.add(Duration(days: i));
          return (d, '${_wd[d.weekday - 1]} ${d.day}.');
        }(),
    ];
    final pickedDay = v.kind == WhenKind.day ? v.day : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(children: [
          if (widget.eventAt != null) _chip('Zum Event', v.kind == WhenKind.event, () => widget.onChanged(WhenValue.event(widget.eventAt!))),
          _chip('Jetzt', v.kind == WhenKind.now, () => widget.onChanged(WhenValue.now)),
          for (final (d, label) in days)
            _chip(label, pickedDay == d, () {
              if (pickedDay == d) return;
              // Gleiche Uhrzeit behalten, wenn sie am neuen Tag geht.
              final m = v.minutes;
              widget.onChanged(WhenValue.day(d, minutes: m != null && _slots(d).contains(m) ? m : null));
            }),
          _chip('Offen', v.kind == WhenKind.open, () => widget.onChanged(WhenValue.open)),
        ]),
      ),
      if (pickedDay != null) ...[
        const SizedBox(height: 14),
        Text('Um wie viel Uhr?', style: LoclType.textStrong.copyWith(fontSize: 14, color: v.needsTime ? LoclColors.pink : LoclColors.ink)),
        const SizedBox(height: 8),
        SizedBox(
          height: 34,
          child: () {
            final slots = _slots(pickedDay);
            final custom = v.minutes != null && !slots.contains(v.minutes);
            return ListView.separated(
              controller: _times,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: slots.length + 1,
              separatorBuilder: (_, __) => const SizedBox(width: _gap),
              itemBuilder: (_, i) {
                if (i == slots.length) {
                  return LoclChip(label: custom ? hmText(v.minutes!) : 'Andere …', height: 34, selected: custom, onTap: _otherTime);
                }
                final m = slots[i];
                return SizedBox(
                  width: _slotW,
                  child: LoclChip(label: hmText(m), height: 34, selected: v.minutes == m, onTap: () => widget.onChanged(v.withMinutes(m))),
                );
              },
            );
          }(),
        ),
      ],
    ]);
  }
}

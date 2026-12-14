import 'dart:async';
import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import 'common.dart';

/// Regeln wie in der Datenbank: 3–20 Zeichen, a–z 0–9 . _, kein Punkt am Rand.
final usernamePattern = RegExp(r'^[a-z0-9_][a-z0-9_.]{1,18}[a-z0-9_]$');

String usernameReason(String code) => switch (code) {
      'invalid' => '3–20 Zeichen: a–z, 0–9, Punkt und Unterstrich, kein Punkt am Anfang oder Ende.',
      'reserved' => 'Dieser Name ist reserviert.',
      'blocked' => 'Dieser Name geht leider nicht.',
      'taken' => 'Schon vergeben.',
      'held' => 'Dieser Name war gerade noch vergeben und ist 14 Tage gesperrt.',
      'wait' => 'Du kannst deinen Nutzernamen nur alle 30 Tage ändern.',
      _ => 'Das hat nicht geklappt. Versuch es gleich nochmal.',
    };

/// Übersetzt einen Fehler aus der Datenbank (username_taken usw.) in Text.
String usernameErrorText(Object e) {
  final m = RegExp(r'username_(\w+)').firstMatch('$e');
  if (m != null) return usernameReason(m.group(1)!);
  if ('$e'.contains('duplicate') || '$e'.contains('23505')) return usernameReason('taken');
  return usernameReason('');
}

/// Vorschläge aus dem Namen, wenn der Wunschname weg ist.
List<String> usernameIdeas(String base, String name) {
  String clean(String s) => s
      .toLowerCase()
      .replaceAll('ä', 'ae').replaceAll('ö', 'oe').replaceAll('ü', 'ue').replaceAll('ß', 'ss')
      .replaceAll(RegExp(r'[^a-z0-9_.]'), '');
  final parts = name.trim().split(RegExp(r'\s+')).map(clean).where((p) => p.isNotEmpty).toList();
  final b = clean(base).isNotEmpty ? clean(base) : (parts.isNotEmpty ? parts.first : 'dale');
  final y = DateTime.now().year % 100;
  final ideas = <String>{
    if (parts.length > 1) '${parts.first}.${parts.last}',
    if (parts.length > 1) '${parts.first}_${parts.last[0]}',
    '$b.muc',
    '${b}_$y',
    '$b${(DateTime.now().millisecond % 90) + 10}',
  };
  return [for (final i in ideas) if (usernamePattern.hasMatch(i) && i != base) i].take(3).toList();
}

/// Eingabefeld mit Live-Prüfung ("@name ist frei") und Vorschlägen.
class UsernameField extends StatefulWidget {
  const UsernameField({super.key, required this.controller, required this.check, this.name = '', this.current, this.onStatus});
  final TextEditingController controller;
  final Future<String> Function(String) check;
  final String name;
  /// Der eigene, schon gespeicherte Name (gilt als frei).
  final String? current;
  final ValueChanged<bool>? onStatus;

  @override
  State<UsernameField> createState() => _UsernameFieldState();
}

class _UsernameFieldState extends State<UsernameField> {
  Timer? _t;
  String? _status; // null = prüft/leer, 'ok', oder Grund
  bool _busy = false;
  List<String> _ideas = [];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    if (widget.controller.text.isNotEmpty) _changed();
  }

  @override
  void dispose() {
    _t?.cancel();
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final n = widget.controller.text.trim().toLowerCase().replaceAll('@', '');
    _t?.cancel();
    if (n.isEmpty) {
      _set(null, []);
      return;
    }
    if (n == widget.current) {
      _set('ok', []);
      return;
    }
    if (!usernamePattern.hasMatch(n)) {
      _set('invalid', []);
      return;
    }
    setState(() => _busy = true);
    _t = Timer(const Duration(milliseconds: 400), () async {
      String r;
      try {
        r = await widget.check(n);
      } catch (_) {
        r = 'ok'; // offline: beim Speichern prüft die Datenbank
      }
      if (!mounted || widget.controller.text.trim().toLowerCase().replaceAll('@', '') != n) return;
      var ideas = <String>[];
      if (r == 'taken' || r == 'held') {
        for (final i in usernameIdeas(n, widget.name)) {
          if (await widget.check(i).catchError((_) => 'x') == 'ok') ideas.add(i);
        }
      }
      if (mounted) _set(r, ideas);
    });
  }

  void _set(String? s, List<String> ideas) {
    setState(() {
      _status = s;
      _ideas = ideas;
      _busy = false;
    });
    widget.onStatus?.call(s == 'ok');
  }

  @override
  Widget build(BuildContext context) {
    final ok = _status == 'ok';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        controller: widget.controller,
        maxLength: 20,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.none,
        decoration: loclInput('Nutzername').copyWith(
          prefixText: '@',
          suffixIcon: _busy
              ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
              : _status == null
                  ? null
                  : Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: ok ? const Color(0xFF30A46C) : const Color(0xFFE5484D)),
        ),
      ),
      if (_status != null && !_busy)
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 4),
          child: Text(ok ? '@${widget.controller.text.trim().toLowerCase()} ist frei' : usernameReason(_status!),
              style: LoclType.meta.copyWith(color: ok ? const Color(0xFF30A46C) : const Color(0xFFE5484D))),
        ),
      if (_ideas.isNotEmpty)
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final i in _ideas)
            LoclChip(label: '@$i', height: 32, onTap: () {
              widget.controller.text = i;
              widget.controller.selection = TextSelection.collapsed(offset: i.length);
            }),
        ]),
    ]);
  }
}

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/locl_store.dart';
import '../widgets/common.dart';

/// Einmal nach der Anmeldung: Geburtsdatum. dale ist ab 18.
/// Das Datum ist privat, niemand sonst sieht es, und es lässt sich nicht nachträglich ändern.
class AgeScreen extends StatefulWidget {
  const AgeScreen({super.key});
  @override
  State<AgeScreen> createState() => _AgeScreenState();
}

class _AgeScreenState extends State<AgeScreen> {
  DateTime? _date;
  bool _saving = false;

  Future<void> _save() async {
    if (_date == null || _saving) return;
    setState(() => _saving = true);
    try {
      await context.store.setBirthdate(_date!);
    } catch (_) {
      if (mounted) showLoclSnack(context, 'Das hat nicht geklappt. Versuch es gleich noch mal.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    if (store.age == AgeStatus.minor) return const _TooYoung();
    final now = DateTime.now();
    return Scaffold(
      backgroundColor: LoclColors.cream,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [DaleGlyph(size: 30), SizedBox(width: 6), DaleWordmark(size: 22)]),
            const SizedBox(height: 24),
            Text('Wann hast du Geburtstag?', style: LoclType.title),
            const SizedBox(height: 10),
            Text('dale ist ab 18, weil sich hier Menschen vor Ort treffen. Dein Geburtsdatum sieht niemand, '
                'und du kannst es später nicht ändern.',
                style: LoclType.text.copyWith(color: LoclColors.grey)),
            const SizedBox(height: 12),
            Expanded(
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.date,
                initialDateTime: DateTime(now.year - 25, 1, 1),
                minimumDate: DateTime(1920, 1, 1),
                maximumDate: now,
                dateOrder: DatePickerDateOrder.dmy,
                onDateTimeChanged: (d) => setState(() => _date = d),
              ),
            ),
            LoclButton(
              label: _saving ? 'Moment …' : 'Weiter',
              expand: true,
              onPressed: _date == null || _saving ? null : _save,
            ),
            Center(
              child: TextButton(
                onPressed: () => store.signOut(),
                child: Text('Abmelden', style: LoclType.textStrong.copyWith(color: LoclColors.ink)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _TooYoung extends StatelessWidget {
  const _TooYoung();
  @override
  Widget build(BuildContext context) {
    final store = context.store;
    return Scaffold(
      backgroundColor: LoclColors.cream,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Spacer(),
            Text('dale ist erst ab 18', style: LoclType.title),
            const SizedBox(height: 10),
            Text('Bei dale treffen sich Menschen vor Ort, deshalb ist die App erst ab 18 Jahren. '
                'Du kannst dein Konto hier löschen.',
                style: LoclType.text.copyWith(color: LoclColors.grey)),
            const Spacer(),
            LoclButton(
              label: 'Konto löschen',
              expand: true,
              onPressed: () async {
                try {
                  await store.deleteAccount();
                } catch (_) {
                  if (context.mounted) showLoclSnack(context, 'Das hat nicht geklappt.');
                }
              },
            ),
            Center(
              child: TextButton(
                onPressed: () => store.signOut(),
                child: Text('Abmelden', style: LoclType.textStrong.copyWith(color: LoclColors.ink)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../widgets/common.dart';
import '../widgets/username_field.dart';

/// Pflichtschritt nach dem Login: Name und Nutzername wählen.
class UsernameScreen extends StatefulWidget {
  const UsernameScreen({super.key});
  @override
  State<UsernameScreen> createState() => _UsernameScreenState();
}

class _UsernameScreenState extends State<UsernameScreen> {
  late final _name = TextEditingController(text: context.store.me?.name ?? '');
  final _user = TextEditingController();
  bool _ok = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Vorschlag aus dem Namen vorbelegen.
      final ideas = usernameIdeas('', _name.text);
      if (_user.text.isEmpty && ideas.isNotEmpty) _user.text = ideas.first;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _user.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_ok || _name.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      await context.store.updateProfile(displayName: _name.text.trim(), username: _user.text.trim().toLowerCase().replaceAll('@', ''));
    } catch (e) {
      if (mounted) showLoclSnack(context, usernameErrorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: LoclColors.white,
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(24, 40, 24, 24), children: [
            Text('Wie sollen dich\nFreunde finden?', style: LoclType.title.copyWith(fontSize: 30, height: 1.1)),
            const SizedBox(height: 10),
            Text('Dein Nutzername ist dein Name bei dale. Du kannst ihn später alle 30 Tage ändern.', style: LoclType.text.copyWith(color: LoclColors.grey)),
            const SizedBox(height: 26),
            TextField(controller: _name, maxLength: 50, textCapitalization: TextCapitalization.words, decoration: loclInput('Name'), onChanged: (_) => setState(() {})),
            const SizedBox(height: 6),
            UsernameField(controller: _user, check: context.store.api.usernameCheck, name: _name.text, onStatus: (ok) => setState(() => _ok = ok)),
            const SizedBox(height: 24),
            LoclButton(label: _saving ? 'Speichert …' : 'Weiter', expand: true, onPressed: _ok && !_saving && _name.text.trim().isNotEmpty ? _save : null),
          ]),
        ),
      );
}

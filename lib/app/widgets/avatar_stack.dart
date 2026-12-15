import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import 'cards.dart';
import 'common.dart';

/// Wer dabei ist: die ersten Profilbilder überlappend, dahinter angedeutete
/// Kreise und "+N". Bei 400 Leuten: 5 Bilder und "+395".
class AvatarStack extends StatelessWidget {
  const AvatarStack({super.key, required this.people, int? total, this.size = 28, this.max = 5, this.onTap, this.suffix, this.textColor})
      : total = total ?? people.length;
  final List<LoclPerson> people;
  final int total;
  final double size;
  final int max;
  final VoidCallback? onTap;
  /// Text hinter der Zahl, z. B. "dabei".
  final String? suffix;
  /// Textfarbe für Zahl/Suffix (z. B. dunkel auf farbiger Karte).
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final shown = people.take(max).toList();
    final rest = total - shown.length;
    final step = size * 0.66;
    final ghosts = rest > 0 ? (rest >= 3 ? 3 : rest) : 0;
    final width = shown.isEmpty ? 0.0 : size + step * (shown.length - 1) + ghosts * size * 0.42;
    final body = Row(mainAxisSize: MainAxisSize.min, children: [
      if (shown.isNotEmpty)
        SizedBox(
          width: width,
          height: size,
          child: Stack(clipBehavior: Clip.none, children: [
            // Angedeutete weitere Personen: abgeschattete Kreise hinter dem Stapel.
            for (var g = ghosts - 1; g >= 0; g--)
              Positioned(
                left: step * (shown.length - 1) + (g + 1) * size * 0.42,
                child: Container(
                  width: size, height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: LoclColors.white, width: 2),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft, end: Alignment.bottomRight,
                      colors: [LoclColors.ink.withValues(alpha: 0.16 - g * 0.04), LoclColors.ink.withValues(alpha: 0.06)],
                    ),
                  ),
                ),
              ),
            for (var i = shown.length - 1; i >= 0; i--)
              Positioned(
                left: step * i,
                child: Container(
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: LoclColors.white, width: 2)),
                  child: personAvatarOf(shown[i], size: size - 4),
                ),
              ),
          ]),
        ),
      if (rest > 0 || suffix != null) ...[
        const SizedBox(width: 6),
        Text(
          [if (rest > 0) '+$rest', if (suffix != null) suffix!].join(' '),
          style: LoclType.meta.copyWith(color: textColor ?? LoclColors.ink, fontWeight: FontWeight.w600),
        ),
      ],
    ]);
    if (onTap == null) return body;
    return Semantics(button: true, label: '$total Personen ansehen', child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: body));
  }
}

/// Alle Teilnehmer als scrollbare Liste mit Suche.
/// [more]: lädt die nächste Seite ab offset (15.12.: lange Listen nicht auf einmal).
Future<void> showPeopleSheet(BuildContext context,
        {required String title, required List<LoclPerson> people, Future<List<LoclPerson>> Function(int offset)? more, int pageSize = 50}) =>
    showGlassSheet(context, builder: (_) => _PeopleSheet(title: title, people: people, more: more, pageSize: pageSize));

class _PeopleSheet extends StatefulWidget {
  const _PeopleSheet({required this.title, required this.people, this.more, this.pageSize = 50});
  final String title;
  final List<LoclPerson> people;
  final Future<List<LoclPerson>> Function(int offset)? more;
  final int pageSize;
  @override
  State<_PeopleSheet> createState() => _PeopleSheetState();
}

class _PeopleSheetState extends State<_PeopleSheet> {
  String _q = '';
  late List<LoclPerson> _people = [...widget.people];
  late bool _hasMore = widget.more != null && widget.people.length >= widget.pageSize;
  bool _busy = false;

  void _maybeMore(int i, int shown) {
    if (!_hasMore || _busy || i < shown - 5) return;
    _busy = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final page = await widget.more!(_people.length);
        if (!mounted) return;
        final have = {for (final p in _people) p.id};
        setState(() {
          _people = [..._people, for (final p in page) if (!have.contains(p.id)) p];
          _hasMore = page.length >= widget.pageSize;
        });
      } catch (_) {
      } finally {
        _busy = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final q = _q.toLowerCase();
    final list = [
      for (final p in _people)
        if (q.isEmpty || p.name.toLowerCase().contains(q) || (p.username ?? '').toLowerCase().contains(q)) p
    ]..sort((a, b) => (store.isFollowing(b.id) ? 1 : 0) - (store.isFollowing(a.id) ? 1 : 0));
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.7,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.title, style: LoclType.pageTitle),
          const SizedBox(height: 10),
          if (_people.length > 8)
            TextField(
              onChanged: (v) => setState(() => _q = v.trim()),
              decoration: loclInput('Suchen').copyWith(prefixIcon: const Icon(Icons.search_rounded)),
            ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (_, i) {
                if (q.isEmpty) _maybeMore(i, list.length);
                final p = list[i];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: personAvatarOf(p, size: 42),
                  title: Text(p.id == store.userId ? '${p.name} (du)' : p.name, style: LoclType.textStrong),
                  subtitle: store.isFollowing(p.id) ? Text('Folgst du', style: LoclType.meta) : null,
                  onTap: () {
                    Navigator.pop(context);
                    LoclRoutes.person(context, p);
                  },
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

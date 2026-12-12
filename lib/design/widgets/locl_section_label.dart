import 'package:flutter/widgets.dart';
import '../locl_type.dart';

/// Abschnittstitel: überall derselbe Stil (schwarz, Satzschreibung).
class LoclSectionLabel extends StatelessWidget {
  const LoclSectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(text, style: LoclType.heading.copyWith(fontSize: 19)));
}

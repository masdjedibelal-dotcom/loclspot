import 'package:flutter/widgets.dart';
import '../locl_type.dart';

/// Kleine Überschrift in Pink, z. B. „VON FREUNDEN EMPFOHLEN“.
class LoclSectionLabel extends StatelessWidget {
  const LoclSectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(text.toUpperCase(), style: LoclType.label));
}

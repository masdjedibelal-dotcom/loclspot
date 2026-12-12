import 'package:flutter/material.dart';
import '../../design/locl_design.dart';
import 'common.dart';

/// Kleines Eingabe-Sheet mit einem oder zwei Feldern.
Future<(String, String)?> showTextPrompt(
  BuildContext context, {
  required String title,
  required String label,
  String? hint,
  String? secondLabel,
  String initial = '',
  String secondInitial = '',
  String action = 'Speichern',
  int maxLength = 60,
}) {
  final a = TextEditingController(text: initial);
  final b = TextEditingController(text: secondInitial);
  return showModalBottomSheet<(String, String)>(
    context: context,
    isScrollControlled: true,
    backgroundColor: LoclColors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.viewInsetsOf(ctx).bottom + 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: LoclType.heading),
        const SizedBox(height: 14),
        TextField(controller: a, autofocus: true, maxLength: maxLength, decoration: loclInput(label, hint: hint)),
        if (secondLabel != null) ...[
          const SizedBox(height: 10),
          TextField(controller: b, maxLength: 200, maxLines: 6, minLines: 3, keyboardType: TextInputType.multiline, decoration: loclInput(secondLabel)),
        ],
        const SizedBox(height: 16),
        LoclButton(
          label: action,
          expand: true,
          onPressed: () {
            if (a.text.trim().isEmpty) return;
            Navigator.pop(ctx, (a.text.trim(), b.text.trim()));
          },
        ),
      ]),
    ),
  );
}

import 'package:flutter/widgets.dart';
import 'locl_colors.dart';

/// Schriften: Bricolage Grotesque (Titel), Plus Jakarta Sans (Text).
/// Beide liegen als Assets in assets/fonts (SIL Open Font License).
///
/// Hierarchie (fett nur, wo es Ordnung schafft):
/// - Seitentitel in der Kopfzeile: [pageTitle] 18 / w700
/// - Große Titel auf Fotos: [title] / [hero] w800
/// - Abschnittstitel im Inhalt: [heading] 20–24 / w800
/// - Kartentitel: [card] 17–18 / w700
/// - Listeneintrag, Namen: [textStrong] 15 / w600
/// - Fließtext: [text] 15–16 / w400
/// - Metadaten (Zeit, Distanz): [meta] 12–13 / w500, grau
/// - Knöpfe: [button] 16 / w700
/// - Menüeinträge: [menu] 16 / w400
class LoclType {
  LoclType._();

  static const display = 'BricolageGrotesque';
  static const body = 'PlusJakartaSans';

  static TextStyle get hero => TextStyle(
      fontFamily: display, fontSize: 44, fontWeight: FontWeight.w800,
      height: 1.0, letterSpacing: -1.3, color: LoclColors.ink);
  static TextStyle get title => TextStyle(
      fontFamily: display, fontSize: 34, fontWeight: FontWeight.w800,
      height: 1.0, letterSpacing: -1.0, color: LoclColors.ink);
  static TextStyle get heading => TextStyle(
      fontFamily: display, fontSize: 24, fontWeight: FontWeight.w800,
      height: 1.1, letterSpacing: -0.5, color: LoclColors.ink);
  static TextStyle get pageTitle => TextStyle(
      fontFamily: display, fontSize: 18, fontWeight: FontWeight.w700,
      height: 1.1, letterSpacing: -0.2, color: LoclColors.ink);
  static TextStyle get card => TextStyle(
      fontFamily: display, fontSize: 18, fontWeight: FontWeight.w700,
      height: 1.1, color: LoclColors.ink);
  static TextStyle get text => TextStyle(
      fontFamily: body, fontSize: 16, fontWeight: FontWeight.w400,
      height: 1.45, color: LoclColors.ink);
  static TextStyle get textStrong => TextStyle(
      fontFamily: body, fontSize: 15, fontWeight: FontWeight.w600,
      color: LoclColors.ink);
  static TextStyle get menu => TextStyle(
      fontFamily: body, fontSize: 16, fontWeight: FontWeight.w400,
      color: LoclColors.ink);
  static TextStyle get meta => TextStyle(
      fontFamily: body, fontSize: 12, fontWeight: FontWeight.w500,
      color: LoclColors.grey);
  static TextStyle get label => TextStyle(
      fontFamily: body, fontSize: 13, fontWeight: FontWeight.w800,
      letterSpacing: 0.5, color: LoclColors.pink);
  static const button = TextStyle(
      fontFamily: body, fontSize: 16, fontWeight: FontWeight.w700);
}

import 'package:flutter/widgets.dart';

/// Offizielles mehrfarbiges Google-„G“ (Branding-Vorgabe für Sign-in-Knöpfe),
/// aus den Original-SVG-Pfaden (viewBox 48×48) gezeichnet.
class GoogleG extends StatelessWidget {
  const GoogleG({super.key, this.size = 20});
  final double size;
  @override
  Widget build(BuildContext context) =>
      SizedBox.square(dimension: size, child: CustomPaint(painter: _GPainter()));
}

class _GPainter extends CustomPainter {
  static const _parts = [
    (0xFFEA4335, 'M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z'),
    (0xFF4285F4, 'M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z'),
    (0xFFFBBC05, 'M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z'),
    (0xFF34A853, 'M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z'),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48, size.height / 48);
    for (final (color, d) in _parts) {
      canvas.drawPath(_parse(d), Paint()..color = Color(color)..isAntiAlias = true);
    }
  }

  /// Kleiner Parser für M/L/H/V/C/S/Z (absolut und relativ).
  static Path _parse(String d) {
    final path = Path();
    final tokens = RegExp(r'[MLHVCSZmlhvcsz]|-?(?:\d+\.?\d*|\.\d+)').allMatches(d).map((m) => m.group(0)!).toList();
    var i = 0, x = 0.0, y = 0.0, cx = 0.0, cy = 0.0, startX = 0.0, startY = 0.0;
    var cmd = 'M';
    double n() => double.parse(tokens[i++]);
    bool isNum() => i < tokens.length && !RegExp(r'^[A-Za-z]$').hasMatch(tokens[i]);
    while (i < tokens.length) {
      if (!isNum()) cmd = tokens[i++];
      final rel = cmd == cmd.toLowerCase();
      final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
      switch (cmd.toUpperCase()) {
        case 'M':
          x = ox + n(); y = oy + n(); path.moveTo(x, y); startX = x; startY = y; cx = x; cy = y;
          cmd = rel ? 'l' : 'L';
        case 'L':
          x = ox + n(); y = oy + n(); path.lineTo(x, y); cx = x; cy = y;
        case 'H':
          x = (rel ? x : 0.0) + n(); path.lineTo(x, y); cx = x; cy = y;
        case 'V':
          y = (rel ? y : 0.0) + n(); path.lineTo(x, y); cx = x; cy = y;
        case 'C':
          final x1 = ox + n(), y1 = oy + n(), x2 = ox + n(), y2 = oy + n();
          x = ox + n(); y = oy + n(); path.cubicTo(x1, y1, x2, y2, x, y); cx = x2; cy = y2;
        case 'S':
          final x1 = 2 * x - cx, y1 = 2 * y - cy, x2 = ox + n(), y2 = oy + n();
          x = ox + n(); y = oy + n(); path.cubicTo(x1, y1, x2, y2, x, y); cx = x2; cy = y2;
        case 'Z':
          path.close(); x = startX; y = startY; cx = x; cy = y;
      }
    }
    return path;
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import '../../config/app_config.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';

/// Karte mit Spots. Nutzt Google Maps, wenn ein Key gesetzt ist,
/// sonst eine gezeichnete Stadtkarte (Demo, Tests, fehlender Key).
class SpotMap extends StatelessWidget {
  const SpotMap({super.key, required this.spots, required this.onSpotTap, this.center, this.live = const {}, this.heat = const {}, this.padding = const EdgeInsets.only(top: 130, bottom: 300)});
  final List<LoclSpot> spots;
  final ValueChanged<LoclSpot> onSpotTap;
  final (double, double)? center;
  final Set<String> live;
  /// Aktivität pro Spot (Check-ins + Momente), zeichnet die Heatmap.
  final Map<String, int> heat;
  final EdgeInsets padding;

  static bool get _useGoogle {
    if (AppConfig.googleMapsApiKey.isEmpty) return false;
    try {
      if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    } catch (_) {}
    return Platform.isIOS || Platform.isAndroid;
  }

  @override
  Widget build(BuildContext context) {
    final located = spots.where((s) => s.lat != null && s.lng != null).toList();
    if (_useGoogle && located.isNotEmpty) {
      return gm.GoogleMap(
        initialCameraPosition: gm.CameraPosition(
          target: center != null ? gm.LatLng(center!.$1, center!.$2) : gm.LatLng(located.first.lat!, located.first.lng!),
          zoom: 14.5,
        ),
        myLocationEnabled: true,
        myLocationButtonEnabled: false,
        zoomControlsEnabled: false,
        padding: padding,
        circles: {
          for (final s in located)
            if ((heat[s.id] ?? 0) > 0) ...[
              gm.Circle(
                circleId: gm.CircleId('h2_${s.id}'),
                center: gm.LatLng(s.lat!, s.lng!),
                radius: 60.0 + 35.0 * (heat[s.id]!.clamp(1, 8)),
                fillColor: LoclColors.pink.withValues(alpha: 0.10),
                strokeWidth: 0,
              ),
              gm.Circle(
                circleId: gm.CircleId('h1_${s.id}'),
                center: gm.LatLng(s.lat!, s.lng!),
                radius: 30.0 + 12.0 * (heat[s.id]!.clamp(1, 8)),
                fillColor: LoclColors.pink.withValues(alpha: 0.18 + 0.03 * heat[s.id]!.clamp(1, 8)),
                strokeWidth: 0,
              ),
            ],
        },
        markers: {
          for (final s in located)
            gm.Marker(
              markerId: gm.MarkerId(s.id),
              position: gm.LatLng(s.lat!, s.lng!),
              icon: gm.BitmapDescriptor.defaultMarkerWithHue(live.contains(s.id) ? gm.BitmapDescriptor.hueRose : gm.BitmapDescriptor.hueViolet),
              infoWindow: gm.InfoWindow(title: s.name, snippet: s.meta, onTap: () => onSpotTap(s)),
            ),
        },
      );
    }
    return _DrawnMap(spots: located.isEmpty ? spots : located, onSpotTap: onSpotTap);
  }
}

class _DrawnMap extends StatelessWidget {
  const _DrawnMap({required this.spots, required this.onSpotTap});
  final List<LoclSpot> spots;
  final ValueChanged<LoclSpot> onSpotTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final h = c.maxHeight;
      final lats = spots.map((s) => s.lat).whereType<double>().toList();
      final lngs = spots.map((s) => s.lng).whereType<double>().toList();
      double nx(LoclSpot s, int i) {
        if (s.lng == null || lngs.length < 2) return 0.15 + (i * 0.23) % 0.7;
        final lo = lngs.reduce((a, b) => a < b ? a : b), hi = lngs.reduce((a, b) => a > b ? a : b);
        return hi == lo ? 0.5 : 0.12 + 0.76 * (s.lng! - lo) / (hi - lo);
      }
      double ny(LoclSpot s, int i) {
        if (s.lat == null || lats.length < 2) return 0.3 + (i * 0.17) % 0.4;
        final lo = lats.reduce((a, b) => a < b ? a : b), hi = lats.reduce((a, b) => a > b ? a : b);
        return hi == lo ? 0.5 : 0.25 + 0.4 * (1 - (s.lat! - lo) / (hi - lo));
      }

      return Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _MapPainter())),
        for (var i = 0; i < spots.length && i < 12; i++)
          Positioned(
            left: nx(spots[i], i) * w - 20,
            top: ny(spots[i], i) * h - 20,
            child: _Pin(spot: spots[i], highlight: i == 0, onTap: () => onSpotTap(spots[i])),
          ),
      ]);
    });
  }
}

class _Pin extends StatelessWidget {
  const _Pin({required this.spot, required this.highlight, required this.onTap});
  final LoclSpot spot;
  final bool highlight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: spot.name,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
                  width: highlight ? 46 : 26,
                  height: highlight ? 46 : 26,
                  decoration: BoxDecoration(
                    color: spot.mood.color,
                    shape: BoxShape.circle,
                    border: Border.all(color: LoclColors.white, width: 3),
                    boxShadow: const [BoxShadow(color: Color(0x40111111), blurRadius: 12, offset: Offset(0, 4))],
                  ),
                  child: highlight ? Icon(Icons.place_rounded, size: 20, color: spot.mood.onColor) : null,
                ),
          if (highlight) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: LoclColors.ink, borderRadius: BorderRadius.circular(999)),
              child: Text(spot.name, style: LoclType.meta.copyWith(color: LoclColors.white, fontWeight: FontWeight.w800)),
            ),
          ],
        ]),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFF4F0FF));
    final park = Paint()..color = const Color(0xFFCFF3E5);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * .64, h * .14, w * .3, h * .12), const Radius.circular(22)), park);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * .05, h * .5, w * .28, h * .1), const Radius.circular(22)), park);
    final river = Paint()
      ..color = const Color(0xFFBDE6FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 34
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(-20, h * .46)
      ..cubicTo(w * .23, h * .4, w * .44, h * .52, w * .67, h * .42)
      ..cubicTo(w * .85, h * .34, w * .95, h * .36, w + 20, h * .37);
    canvas.drawPath(path, river);
    final road = Paint()
      ..color = LoclColors.white
      ..strokeWidth = 12;
    canvas.drawLine(Offset(w * .18, 0), Offset(w * .3, h), road);
    canvas.drawLine(Offset(w * .64, 0), Offset(w * .54, h), road);
    canvas.drawLine(Offset(0, h * .2), Offset(w, h * .17), road);
    canvas.drawLine(Offset(0, h * .32), Offset(w, h * .35), road);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

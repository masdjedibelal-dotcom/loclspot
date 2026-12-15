import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../routes.dart';
import 'common.dart';
import 'spot_map.dart' show SpotMap, daleMapStyle;

/// Kartenausschnitt im Tagesplan (Belal 15.12., "wie bei Claude/ChatGPT"):
/// nummerierte Pins in Reihenfolge, verbunden mit einer Linie.
///
/// Wegen der Hänger bei Seitenwechseln (fluessig-analyse) bleibt hier keine
/// echte Google-Karte stehen: sie wird einmal unsichtbar für Gesten
/// gezeichnet, als Bild festgehalten und dann entfernt. Erst beim Antippen
/// öffnet sich die echte, bewegbare Karte. Kartenladen im Maps SDK kostet
/// nichts, es gibt keine Places-Abfrage.
class TripMapPreview extends StatefulWidget {
  const TripMapPreview({super.key, required this.spots, this.height = 170});

  /// Orte in Plan-Reihenfolge (nur mit Koordinaten).
  final List<LoclSpot> spots;
  final double height;

  @override
  State<TripMapPreview> createState() => _TripMapPreviewState();
}

class _TripMapPreviewState extends State<TripMapPreview> {
  // Gleicher Plan, gleiches Bild: nicht neu zeichnen beim Zurückkommen.
  static final Map<String, Uint8List> _cache = {};
  gm.GoogleMapController? _ctrl;
  Map<int, gm.BitmapDescriptor>? _icons;
  Timer? _shot;

  List<LoclSpot> get _located => [for (final s in widget.spots) if (s.lat != null && s.lng != null) s];
  String get _key => '${LoclTheme.dark.value}|${_located.map((s) => s.id).join(',')}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_icons == null) _loadIcons();
  }

  @override
  void didUpdateWidget(covariant TripMapPreview old) {
    super.didUpdateWidget(old);
    if (old.spots.map((s) => s.id).join(',') != widget.spots.map((s) => s.id).join(',')) {
      _ctrl = null;
      _shot?.cancel();
      _loadIcons();
    }
  }

  @override
  void dispose() {
    _shot?.cancel();
    super.dispose();
  }

  Future<void> _loadIcons() async {
    // Ohne Google (Tests, Web) wird gezeichnet, Pin-Bilder braucht es nicht.
    if (!SpotMap.useGoogle) return;
    final n = _located.length;
    final icons = await tripPinIcons(n, MediaQuery.maybeDevicePixelRatioOf(context) ?? 3);
    if (mounted) setState(() => _icons = icons);
  }

  void _onCreated(gm.GoogleMapController c) {
    _ctrl = c;
    final key = _key;
    // Kurz warten, bis Kacheln und Pins gezeichnet sind, dann festhalten.
    _shot = Timer(const Duration(milliseconds: 1400), () async {
      try {
        final bytes = await c.takeSnapshot();
        if (bytes != null && bytes.isNotEmpty && mounted && _ctrl == c) {
          if (_cache.length > 6) _cache.remove(_cache.keys.first);
          setState(() => _cache[key] = bytes);
        }
      } catch (_) {
        // Ohne Bild bleibt die (nicht bewegbare) Karte stehen.
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final spots = _located;
    if (spots.isEmpty) return const SizedBox.shrink();
    final snap = _cache[_key];
    Widget map;
    if (!SpotMap.useGoogle) {
      map = CustomPaint(painter: _DrawnTrip(spots), size: Size.infinite);
    } else if (snap != null) {
      map = Image.memory(snap, fit: BoxFit.cover, gaplessPlayback: true);
    } else if (_icons == null) {
      map = const SizedBox.expand();
    } else {
      map = LayoutBuilder(
        builder: (_, box) => IgnorePointer(
          child: tripGoogleMap(spots, _icons!, box.biggest, onCreated: _onCreated, live: false, padding: const EdgeInsets.only(bottom: 22)),
        ),
      );
    }
    return Semantics(
      button: true,
      label: 'Karte mit allen Stopps öffnen',
      child: Pressable(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TripMapScreen(spots: spots))),
        child: Container(
          height: widget.height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: LoclColors.card, borderRadius: BorderRadius.circular(22)),
          child: Stack(fit: StackFit.expand, children: [
            map,
            Positioned(
              right: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.open_in_full_rounded, size: 14, color: Color(0xFF111111)),
                  const SizedBox(width: 5),
                  Text('Karte', style: LoclType.meta.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: const Color(0xFF111111))),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Große, bewegbare Karte des Tagesplans. Pin antippen zeigt den Namen,
/// der Name öffnet den Spot.
class TripMapScreen extends StatefulWidget {
  const TripMapScreen({super.key, required this.spots});
  final List<LoclSpot> spots;

  @override
  State<TripMapScreen> createState() => _TripMapScreenState();
}

class _TripMapScreenState extends State<TripMapScreen> {
  Map<int, gm.BitmapDescriptor>? _icons;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_icons == null && SpotMap.useGoogle) {
      tripPinIcons(widget.spots.length, MediaQuery.devicePixelRatioOf(context)).then((i) {
        if (mounted) setState(() => _icons = i);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: LoclColors.cream,
        body: Stack(children: [
          Positioned.fill(
            child: !SpotMap.useGoogle
                ? CustomPaint(painter: _DrawnTrip(widget.spots))
                : _icons == null
                    ? const SizedBox()
                    : LayoutBuilder(
                        builder: (_, box) => tripGoogleMap(widget.spots, _icons!, box.biggest, live: true,
                            onSpotTap: (s) => LoclRoutes.spot(context, s), padding: MediaQuery.paddingOf(context)),
                      ),
          ),
          const SafeArea(child: Padding(padding: EdgeInsets.fromLTRB(20, 8, 20, 0), child: BackButtonRound())),
        ]),
      );
}

/// Google-Karte mit nummerierten Pins und Linie in Plan-Reihenfolge.
/// Der Ausschnitt wird aus der Kartengröße gerechnet (ohne
/// newLatLngBounds, das auf iOS teils mit falscher Größe rechnet).
Widget tripGoogleMap(
  List<LoclSpot> spots,
  Map<int, gm.BitmapDescriptor> icons,
  Size size, {
  required bool live,
  ValueChanged<gm.GoogleMapController>? onCreated,
  ValueChanged<LoclSpot>? onSpotTap,
  EdgeInsets padding = EdgeInsets.zero,
}) {
  final cam = _fit(spots, size, padding);
  return gm.GoogleMap(
    initialCameraPosition: cam,
    style: daleMapStyle,
    liteModeEnabled: !live,
    myLocationEnabled: false,
    myLocationButtonEnabled: false,
    zoomControlsEnabled: false,
    mapToolbarEnabled: false,
    buildingsEnabled: false,
    compassEnabled: false,
    rotateGesturesEnabled: live,
    scrollGesturesEnabled: live,
    zoomGesturesEnabled: live,
    tiltGesturesEnabled: false,
    padding: padding,
    onMapCreated: onCreated,
    polylines: {
      if (spots.length > 1)
        gm.Polyline(
          polylineId: const gm.PolylineId('weg'),
          points: [for (final s in spots) gm.LatLng(s.lat!, s.lng!)],
          color: LoclColors.pink.withValues(alpha: 0.8),
          width: 3,
          patterns: [gm.PatternItem.dash(12), gm.PatternItem.gap(8)],
        ),
    },
    markers: {
      for (var i = 0; i < spots.length; i++)
        gm.Marker(
          markerId: gm.MarkerId(spots[i].id),
          position: gm.LatLng(spots[i].lat!, spots[i].lng!),
          icon: icons[i + 1] ?? gm.BitmapDescriptor.defaultMarker,
          anchor: const Offset(0.5, 0.5),
          zIndexInt: i,
          infoWindow: live
              ? gm.InfoWindow(title: '${i + 1}. ${spots[i].name}', onTap: onSpotTap == null ? null : () => onSpotTap(spots[i]))
              : gm.InfoWindow.noText,
        ),
    },
  );
}

gm.CameraPosition _fit(List<LoclSpot> spots, Size size, EdgeInsets pad) {
  var s = 90.0, n = -90.0, w = 180.0, e = -180.0;
  for (final p in spots) {
    s = math.min(s, p.lat!);
    n = math.max(n, p.lat!);
    w = math.min(w, p.lng!);
    e = math.max(e, p.lng!);
  }
  double y(double lat) {
    final r = math.sin(lat.clamp(-85.0, 85.0) * math.pi / 180);
    return 0.5 - math.log((1 + r) / (1 - r)) / (4 * math.pi);
  }

  double lat(double yy) => 90 - 360 * math.atan(math.exp((yy - 0.5) * 2 * math.pi)) / math.pi;
  // Platz für die Pins (Radius ~16 pt) und etwas Rand.
  const margin = 34.0;
  final fitW = math.max(40.0, size.width - pad.horizontal - 2 * margin);
  final fitH = math.max(40.0, size.height - pad.vertical - 2 * margin);
  final dx = ((e - w) / 360).abs().clamp(1e-7, 1.0);
  final dy = (y(s) - y(n)).abs().clamp(1e-7, 1.0);
  final zoom = (math.log(math.min(fitW / dx, fitH / dy) / 256) / math.ln2).clamp(3.0, 16.0);
  return gm.CameraPosition(target: gm.LatLng(lat((y(s) + y(n)) / 2), (w + e) / 2), zoom: zoom.toDouble());
}

/// Runde Pins mit Nummer (1 in Pink wie der erste Stopp im Plan, Rest schwarz).
Future<Map<int, gm.BitmapDescriptor>> tripPinIcons(int n, double pr) async {
  final out = <int, gm.BitmapDescriptor>{};
  for (var i = 1; i <= n; i++) {
    out[i] = gm.BitmapDescriptor.bytes(await _pin(i, pr), imagePixelRatio: pr);
  }
  return out;
}

Future<Uint8List> _pin(int i, double pr) async {
  const r = 15.0;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec)..scale(pr);
  const center = Offset(r + 2, r + 2);
  c.drawCircle(center + const Offset(0, 1), r + 1, Paint()..color = const Color(0x33000000));
  c.drawCircle(center, r + 1.5, Paint()..color = Colors.white);
  c.drawCircle(center, r - 1, Paint()..color = i == 1 ? LoclColors.pink : const Color(0xFF111111));
  final tp = TextPainter(
    text: TextSpan(text: '$i', style: TextStyle(fontFamily: LoclType.body, fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  final side = ((r + 2) * 2 * pr).ceil();
  final img = await rec.endRecording().toImage(side, side);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// Ohne Google (Tests, Web): einfache gezeichnete Version.
class _DrawnTrip extends CustomPainter {
  _DrawnTrip(this.spots);
  final List<LoclSpot> spots;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = LoclColors.dark ? const Color(0xFF1B1B1D) : const Color(0xFFF1ECFF));
    final pts = [for (final s in spots) if (s.lat != null && s.lng != null) (s.lat!, s.lng!)];
    if (pts.isEmpty) return;
    final s = pts.map((p) => p.$1).reduce(math.min), n = pts.map((p) => p.$1).reduce(math.max);
    final w = pts.map((p) => p.$2).reduce(math.min), e = pts.map((p) => p.$2).reduce(math.max);
    // Unten mehr Rand: dort sitzt der "Karte"-Knopf.
    const m = 30.0, bottom = 58.0;
    Offset at((double, double) p) => Offset(
          m + (e - w == 0 ? 0.5 : (p.$2 - w) / (e - w)) * (size.width - 2 * m),
          m + (n - s == 0 ? 0.5 : (n - p.$1) / (n - s)) * (size.height - m - bottom),
        );
    final line = Paint()
      ..color = LoclColors.pink.withValues(alpha: 0.8)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < pts.length; i++) {
      canvas.drawLine(at(pts[i - 1]), at(pts[i]), line);
    }
    for (var i = 0; i < pts.length; i++) {
      final c = at(pts[i]);
      canvas.drawCircle(c, 16, Paint()..color = Colors.white);
      canvas.drawCircle(c, 14, Paint()..color = i == 0 ? LoclColors.pink : const Color(0xFF111111));
      final tp = TextPainter(
        text: TextSpan(text: '${i + 1}', style: TextStyle(fontFamily: LoclType.body, fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _DrawnTrip old) => old.spots != spots;
}

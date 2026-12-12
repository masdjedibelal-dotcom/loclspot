import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import '../../config/app_config.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';

/// Karte mit Spots. Nutzt Google Maps (eigener ruhiger Look), wenn ein Key
/// gesetzt ist, sonst eine gezeichnete Stadtkarte (Demo, Tests, fehlender Key).
/// Es werden nur die [maxPins] besten Spots im sichtbaren Ausschnitt gezeigt;
/// beim Verschieben meldet [onAreaChanged] die neue Mitte zum Nachladen.
class SpotMap extends StatefulWidget {
  const SpotMap({
    super.key, required this.spots, required this.onSpotTap, this.center, this.live = const {}, this.heat = const {},
    this.padding = const EdgeInsets.only(top: 130, bottom: 300), this.rank, this.maxPins = 20, this.onAreaChanged, this.onVisible, this.people = const {},
    this.searchButton = false,
  });
  /// Pins nur neu laden, wenn man nach dem Verschieben auf "In diesem Bereich suchen" tippt.
  final bool searchButton;
  /// Wer gerade an einem Spot ist (z. B. hat dort gepostet): Avatar-Pin statt Punkt.
  final Map<String, LoclPerson> people;
  final List<LoclSpot> spots;
  final ValueChanged<LoclSpot> onSpotTap;
  final (double, double)? center;
  final Set<String> live;
  /// Aktivität pro Spot (Check-ins + Momente), zeichnet die Heatmap.
  final Map<String, int> heat;
  final EdgeInsets padding;
  final double Function(LoclSpot)? rank;
  final int maxPins;
  final void Function(double lat, double lng)? onAreaChanged;
  final ValueChanged<List<LoclSpot>>? onVisible;

  static bool get useGoogle {
    if (AppConfig.googleMapsApiKey.isEmpty) return false;
    try {
      if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    } catch (_) {}
    return Platform.isIOS || Platform.isAndroid;
  }

  @override
  State<SpotMap> createState() => _SpotMapState();
}

const _mapStyle = '[{"elementType":"geometry","stylers":[{"color":"#f5f3f4"}]},'
    '{"elementType":"labels.icon","stylers":[{"visibility":"off"}]},'
    '{"elementType":"labels.text.fill","stylers":[{"color":"#6b6b6b"}]},'
    '{"elementType":"labels.text.stroke","stylers":[{"color":"#ffffff"}]},'
    '{"featureType":"poi","stylers":[{"visibility":"off"}]},'
    '{"featureType":"poi.park","elementType":"geometry","stylers":[{"visibility":"on"},{"color":"#dcebd9"}]},'
    '{"featureType":"road","elementType":"geometry","stylers":[{"color":"#ffffff"}]},'
    '{"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#f7e3ea"}]},'
    '{"featureType":"road.local","elementType":"labels","stylers":[{"visibility":"off"}]},'
    '{"featureType":"transit","stylers":[{"visibility":"off"}]},'
    '{"featureType":"water","elementType":"geometry","stylers":[{"color":"#d6e4ee"}]},'
    '{"featureType":"administrative.neighborhood","elementType":"labels.text.fill","stylers":[{"color":"#c8466e"}]}]';

class _SpotMapState extends State<SpotMap> {
  gm.GoogleMapController? _ctrl;
  gm.LatLngBounds? _bounds;
  final Map<String, gm.BitmapDescriptor> _icons = {};
  (double, double)? _lastCenter;
  final Map<String, gm.BitmapDescriptor> _avatars = {};
  final Set<String> _avatarAsked = {};
  Timer? _pulse;
  double _phase = 0;

  @override
  void initState() {
    super.initState();
    if (SpotMap.useGoogle) {
      _buildIcons();
      // Live-Orte pulsieren: Ring wächst und verblasst.
      _pulse = Timer.periodic(const Duration(milliseconds: 180), (_) {
        if (!mounted || widget.live.isEmpty) return;
        setState(() => _phase = (_phase + 0.12) % 1);
      });
    }
  }

  @override
  void dispose() {
    _pulse?.cancel();
    super.dispose();
  }

  void _ensureAvatars() {
    for (final p in widget.people.values) {
      if (_avatarAsked.add(p.id)) _avatarIcon(p).then((i) {
        if (!mounted) return;
        setState(() => _avatars[p.id] = i);
      });
    }
  }

  Future<ui.Image?> _load(String url) {
    final done = Completer<ui.Image?>();
    final stream = NetworkImage(url).resolve(ImageConfiguration.empty);
    late ImageStreamListener l;
    l = ImageStreamListener((info, _) {
      if (!done.isCompleted) done.complete(info.image);
      stream.removeListener(l);
    }, onError: (_, __) {
      if (!done.isCompleted) done.complete(null);
      stream.removeListener(l);
    });
    stream.addListener(l);
    return done.future.timeout(const Duration(seconds: 6), onTimeout: () => null);
  }

  Future<gm.BitmapDescriptor> _avatarIcon(LoclPerson p) async {
    const size = 120.0;
    final img = p.avatarUrl == null ? null : await _load(p.avatarUrl!);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    const c = Offset(size / 2, size / 2 - 6);
    canvas.drawCircle(c.translate(0, 4), 40, Paint()..color = const Color(0x40000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    canvas.drawCircle(c, 40, Paint()..color = LoclColors.pink);
    canvas.drawCircle(c, 35, Paint()..color = Colors.white);
    final r = Rect.fromCircle(center: c, radius: 31);
    if (img != null) {
      canvas.save();
      canvas.clipPath(Path()..addOval(r));
      final src = img.width < img.height
          ? Rect.fromLTWH(0, (img.height - img.width) / 2, img.width.toDouble(), img.width.toDouble())
          : Rect.fromLTWH((img.width - img.height) / 2, 0, img.height.toDouble(), img.height.toDouble());
      canvas.drawImageRect(img, src, r, Paint()..filterQuality = FilterQuality.medium);
      canvas.restore();
    } else {
      canvas.drawCircle(c, 31, Paint()..color = LoclColors.lilac);
      final tp = TextPainter(
        text: TextSpan(text: p.name.isEmpty ? '?' : p.name.characters.first.toUpperCase(),
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Color(0xFF111111))),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
    // kleine Spitze nach unten, wie bei einem Pin
    canvas.drawPath(
        Path()..moveTo(c.dx - 9, c.dy + 36)..lineTo(c.dx + 9, c.dy + 36)..lineTo(c.dx, c.dy + 50)..close(),
        Paint()..color = LoclColors.pink);
    final out = await rec.endRecording().toImage(size.toInt(), size.toInt());
    final bytes = await out.toByteData(format: ui.ImageByteFormat.png);
    return gm.BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), imagePixelRatio: 2.6);
  }

  Future<void> _buildIcons() async {
    for (final mood in LoclMood.values) {
      for (final live in [false, true]) {
        _icons['${mood.name}_$live'] = await _pinIcon(mood.color, live);
      }
    }
    if (mounted) setState(() {});
  }

  Future<gm.BitmapDescriptor> _pinIcon(Color c, bool live) async {
    const size = 96.0;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    const center = Offset(size / 2, size / 2);
    if (live) canvas.drawCircle(center, 44, Paint()..color = LoclColors.pink.withValues(alpha: 0.25));
    canvas.drawCircle(center.translate(0, 3), 26, Paint()..color = const Color(0x33000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    canvas.drawCircle(center, 26, Paint()..color = Colors.white);
    canvas.drawCircle(center, 20, Paint()..color = live ? LoclColors.pink : c);
    canvas.drawCircle(center, 7, Paint()..color = Colors.white);
    final img = await rec.endRecording().toImage(size.toInt(), size.toInt());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    return gm.BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), imagePixelRatio: 2.4);
  }

  gm.LatLngBounds? _pending;

  bool _movedAway(gm.LatLngBounds a, gm.LatLngBounds b) {
    final dLat = (a.northeast.latitude - a.southwest.latitude).abs();
    double mid(gm.LatLngBounds x, bool lat) => lat
        ? (x.northeast.latitude + x.southwest.latitude) / 2
        : (x.northeast.longitude + x.southwest.longitude) / 2;
    final shift = (mid(a, true) - mid(b, true)).abs() + (mid(a, false) - mid(b, false)).abs();
    final zoom = ((b.northeast.latitude - b.southwest.latitude).abs() / (dLat == 0 ? 1 : dLat) - 1).abs();
    return shift > dLat * 0.3 || zoom > 0.35;
  }

  void _searchHere() {
    final p = _pending;
    if (p == null) return;
    setState(() {
      _bounds = p;
      _pending = null;
    });
    final c = ((p.northeast.latitude + p.southwest.latitude) / 2, (p.northeast.longitude + p.southwest.longitude) / 2);
    _lastCenter = c;
    widget.onAreaChanged?.call(c.$1, c.$2);
    widget.onVisible?.call(_visible());
  }

  Future<void> _idle() async {
    final ctrl = _ctrl;
    if (ctrl == null) return;
    final b = await ctrl.getVisibleRegion();
    if (!mounted) return;
    if (widget.searchButton && _bounds != null) {
      // Erst auf Knopfdruck neu laden, damit die Pins beim Verschieben nicht springen.
      setState(() => _pending = _movedAway(_bounds!, b) ? b : null);
      return;
    }
    setState(() => _bounds = b);
    final c = ((b.northeast.latitude + b.southwest.latitude) / 2, (b.northeast.longitude + b.southwest.longitude) / 2);
    final last = _lastCenter;
    if (last == null || (last.$1 - c.$1).abs() + (last.$2 - c.$2).abs() > 0.006) {
      _lastCenter = c;
      widget.onAreaChanged?.call(c.$1, c.$2);
    }
    widget.onVisible?.call(_visible());
  }

  List<LoclSpot> _visible() {
    final located = widget.spots.where((s) => s.lat != null && s.lng != null);
    final b = _bounds;
    final inView = b == null ? located.toList() : located.where((s) => b.contains(gm.LatLng(s.lat!, s.lng!))).toList();
    final rank = widget.rank;
    if (rank != null) inView.sort((x, y) => rank(y).compareTo(rank(x)));
    return inView.take(widget.maxPins).toList();
  }

  @override
  Widget build(BuildContext context) {
    final located = widget.spots.where((s) => s.lat != null && s.lng != null).toList();
    if (!SpotMap.useGoogle || located.isEmpty) {
      return _DrawnMap(spots: located.isEmpty ? widget.spots : located, onSpotTap: widget.onSpotTap);
    }
    final shown = _visible();
    final center = widget.center;
    _ensureAvatars();
    final map = gm.GoogleMap(
      initialCameraPosition: gm.CameraPosition(
        target: center != null ? gm.LatLng(center.$1, center.$2) : gm.LatLng(located.first.lat!, located.first.lng!),
        zoom: 14.5,
      ),
      style: LoclTheme.dark.value ? null : _mapStyle,
      myLocationEnabled: true,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      buildingsEnabled: false,
      padding: widget.padding,
      onMapCreated: (c) {
        _ctrl = c;
        Future.delayed(const Duration(milliseconds: 400), _idle);
      },
      onCameraIdle: _idle,
      circles: {
        for (final s in shown)
          if (widget.live.contains(s.id))
            gm.Circle(
              circleId: gm.CircleId('p_${s.id}'),
              center: gm.LatLng(s.lat!, s.lng!),
              radius: 30.0 + 90.0 * _phase,
              fillColor: LoclColors.pink.withValues(alpha: 0.28 * (1 - _phase)),
              strokeColor: LoclColors.pink.withValues(alpha: 0.5 * (1 - _phase)),
              strokeWidth: 2,
            ),
        for (final s in shown)
          if ((widget.heat[s.id] ?? 0) > 0)
            gm.Circle(
              circleId: gm.CircleId('h_${s.id}'),
              center: gm.LatLng(s.lat!, s.lng!),
              radius: 50.0 + 30.0 * (widget.heat[s.id]!.clamp(1, 8)),
              fillColor: LoclColors.pink.withValues(alpha: 0.12),
              strokeWidth: 0,
            ),
      },
      markers: {
        for (final s in shown)
          gm.Marker(
            markerId: gm.MarkerId(s.id),
            position: gm.LatLng(s.lat!, s.lng!),
            icon: _avatars[widget.people[s.id]?.id] ??
                _icons['${s.mood.name}_${widget.live.contains(s.id)}'] ??
                gm.BitmapDescriptor.defaultMarkerWithHue(gm.BitmapDescriptor.hueRose),
            anchor: _avatars[widget.people[s.id]?.id] != null ? const Offset(0.5, 0.9) : const Offset(0.5, 0.5),
            zIndexInt: widget.people.containsKey(s.id) ? 2 : (widget.live.contains(s.id) ? 1 : 0),
            onTap: () => widget.onVisible?.call([s, ...shown.where((x) => x != s)]),
          ),
      },
    );
    if (!widget.searchButton) return map;
    return Stack(children: [
      Positioned.fill(child: map),
      Positioned(
        top: widget.padding.top + 4, left: 0, right: 0,
        child: Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: _pending == null
                ? const SizedBox.shrink()
                : Semantics(
                    button: true, label: 'In diesem Bereich suchen', excludeSemantics: true,
                    child: Pressable(
                      onTap: _searchHere,
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: LoclColors.ink, borderRadius: BorderRadius.circular(999),
                          boxShadow: const [BoxShadow(color: Color(0x33111111), blurRadius: 14, offset: Offset(0, 6))],
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.refresh_rounded, size: 18, color: LoclColors.pureWhite),
                          const SizedBox(width: 6),
                          Text('In diesem Bereich suchen', style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.pureWhite)),
                        ]),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    ]);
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

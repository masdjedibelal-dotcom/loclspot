import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'common.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import '../../config/app_config.dart';
import '../../design/locl_design.dart';
import '../data/models.dart';
import '../data/regions.dart';
import 'home_parts.dart';

/// Was ein Spot-Pin zeigt: Bild des letzten Moments, Freunde dort,
/// wie viel los ist (Puls) und ein Uhr-Badge für Events/Treffen.
class SpotPinData {
  const SpotPinData(
      {this.image,
      this.friends = const [],
      this.people = const [],
      this.count = 0,
      this.badge,
      this.badgeLive = false,
      this.title,
      this.moment = false,
      this.live,
      this.acts = 0,
      this.line,
      this.trending = false,
      this.moments = 0,
      this.joins = 0,
      this.dot = false,
      this.sub,
      this.tip = false});

  /// Zweite Zeile der Pille (Home, ausgewählter Pin: die Art, z. B.
  /// "Event · Täglich bis 23.12."). Mit ihr wird die Pille zweizeilig.
  final String? sub;

  /// Kein Platz für Pille/Kachel (Belal 15.12. nachts: Titel nie
  /// übereinander): nur der kleine runde Punkt, Name im Blatt.
  final bool dot;

  /// Dieselben Daten als kleiner Punkt.
  SpotPinData get asDot => SpotPinData(
      image: image, friends: friends, people: people, count: count, badge: badge, badgeLive: badgeLive, title: title,
      live: live, acts: acts, trending: trending, moments: moments, joins: joins, dot: true, tip: tip);

  /// Home (Belal 16.12.): ausgewählter Pin als Pille mit Titel und Art.
  SpotPinData labeled(String title, String kind) => SpotPinData(
      image: image, friends: friends, people: people, count: count, badge: badge, badgeLive: badgeLive, title: title,
      live: live, acts: acts, line: title, sub: kind, trending: trending, moments: moments, joins: joins, tip: tip);

  /// Wird gerade beliebter (LiveNow.trending): wärmerer, schnellerer Atem-Hof
  /// und ein Pfeil im Zähler.
  final bool trending;

  /// Momente heute und Zusagen zu Aktivitäten dort: steigt eine Zahl, gibt
  /// der Pin einen kurzen Neu-Ping mit Schild ("Neuer Moment").
  final int moments;
  final int joins;

  /// Richtig guter Ort ohne Aktivität/Freunde (Belal 13.12.: "Top-Läden
  /// fehlen auf der Karte"): bekommt eine Kachel mit "Beliebt".
  final bool tip;

  /// Offene Aktivitäten dort (schwarze Zahl am Pin).
  final int acts;

  /// Kurze Zeile am Pin: "Bouldern in 40 Min.", "Wird voll", "★ Kino 19:30".
  final String? line;

  /// Gleiche Regel wie im Feed (LiveNow.showsUp): dieser Spot hat gerade einen Grund.
  final bool? live;

  /// Bild stammt aus einem aktuellen Moment (nicht nur Titelbild).
  final bool moment;

  /// Ersetzt den Spot-Namen, z. B. durch den Titel eines laufenden Events.
  final String? title;
  final String? image;
  final List<LoclPerson> friends;

  /// Weitere Leute mit Momenten dort (für Avatare am Pin).
  final List<LoclPerson> people;
  final int count;
  final String? badge;
  final bool badgeLive;
  bool get notable => (live ?? moment || friends.isNotEmpty || people.isNotEmpty || count > 0 || badge != null || acts > 0) || tip;
  String get key => '$tip|${image ?? ''}|${friends.map((p) => p.id).join(',')}|${people.length}|$count|$acts|${line ?? ''}|${sub ?? ''}|$trending|$dot';

  /// Wie stark der Pin pulsiert: Freunde > Aktivitäten > Leute.
  int get pulse => (count + acts * 2 + friends.length * 3).clamp(0, 15);
}

/// Karte mit Spots. Nutzt Google Maps (eigener ruhiger Look), wenn ein Key
/// gesetzt ist, sonst eine gezeichnete Stadtkarte (Demo, Tests, fehlender Key).
/// Roter Faden: alles hängt am Spot. Ein Pin zeigt das Bild des letzten
/// Moments, pulsiert nach Andrang und trägt die Freunde, die dort sind.
/// Es werden nur die [maxPins] besten Spots im Ausschnitt gezeigt.
/// Aktivität ohne festen Ort: pulsierende Blase in ihrer Gegend (~1 km ungenau).
class MapBubble {
  const MapBubble({required this.id, required this.lat, required this.lng, required this.label, this.onTap});
  final String id;
  final double lat;
  final double lng;
  final String label;
  final VoidCallback? onTap;
}

class SpotMap extends StatefulWidget {
  const SpotMap({
    super.key,
    required this.spots,
    required this.onSpotTap,
    this.center,
    this.pins = const {},
    this.heat = const {},
    this.showHeat = true,
    this.padding = const EdgeInsets.only(top: 130, bottom: 300),
    this.rank,
    this.maxPins = 12,
    this.prefer = const [],
    this.showAll = false,
    this.onAreaChanged,
    this.onUserMoved,
    this.fit = true,
    this.onLoadArea,
    this.onVisible,
    this.searchButton = false,
    this.me,
    this.myPosition,
    this.focus,
    this.highlight,
    this.bubbles = const [],
    this.friends = const [],
    this.onFriendTap,
    this.onMissingImages,
    this.animate = true,
    this.rotate = false,
    this.preview = false,
    this.still,
    this.labels,
    this.iconFor,
  });

  /// Vorschau-Karte (Home, Profil), die man nicht bedient (Belal 15.12.,
  /// Paket 1): Sobald sie still steht, zeigt sie ein Standbild von sich und
  /// die echte Google-Karte wird nicht mehr gezeichnet. Eine echte Karte
  /// (native Ansicht) machte jeden Seitenwechsel und das Scrollen zäh.
  /// Ändert sich etwas (Pins, Auswahl), wacht sie kurz auf.
  final bool preview;

  /// Ruhige Orte ohne Foto erscheinen nicht als Pin (Belal 13.12.: keine
  /// Reihe gleicher Besteck-Symbole). Die Karte meldet sie, damit ihr
  /// Titelbild geladen wird; danach erscheinen sie als runder Foto-Punkt.
  final ValueChanged<List<LoclSpot>>? onMissingImages;

  /// Solange true, zeigt die Karte ihr Standbild statt der echten Karte,
  /// sofern es aktuell ist. Für Blätter, die über der Karte gezogen werden:
  /// über einem Bild läuft das flüssig, über der nativen Karte nicht.
  final ValueListenable<bool>? still;

  /// Puls-Animation (Timer). Im Kartenausschnitt im Feed aus: sonst baut die
  /// Karte beim Scrollen alle 160 ms neu und das Scrollen ruckelt.
  final bool animate;

  /// Ruhige und beliebte Orte wechseln alle paar Sekunden durch (Belal
  /// 13.12.: "im Umkreis wechselnd anzeigen"). Belebte Pins bleiben stehen.
  final bool rotate;
  final List<MapBubble> bubbles;

  /// Freunde, die ihren Standort freiwillig teilen (ungefähr, ~1 km).
  final List<FriendLocation> friends;
  final ValueChanged<LoclPerson>? onFriendTap;

  /// Pins nur neu laden, wenn man nach dem Verschieben auf "In diesem Bereich suchen" tippt.
  final bool searchButton;
  final Map<String, SpotPinData> pins;
  final List<LoclSpot> spots;
  final ValueChanged<LoclSpot> onSpotTap;
  final (double, double)? center;

  /// Aktivität pro Spot (Check-ins + Momente), zeichnet die Heatmap.
  final Map<String, int> heat;

  /// Leucht-Flecken zeigen (Belal 14.12.: auf der Mini-Karte im Home aus).
  final bool showHeat;
  final EdgeInsets padding;
  final double Function(LoclSpot)? rank;
  final int maxPins;

  /// Diese Orte kommen zuerst (z. B. die aus der Mini-Karte im Feed), damit
  /// die große Karte sie weiter zeigt und nur mehr dazukommt (Belal 13.12.).
  final List<String> prefer;

  /// Alle Orte zeigen und den Ausschnitt so wählen, dass alle drauf sind
  /// (Profil "Wo ich war").
  final bool showAll;
  final void Function(double lat, double lng)? onAreaChanged;

  /// Der Nutzer hat die Karte selbst verschoben oder gezoomt (nicht die
  /// Karte sich selbst, z. B. beim Einpassen auf [prefer]). Home stellt dann
  /// das Blatt auf die Orte des neuen Ausschnitts um.
  final VoidCallback? onUserMoved;

  /// Ausschnitt automatisch auf [prefer] einpassen, wenn sich die Orte
  /// ändern. Aus, sobald der Nutzer die Karte selbst bewegt hat: sonst fährt
  /// die Karte auf die Liste, die Liste folgt der Karte, und so weiter
  /// (Build 83: Home sprang ohne Berührung jede Sekunde hin und her).
  final bool fit;

  /// "Hier schauen" (Belal 14.12.): lädt die Orte im sichtbaren Ausschnitt
  /// (Süd, West, Nord, Ost). Bis das fertig ist, bleiben die alten Pins
  /// stehen; dann kommen alle neuen zusammen mit kurzem Einblenden.
  final Future<void> Function(double south, double west, double north, double east)? onLoadArea;
  final ValueChanged<List<LoclSpot>>? onVisible;

  /// Eigener Avatar statt des blauen Punkts.
  final LoclPerson? me;
  final (double, double)? myPosition;

  /// Spot, zu dem die Karte schwenken soll (z. B. aus den Wischkarten).
  final String? focus;

  /// Hervorgehobener Pin (Karte unten im Karussell), ohne Kamera zu bewegen.
  final String? highlight;
  String? get _hl => highlight ?? focus;

  /// Home (Belal 16.12. nachts, Build 107: "nur ein Pin, Karte zu leer"):
  /// Ist das gesetzt, steht jeder Ort aus dem Blatt als kleiner Punkt mit
  /// leisem Atem-Hof auf der Karte. Nur der ausgewählte Ort ([highlight])
  /// wird groß, als Pille mit Titel und Art (id -> (Art, Titel)).
  final Map<String, (String, String)>? labels;
  bool get compact => labels != null;

  /// Eigenes Symbol je Ort (Home: Event-Art statt Ort-Art), sonst [spotIcon].
  final IconData? Function(LoclSpot)? iconFor;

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

// dale-Look: hell, ruhig, Hauptstraßen in Beere-hell, Viertel-Namen in Beere,
// keine POI-Symbole und keine Nebenstraßen-Namen (damit die Pins wirken).
// Gleiche Farben wie die gezeichnete dale-Karte (_MapPainter): Flieder-Grund,
// Mint-Parks, Himmel-Wasser, weiße Straßen, fast keine Beschriftung.
// So nah am gezeichneten Mock, wie Googles Styling erlaubt: keine
// Straßennamen, keine Gebäude/POIs/ÖPNV, Nebenstraßen fast unsichtbar,
// nur Hauptstraßen als weiße Linien, Parks mint, Wasser himmelblau,
// Viertelnamen dezent. Nicht änderbar: Google-Logo, Straßenbreiten je Zoom.
const _mapStyle = '[{"elementType":"geometry","stylers":[{"color":"#f1ecff"}]},'
    '{"elementType":"labels","stylers":[{"visibility":"off"}]},'
    '{"featureType":"administrative","elementType":"geometry","stylers":[{"visibility":"off"}]},'
    '{"featureType":"administrative.neighborhood","elementType":"labels.text","stylers":[{"visibility":"on"}]},'
    '{"featureType":"administrative.neighborhood","elementType":"labels.text.fill","stylers":[{"color":"#a99fd0"}]},'
    '{"featureType":"administrative.neighborhood","elementType":"labels.text.stroke","stylers":[{"visibility":"on"},{"color":"#f1ecff"},{"weight":3}]},'
    '{"featureType":"landscape","elementType":"geometry","stylers":[{"color":"#f1ecff"}]},'
    '{"featureType":"landscape.man_made","elementType":"geometry","stylers":[{"color":"#f1ecff"}]},'
    '{"featureType":"landscape.man_made","elementType":"geometry.stroke","stylers":[{"visibility":"off"}]},'
    '{"featureType":"poi","stylers":[{"visibility":"off"}]},'
    '{"featureType":"poi.park","elementType":"geometry","stylers":[{"visibility":"on"},{"color":"#c9f0df"}]},'
    '{"featureType":"road","elementType":"geometry.stroke","stylers":[{"visibility":"off"}]},'
    '{"featureType":"road.local","elementType":"geometry.fill","stylers":[{"color":"#e9e2fb"},{"weight":0.6}]},'
    '{"featureType":"road.arterial","elementType":"geometry.fill","stylers":[{"color":"#ffffff"},{"weight":1.2}]},'
    '{"featureType":"road.highway","elementType":"geometry.fill","stylers":[{"color":"#ffffff"},{"weight":1.6}]},'
    '{"featureType":"road.highway.controlled_access","elementType":"geometry.fill","stylers":[{"color":"#ffffff"},{"weight":1.8}]},'
    '{"featureType":"transit","stylers":[{"visibility":"off"}]},'
    '{"featureType":"water","elementType":"geometry","stylers":[{"color":"#b8e2fb"}]}]';

// Gleiche Regeln wie hell (keine Straßennamen, POIs, ÖPNV; nur Viertel),
// nur dunkle Farben. Vorher zeigte die dunkle Karte Straßennamen (Simulator-Test 14.12.).
/// Der dale-Kartenstil (hell oder dunkel) für andere Karten, z. B. die
/// Tagesplan-Karte.
String get daleMapStyle => LoclTheme.dark.value ? _darkStyle : _mapStyle;

const _darkStyle = '[{"elementType":"geometry","stylers":[{"color":"#1b1b1d"}]},'
    '{"elementType":"labels","stylers":[{"visibility":"off"}]},'
    '{"featureType":"administrative","elementType":"geometry","stylers":[{"visibility":"off"}]},'
    '{"featureType":"administrative.neighborhood","elementType":"labels.text","stylers":[{"visibility":"on"}]},'
    '{"featureType":"administrative.neighborhood","elementType":"labels.text.fill","stylers":[{"color":"#6e6a80"}]},'
    '{"featureType":"administrative.neighborhood","elementType":"labels.text.stroke","stylers":[{"visibility":"on"},{"color":"#1b1b1d"},{"weight":3}]},'
    '{"featureType":"landscape.man_made","elementType":"geometry.stroke","stylers":[{"visibility":"off"}]},'
    '{"featureType":"poi","stylers":[{"visibility":"off"}]},'
    '{"featureType":"poi.park","elementType":"geometry","stylers":[{"visibility":"on"},{"color":"#1f2a22"}]},'
    '{"featureType":"road","elementType":"geometry.stroke","stylers":[{"visibility":"off"}]},'
    '{"featureType":"road.local","elementType":"geometry.fill","stylers":[{"color":"#242428"},{"weight":0.6}]},'
    '{"featureType":"road.arterial","elementType":"geometry.fill","stylers":[{"color":"#2b2b2f"},{"weight":1.2}]},'
    '{"featureType":"road.highway","elementType":"geometry.fill","stylers":[{"color":"#34343a"},{"weight":1.6}]},'
    '{"featureType":"transit","stylers":[{"visibility":"off"}]},'
    '{"featureType":"water","elementType":"geometry","stylers":[{"color":"#16222c"}]}]';

class _SpotMapState extends State<SpotMap> with SingleTickerProviderStateMixin {
  gm.GoogleMapController? _ctrl;

  /// Belal 15.12.: Ausschnitt liegt außerhalb des dale-Gebiets (München).
  /// Dann gibt es kein "Hier schauen", sondern einen Hinweis.
  bool _outside = false;

  void _backToRegion() {
    final r = Regions.preview;
    setState(() {
      _outside = false;
      _pending = null;
    });
    if (_ctrl != null) _selfMove(_ctrl!, gm.CameraUpdate.newLatLngZoom(gm.LatLng(r.lat, r.lng), 13.5), animate: true);
  }

  /// Mindestens so viele belebte Spots, bevor die Heatmap erscheint.
  static const minHeatSpots = 4;
  List<gm.WeightedLatLng>? _heatCache;
  final Map<String, (double, double, double)> _heatAcc = {};
  String _heatKey = '';

  /// Punkte für die Heatmap. Stabil: Werte werden pro Spot gemerkt und nur
  /// aktualisiert, nie durch Nachladen anderer Gebiete (Karussell, Wischen)
  /// verschoben. Jeder aktive Spot bekommt einen kleinen Kranz aus Punkten,
  /// so entsteht eine weiche Fläche statt einzelner Tupfen.
  List<gm.WeightedLatLng> _heatData(List<LoclSpot> located) {
    if (!widget.showHeat) return const [];
    for (final s in located) {
      final h = (widget.heat[s.id] ?? 0) + (widget.pins[s.id]?.count ?? 0) + (widget.pins[s.id]?.friends.length ?? 0) * 2;
      if (h > 0) _heatAcc[s.id] = (s.lat!, s.lng!, h.clamp(1, 12).toDouble());
    }
    final key = (_heatAcc.entries.map((e) => '${e.key}:${e.value.$3}').toList()..sort()).join(';');
    if (key != _heatKey || _heatCache == null) {
      _heatKey = key;
      final pts = <gm.WeightedLatLng>[];
      const ring = [(0.0005, 0.0), (-0.0005, 0.0), (0.0, 0.0007), (0.0, -0.0007)];
      for (final (la, ln, w) in _heatAcc.values) {
        pts.add(gm.WeightedLatLng(gm.LatLng(la, ln), weight: w));
        for (final (dy, dx) in ring) {
          pts.add(gm.WeightedLatLng(gm.LatLng(la + dy, ln + dx), weight: w * 0.35));
        }
      }
      // Erst ab genug Andrang zeigen: eine Heatmap mit zwei Tupfen wirkt
      // leer. Dann tragen Pins (Aktivitäten, Gruppen-/Listen-Spots) die Karte.
      _heatCache = _heatAcc.length >= minHeatSpots ? pts : const [];
    }
    return _heatCache!;
  }

  void _reapplyStyle(gm.GoogleMapController c) {
    final style = LoclTheme.dark.value ? _darkStyle : _mapStyle;
    for (final ms in [300, 1200, 3000]) {
      Future.delayed(Duration(milliseconds: ms), () {
        if (!mounted || _ctrl != c) return;
        // ignore: deprecated_member_use
        c.setMapStyle(style).catchError((_) {});
      });
    }
  }

  gm.LatLngBounds? _bounds;
  final Map<String, gm.BitmapDescriptor> _dots = {};
  final Map<String, gm.BitmapDescriptor> _pinIcons = {};
  final Set<String> _pinAsked = {};
  final Map<String, ui.Image?> _images = {};
  gm.BitmapDescriptor? _meIcon;
  String? _meKey;
  (double, double)? _lastCenter;
  Timer? _rotTimer;
  int _rot = 0;
  final Map<String, gm.BitmapDescriptor> _bubbleIcons = {};
  final Set<String> _bubbleAsked = {};
  final Map<String, gm.BitmapDescriptor> _friendIcons = {};
  final Set<String> _friendAsked = {};

  /// Neue Momente ploppen kurz auf: Spot -> bis wann der Pin größer pulsiert.
  final Map<String, (int, int, int)> _lastSnap = {};
  final Map<String, DateTime> _popUntil = {};

  /// Neu-Ping (Belal 15.12. abends): kurzes Schild über dem Pin, was gerade
  /// passiert ist ("Neuer Moment", "Jemand macht mit", "2 Leute neu da").
  final Map<String, String> _popText = {};
  final Map<String, gm.BitmapDescriptor> _popIcons = {};
  Timer? _popEnd;

  /// Puls-Ebene über der Karte (siehe initState) und die Kamera, nach der
  /// sie ihre Ringe ausrichtet.
  AnimationController? _glowAnim;
  final _cam = ValueNotifier<gm.CameraPosition?>(null);

  @override
  void initState() {
    super.initState();
    widget.still?.addListener(_stillChanged);
    if (SpotMap.useGoogle) GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    if (SpotMap.useGoogle) _buildDots();
    if (SpotMap.useGoogle && widget.rotate) {
      _rotTimer = Timer.periodic(const Duration(seconds: 7), (_) {
        // Nie mitten im Wischen umsortieren.
        if (mounted && !isCovered(context) && !_touching) setState(() => _rot++);
      });
    }
    if (SpotMap.useGoogle && widget.animate) {
      // Belal 17.12. (Puls "langsam und billig", Karte hängt): Der Puls lief
      // als Kreise der Google-Karte, alle 450 ms neu an die native Karte
      // geschickt (samt allen Pins). Jetzt malt Flutter ihn selbst in einer
      // Ebene über der Karte, mit 60 Bildern pro Sekunde auf der GPU. Die
      // native Karte bekommt dafür gar nichts mehr geschickt.
      _glowAnim = AnimationController(vsync: this, duration: const Duration(seconds: 36))..repeat();
    }
  }

  @override
  void didUpdateWidget(covariant SpotMap old) {
    super.didUpdateWidget(old);
    if (!identical(widget.still, old.still)) {
      old.still?.removeListener(_stillChanged);
      widget.still?.addListener(_stillChanged);
    }
    // Flüssig-Paket 2: Beim Blättern im Karussell ändert sich nur der
    // hervorgehobene Ort. Dann gilt die Pin-Auswahl weiter (nicht neu
    // filtern und sortieren), solange der neue Ort schon dabei ist.
    final vis = _visCache;
    if (vis != null &&
        identical(_visWidget, old) &&
        identical(widget.pins, old.pins) &&
        widget.maxPins == old.maxPins &&
        widget.showAll == old.showAll &&
        widget.rotate == old.rotate &&
        widget.padding == old.padding &&
        widget.myPosition == old.myPosition &&
        listEquals(widget.prefer, old.prefer) &&
        listEquals(widget.spots, old.spots) &&
        // Neuer ausgewählter Ort: nur weiter so, wenn alle Pins voll stehen
        // (keine Punkte). Sonst neu legen, damit er groß und vorne ist.
        (widget._hl == old._hl || (widget._hl != null && _asDot.isEmpty && vis.any((s) => s.id == widget._hl)))) {
      _visWidget = widget;
    }
    // Neue Karten im Home (z. B. nach dem Laden): Ausschnitt neu auf sie
    // passen, sonst blieb die Karte auf der alten Gegend stehen.
    final c = _ctrl;
    // Nur Vorschau-Karten (ohne "Hier schauen"): die große Karte gehört dem Nutzer.
    // Nicht einpassen: beim nächsten Einschalten auf jeden Fall neu einpassen.
    if (!widget.fit) _fitKey = '';
    // Mit Knopf nur, wenn die Seite Orte vorgibt (Home); die große Karte
    // ohne [prefer] gehört ganz dem Nutzer.
    // Home (compact): auch mit Auswahl neu einpassen, wenn sich die Orte im
    // Blatt ändern (Belal 17.12.: nur 2 von 10 Pins zu sehen, weil die Karte
    // nach dem ersten Wischen nie mehr auf das ganze Blatt passte).
    if (c != null && widget.fit && (widget.focus == null || widget.compact) && widget.prefer.isNotEmpty && _preferKey() != _fitKey) {
      _autoFit(c);
    }
    final f = widget.focus;
    if (f != null && f != old.focus) {
      final s = widget.spots.where((x) => x.id == f && x.lat != null).firstOrNull;
      // Belal 13.12. abends: die Karte fährt beim Wischen im Karussell mit.
      // Während der Nutzer selbst schiebt, nie die Kamera übernehmen.
      if (_userMoving) return;
      if (s != null) {
        // Kamerafahrt vom Karussell: Pins und Karussell bleiben dabei stehen,
        // sonst flackern beim schnellen Wischen kurz andere Pins auf.
        _frozenUntil = DateTime.now().add(const Duration(milliseconds: 1400));
        // Paket 1: erst fahren, wenn das Wischen zur Ruhe kommt. Sonst fuhr
        // die Karte bei jeder Karte los und das Karussell stockte.
        if (widget.preview) _awake = true;
        _scheduleShot();
        _camTimer?.cancel();
        _camTimer = Timer(const Duration(milliseconds: 260), () {
          if (!mounted || _userMoving || _ctrl == null) return;
          // Home: steht der Ort schon frei sichtbar da, bleibt die Karte, wie
          // sie ist. So bleiben alle Orte aus dem Blatt im Bild.
          if (widget.compact && _inFree(s)) return;
          _selfMove(_ctrl!, gm.CameraUpdate.newLatLng(gm.LatLng(s.lat!, s.lng!)), animate: true);
        });
      }
    }
  }

  Timer? _camTimer;
  Timer? _idleRetry;

  // ---------------------------------------------------------- Standbild
  // Paket 1 (15.12.): Eine Google-Karte ist auf dem iPhone eine native
  // Ansicht. Solange sie gezeichnet wird, muss jedes Bild mit iOS abgestimmt
  // werden; Seitenwechsel über ihr wurden dadurch übersprungen. Deshalb:
  // - Vorschau-Karten zeigen, sobald sie still stehen, ein Standbild.
  // - Jede Karte zeigt während Seitenwechseln und unter Blättern ihr
  //   Standbild. Die echte Karte bleibt erhalten (kein Neuladen), wird aber
  //   nicht gezeichnet (Offstage).
  //
  // Flüssig-Paket 2 (Belal 15.12.: hängt noch beim Wechsel zur Karte und
  // zwischen Orten): Ein Standbild ist teuer. iOS rendert die ganze Karte
  // und kodiert sie als PNG auf dem Hauptthread, in der Zeit steht die App.
  // Die große Karte machte das ~1-2 s nach jedem Ortswechsel, oft genau beim
  // nächsten Wischen. Jetzt gilt:
  // - nie mit Finger auf dem Bildschirm und nie kurz nach einer Berührung,
  // - große Karte erst, wenn Kamera und Pins wirklich ruhen,
  // - ist das Standbild veraltet (Ort gewechselt, Karte verschoben), bleibt
  //   bei einem Seitenwechsel die echte Karte stehen statt eines falschen Bilds.
  Uint8List? _shot;
  Timer? _shotTimer;
  bool _awake = true;
  bool _movedSinceShot = false;
  String _sceneKey = '';

  /// Das Standbild zeigt nicht mehr, was die Karte gerade zeigt.
  bool _shotStale = false;
  int _fingers = 0;
  DateTime _lastTouch = DateTime(2000);

  void _stillChanged() {
    if (!mounted) return;
    // Meldet sich das Blatt mitten im Aufbau, erst nach diesem Bild umschalten.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  void _onPointer(PointerEvent e) {
    if (e is PointerDownEvent) {
      _fingers++;
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      if (_fingers > 0) _fingers--;
    } else if (e is! PointerMoveEvent) {
      return;
    }
    _lastTouch = DateTime.now();
  }

  /// Finger auf dem Bildschirm oder gerade erst losgelassen (Liste rollt aus).
  /// Ein Finger, der 10 s nichts tut, zählt nicht mehr (verpasstes Loslassen).
  bool get _touching {
    final since = DateTime.now().difference(_lastTouch);
    return since < const Duration(milliseconds: 500) || (_fingers > 0 && since < const Duration(seconds: 10));
  }
  late final _motion = RouteMotionWatcher(() {
    if (mounted) setState(() {});
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.attach(ModalRoute.of(context));
  }

  void _scheduleShot([Duration? after]) {
    _shotTimer?.cancel();
    // Vorschau-Karte: klein und ohne Gesten, darf früher. Große Karte: erst
    // nach etwas Ruhe, damit schnelles Blättern nie ein Standbild auslöst.
    _shotTimer = Timer(after ?? Duration(milliseconds: widget.preview ? 900 : 700), _takeShot);
  }

  Future<void> _takeShot() async {
    final c = _ctrl;
    if (!mounted || c == null) return;
    // Nur ein Bild von dem, was man wirklich sieht.
    // Liegt eine andere Seite oder ein Blatt darüber: nichts tun. Das alte
    // Standbild bleibt gültig, Änderungen danach wecken die Karte ohnehin.
    if (isCovered(context)) return;
    if (widget.preview && !_awake) {
      // Kamera hat sich bewegt, während nur das Bild zu sehen war.
      setState(() => _awake = true);
      _scheduleShot();
      return;
    }
    // Nichts hat sich seit dem letzten Standbild geändert: nicht noch eins.
    if (_shot != null && !_shotStale && !_movedSinceShot) {
      if (widget.preview && _awake) setState(() => _awake = false);
      return;
    }
    if (!_liveNow || _userMoving || _camBusy || _touching || _iconFlush != null || (_camTimer?.isActive ?? false)) {
      _scheduleShot(const Duration(milliseconds: 350));
      return;
    }
    final scene = _sceneKey;
    _shotStale = true;
    _movedSinceShot = false;
    try {
      final bytes = await c.takeSnapshot();
      if (!mounted || bytes == null || bytes.isEmpty || _ctrl != c) return;
      setState(() {
        _shot = bytes;
        // Hat sich währenddessen etwas getan, ist das Bild schon wieder alt.
        _shotStale = scene != _sceneKey || _movedSinceShot;
        if (widget.preview) _awake = false;
      });
      if (_shotStale) _scheduleShot();
    } catch (_) {}
  }

  /// Wird die echte Karte gerade gezeichnet?
  bool _liveNow = true;

  bool _shouldBeLive(BuildContext context) {
    if (_shot == null) return true;
    final route = ModalRoute.of(context);
    final front = ModalRoute.isCurrentOf(context) ?? true;
    // Veraltetes Standbild (gerade erst Ort gewechselt): lieber die echte
    // Karte unter dem Seitenwechsel als kurz der alte Ort.
    if (!front || !routeSettled(route)) return !widget.preview && (_shotStale || _movedSinceShot);
    // Ein Blatt wird über der Karte gezogen: Standbild, wenn es stimmt.
    if ((widget.still?.value ?? false) && !_shotStale && !_movedSinceShot) return false;
    return !widget.preview || _awake;
  }

  /// Zurück auf Home (Tab oder Seite geschlossen): iOS hängt die native
  /// Karte erst wieder ein und malt die Pins neu. So lange liegt das
  /// Standbild (mit Pins) obendrauf, damit die Pins nicht verzögert
  /// auftauchen (Belal 15.12. nachts, Build 87).
  bool _wasCovered = false;
  DateTime _revealUntil = DateTime(2000);

  Widget _withShot(BuildContext context, Widget map, [List<_GlowItem> glows = const []]) {
    final live = _shouldBeLive(context);
    _liveNow = live;
    final covered = isCovered(context);
    if (_wasCovered && !covered && _shot != null && !_shotStale && !_movedSinceShot) {
      _revealUntil = DateTime.now().add(const Duration(milliseconds: 450));
      Future.delayed(const Duration(milliseconds: 470), () {
        if (mounted) setState(() {});
      });
    }
    _wasCovered = covered;
    final reveal = live && DateTime.now().isBefore(_revealUntil);
    // Zurück auf der Karte mit altem Standbild: in Ruhe ein neues machen.
    if (live && _shot != null && _shotStale && _ctrl != null && !(_shotTimer?.isActive ?? false) && !isCovered(context)) _scheduleShot();
    return Stack(fit: StackFit.expand, children: [
      // Immer dieselben zwei Plätze, damit die Karte nie neu erzeugt wird.
      Positioned.fill(
        key: const ValueKey('shot'),
        child: _shot == null ? const SizedBox.shrink() : Image.memory(_shot!, fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium),
      ),
      Positioned.fill(key: const ValueKey('live'), child: Offstage(offstage: !live, child: map)),
      // Puls-Ebene: nur über der echten Karte, das Standbild bleibt still.
      Positioned.fill(
        key: const ValueKey('glow'),
        child: IgnorePointer(
          child: _glowAnim == null || glows.isEmpty || !live
              ? const SizedBox.shrink()
              : RepaintBoundary(
                  child: CustomPaint(
                    painter: _GlowPainter(
                      items: glows,
                      anim: _glowAnim!,
                      cam: _cam,
                      padding: widget.padding,
                      dark: LoclTheme.dark.value,
                    ),
                  ),
                ),
        ),
      ),
      Positioned.fill(
        key: const ValueKey('reveal'),
        child: IgnorePointer(
          child: reveal ? Image.memory(_shot!, fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium) : const SizedBox.shrink(),
        ),
      ),
    ]);
  }

  final Map<String, DateTime> _noImgSince = {};

  /// Pins ohne Bild erst nach kurzer Wartezeit zeigen: meist kommt das
  /// Titelbild gleich nach. So blitzen keine weißen Platzhalter-Pins auf,
  /// die kurz danach zum Foto werden. Bleibt es ohne Bild, kommt der
  /// Kategorie-Pin nach 1,5 s.
  bool _readyToShow(LoclSpot s) {
    // Text-Pillen brauchen kein Foto (Symbol im Kreis): sofort zeigen.
    // Vorher warteten auch sie 1,5 s (Belal 15.12.: Pins kommen verzögert).
    if ((widget.pins[s.id]?.image) != null || _isPill(_pd(s.id, s))) {
      _noImgSince.remove(s.id);
      return true;
    }
    final since = _noImgSince.putIfAbsent(s.id, () {
      Future.delayed(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() {});
      });
      return DateTime.now();
    });
    return DateTime.now().difference(since) > const Duration(milliseconds: 1500);
  }

  @override
  void dispose() {
    widget.still?.removeListener(_stillChanged);
    if (SpotMap.useGoogle) GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _camTimer?.cancel();
    _idleRetry?.cancel();
    _shotTimer?.cancel();
    _iconFlush?.cancel();
    _warmTimer?.cancel();
    _motion.detach();
    _glowAnim?.dispose();
    _cam.dispose();
    _popEnd?.cancel();
    _rotTimer?.cancel();
    _fadeTimer?.cancel();
    super.dispose();
  }

  Future<ui.Image?> _load(String url) async {
    if (_images.containsKey(url)) return _images[url];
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
    final img = await done.future.timeout(const Duration(seconds: 6), onTimeout: () => null);
    _images[url] = img;
    return img;
  }

  static void _drawCover(Canvas canvas, ui.Image img, Rect r) {
    final ir = img.width / img.height, rr = r.width / r.height;
    final src = ir > rr
        ? Rect.fromLTWH((img.width - img.height * rr) / 2, 0, img.height * rr, img.height.toDouble())
        : Rect.fromLTWH(0, (img.height - img.width / rr) / 2, img.width.toDouble(), img.width / rr);
    canvas.drawImageRect(img, src, r, Paint()..filterQuality = FilterQuality.medium);
  }

  Future<void> _avatar(Canvas canvas, LoclPerson p, Offset c, double r, {Color ring = Colors.white, double ringW = 2}) async {
    canvas.drawCircle(c, r + ringW, Paint()..color = ring);
    final img = p.avatarUrl == null ? null : await _load(p.avatarUrl!);
    if (img != null) {
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r)));
      _drawCover(canvas, img, Rect.fromCircle(center: c, radius: r));
      canvas.restore();
    } else {
      canvas.drawCircle(c, r, Paint()..color = p.color);
      final tp = TextPainter(
        text: TextSpan(text: p.initials, style: TextStyle(fontSize: r * 0.95, fontWeight: FontWeight.w800, color: const Color(0xFF111111))),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
  }

  static const _pr = 3.0; // Pixel pro logischem Punkt
  // Belal 18.12.: die ausgewählte Pille war links und rechts abgeschnitten.
  // Bei langem Titel war sie samt pinkem Rand und Schatten breiter als das
  // Bild (200). Jetzt ist das Bild 240 breit, der Text bleibt bei 150.
  static const _w = 240.0, _textMax = 150.0, _tileW = 52.0, _tileH = 66.0, _stem = 7.0, _pillH = 34.0;
  static const _h = 10 + _tileH + 12 + _stem;

  /// Belal 14.12.: groß (Bild-Kachel) nur, wenn es dort aktuelle Momente gibt.
  static bool _isPhoto(SpotPinData d) => !d.dot && d.moment && d.image != null;

  /// Wie hoch die Mitte des Pins über der Spitze liegt (für den Puls).
  static double _pillHOf(SpotPinData d) => d.sub != null ? 44 : _pillH;

  static double _centerUp(SpotPinData d) => _isPhoto(d)
      ? _stem + 12 + _tileH / 2
      : _isPill(d)
          ? _stem + _pillHOf(d) / 2
          : _stem + 16;

  /// Text-Pille statt Kachel (breiter, braucht seitlich mehr Platz): Ort ohne
  /// Momente, aber mit Zeile (Aktivität, Event, Andrang).
  static bool _isPill(SpotPinData? d) => d != null && !_isPhoto(d) && _pinText(null, d) != null;

  /// Text am Pin (wie im Entwurf, Belal 13.12. abends): Aktivität bald,
  /// Event, Andrang, sonst Zahl der Aktivitäten, ab 3 Leuten "N Leute da".
  /// Sonst keine Zeile (kein "1 da"); Freunde stehen als Figur daneben.
  static String? _pinText(LoclSpot? s, SpotPinData d) {
    if (d.dot) return null;
    // Abschlussprüfung 16.12.: gute Orte ohne Leben hießen alle "Beliebt",
    // drei gleiche Pillen nebeneinander sagten nichts. Jetzt der Name.
    if (_isTipLine(d) && s != null && s.name.trim().isNotEmpty) return _shortName(s.name);
    if (d.line != null) return d.line!;
    if (d.acts > 0) return d.acts == 1 ? '1 Aktivität' : '${d.acts} Aktivitäten';
    // Nur echte Leute (count ohne dale-Team), nicht die Gesichter am Pin.
    if (d.count >= 3) return '${d.count} Leute da';
    return null;
  }

  /// Farbe der Text-Zeile: Event schwarz, Andrang orange, Aktivitäten lila
  /// (Belal 14.12.), sonst weiß.
  static bool _isTipLine(SpotPinData d) => d.line == 'Beliebt';
  static String _shortName(String name) {
    final n = name.trim();
    return n.length <= 20 ? n : '${n.substring(0, 19).trimRight()}…';
  }

  static (Color, Color) _pinColors(String? text, {bool tip = false}) {
    if (text == null || tip) return (Colors.white, const Color(0xFF111111));
    if (text.startsWith('★')) return (const Color(0xFF111111), Colors.white);
    if (text == 'Wird voll' || text == 'Richtig voll') return (const Color(0xFFF0783C), Colors.white);
    if (text == 'Beliebt' || text.endsWith('Leute da')) return (Colors.white, const Color(0xFF111111));
    return (LoclColors.activity, Colors.white);
  }

  /// Zeichnet einen Spot-Pin wie im Entwurf (Umbau 13.12.):
  /// - mit aktuellem Foto: Bild-Kachel mit Story-Verlauf, darunter die Zeile,
  /// - sonst eine Text-Pille mit farbigem Symbol ("Bouldern in 40 Min.",
  ///   "Wird voll", "★ Kino 19:30", "3 Aktivitäten" oder der Name).
  /// Unten ein kurzer Stiel, dessen Spitze auf dem Ort liegt.
  Future<gm.BitmapDescriptor> _spotIcon(LoclSpot s, SpotPinData d, {bool focused = false}) async {
    // Home: nur die Auswahl ist groß, alle anderen Orte kleine Punkte.
    if (widget.compact && !focused) d = d.asDot;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(_pr);
    // Belal 13.12.: Fotos statt Symbole. Moment-Foto, sonst Titelbild des Orts.
    // Belal 17.12.: im Home zeigt nur die Auswahl ein Bild; die übrigen Punkte
    // tragen Farbe und Symbol ihrer Kategorie, damit man die Mischung sieht.
    final img = d.image != null && !(widget.compact && !focused) ? await _load(d.image!) : null;
    final (bg, fg) = placeColors(s.category);
    final text = _pinText(s, d);
    final (lbg, lfg) = _pinColors(text, tip: _isTipLine(d) || d.sub != null);
    const shadow = Color(0x38000000);
    // Stiel
    canvas.drawRect(Rect.fromLTWH(_w / 2 - 1, _h - _stem, 2, _stem), Paint()..color = const Color(0xFF111111));
    if (!_isPhoto(d) && text == null) {
      // Ruhiger Ort (Belal 13.12.: weniger Text): nur ein runder Farbpunkt mit Symbol.
      // Belal 14.12.: ausgewählt bleibt er klein, nur mit pinkem Rand.
      final c = Offset(_w / 2, _h - _stem - 16);
      canvas.drawCircle(
          c.translate(0, 3),
          16,
          Paint()
            ..color = shadow
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      canvas.drawCircle(c, 16, Paint()..color = focused ? LoclColors.pink : Colors.white);
      canvas.drawCircle(c, 13.5, Paint()..color = bg);
      if (img != null) {
        // Ruhiger Ort mit Titelbild: rundes Foto statt Symbol.
        canvas.save();
        canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: 13.5)));
        _drawCover(canvas, img, Rect.fromCircle(center: c, radius: 13.5));
        canvas.restore();
      } else {
        final icon = _iconOf(s);
        paintDaleIcon(canvas, icon, c, 15, fg);
      }
    } else if (_isPhoto(d)) {
      // Kachel (Entwurf): Foto vom Moment, sonst Farbe + Symbol, mit Story-Rand.
      final tile = RRect.fromRectAndRadius(Rect.fromLTWH((_w - _tileW) / 2, 10, _tileW, _tileH), const Radius.circular(16));
      canvas.drawRRect(
          tile.shift(const Offset(0, 4)),
          Paint()
            ..color = shadow
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      // Belal 13.12.: kein Instagram-Verlauf, schlichter weißer Rahmen;
      // ausgewählt = Rahmen in dale-Pink.
      canvas.drawRRect(tile, Paint()..color = focused ? LoclColors.pink : Colors.white);
      final inner = RRect.fromRectAndRadius(tile.outerRect.deflate(3), const Radius.circular(13));
      canvas.drawRRect(inner, Paint()..color = Colors.white);
      final pic = RRect.fromRectAndRadius(tile.outerRect.deflate(5), const Radius.circular(11));
      canvas.save();
      canvas.clipRRect(pic);
      canvas.drawRect(pic.outerRect, Paint()..color = bg);
      if (img != null) {
        _drawCover(canvas, img, pic.outerRect);
      } else {
        final icon = _iconOf(s);
        paintDaleIcon(canvas, icon, pic.outerRect.center, 24, fg);
      }
      canvas.restore();
      // Zeile unter dem Bild (überlappt die Kachel leicht)
      if (text != null) {
        final tp = TextPainter(
          text: TextSpan(text: text, style: TextStyle(fontFamily: LoclType.body, fontSize: 11, fontWeight: FontWeight.w800, color: lfg)),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: 176);
        final lw = tp.width + 16;
        final lr = RRect.fromRectAndRadius(Rect.fromLTWH(_w / 2 - lw / 2, tile.bottom - 10, lw, 22), const Radius.circular(11));
        canvas.drawRRect(
            lr.shift(const Offset(0, 2)),
            Paint()
              ..color = shadow
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
        canvas.drawRRect(lr, Paint()..color = lbg);
        tp.paint(canvas, Offset(lr.left + 8, lr.center.dy - tp.height / 2));
      }
    } else {
      // Text-Pille: kleiner Farbkreis mit Symbol + Text. Mit [SpotPinData.sub]
      // zweizeilig (Home: Titel, darunter die Art) und mit Foto im Kreis.
      final ph = _pillHOf(d);
      final tp = TextPainter(
        text: TextSpan(text: text ?? '', style: TextStyle(fontFamily: LoclType.body, fontSize: 12, fontWeight: FontWeight.w800, color: lfg)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: _textMax);
      final sp = d.sub == null
          ? null
          : (TextPainter(
              text: TextSpan(
                  text: d.sub, style: TextStyle(fontFamily: LoclType.body, fontSize: 10.5, fontWeight: FontWeight.w700, color: lfg.withValues(alpha: 0.6))),
              textDirection: TextDirection.ltr,
              maxLines: 1,
              ellipsis: '…',
            )..layout(maxWidth: _textMax));
      final rad = sp == null ? 12.0 : 15.0;
      final pw = 5 + rad * 2 + 6 + math.max(tp.width, sp?.width ?? 0) + 12;
      final pill = RRect.fromRectAndRadius(Rect.fromLTWH(_w / 2 - pw / 2, _h - _stem - ph, pw, ph), Radius.circular(ph / 2));
      canvas.drawRRect(
          pill.shift(const Offset(0, 4)),
          Paint()
            ..color = shadow
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      if (focused) canvas.drawRRect(pill.inflate(2.5), Paint()..color = LoclColors.pink);
      canvas.drawRRect(pill, Paint()..color = lbg);
      final c = Offset(pill.left + 5 + rad, pill.center.dy);
      canvas.drawCircle(c, rad, Paint()..color = bg);
      if (sp != null && img != null) {
        canvas.save();
        canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: rad)));
        _drawCover(canvas, img, Rect.fromCircle(center: c, radius: rad));
        canvas.restore();
      } else {
        paintDaleIcon(canvas, _iconOf(s), c, rad + 2, fg);
      }
      final tx = c.dx + rad + 6;
      if (sp == null) {
        tp.paint(canvas, Offset(tx, pill.center.dy - tp.height / 2));
      } else {
        final top = pill.center.dy - (tp.height + sp.height) / 2;
        tp.paint(canvas, Offset(tx, top));
        sp.paint(canvas, Offset(tx, top + tp.height));
      }
    }
    // Zähler "3 hier" (Belal 15.12. abends): oben rechts am Pin, ab 2 echten
    // Leuten. Steht die Zahl schon in der Zeile ("5 Leute da"), kein Zähler.
    final here = _hereText(d, text);
    if (here != null) {
      final anchor = _isPhoto(d)
          ? Offset((_w + _tileW) / 2 + 12, 2)
          : text != null
              ? Offset(math.min(_w / 2 + _pillW(text) / 2 + 6, _w - 2), _h - _stem - _pillHOf(d) - 12)
              : Offset(_w / 2 + 8, _h - _stem - 32 - 9);
      _drawHere(canvas, here, d.trending, anchor, fromLeft: !_isPhoto(d) && text == null);
    }
    final out = await rec.endRecording().toImage((_w * _pr).toInt(), (_h * _pr).toInt());
    final bytes = await out.toByteData(format: ui.ImageByteFormat.png);
    return gm.BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), imagePixelRatio: _pr);
  }

  /// Text des Zählers am Pin, sonst null.
  static String? _hereText(SpotPinData d, String? line) {
    if (d.count < 2 || d.dot) return null;
    if (line != null && line.endsWith('Leute da')) return null;
    return '${d.count} hier';
  }

  /// Breite der Text-Pille (wie in [_spotIcon] gerechnet).
  static double _pillW(String text, {double size = 12}) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontFamily: LoclType.body, fontSize: size, fontWeight: FontWeight.w800)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: _textMax);
    return 5 + 24 + 6 + tp.width + 11;
  }

  /// Kleines weißes Schild mit Personen-Symbol und Zahl, rechte obere Ecke
  /// bei [at] (bei [fromLeft] linke obere Ecke). Wird der Ort beliebter,
  /// steht ein oranger Pfeil dahinter.
  static void _drawHere(Canvas canvas, String label, bool up, Offset at, {bool fromLeft = false}) {
    final tp = TextPainter(
      text: TextSpan(style: TextStyle(fontFamily: LoclType.body, fontSize: 10.5, fontWeight: FontWeight.w800, color: const Color(0xFF111111)), children: [
        TextSpan(text: label),
        if (up) const TextSpan(text: ' ↑', style: TextStyle(color: Color(0xFFE0642A))),
      ]),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    const h = 19.0;
    final w = 6 + 11 + 3 + tp.width + 7;
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(fromLeft ? at.dx : at.dx - w, at.dy, w, h), const Radius.circular(h / 2));
    canvas.drawRRect(
        r.shift(const Offset(0, 1.5)),
        Paint()
          ..color = const Color(0x40000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5));
    canvas.drawRRect(r, Paint()..color = Colors.white);
    paintDaleIcon(canvas, DaleIcons.friends, Offset(r.left + 6 + 5.5, r.center.dy), 11, LoclColors.pink);
    tp.paint(canvas, Offset(r.left + 6 + 11 + 3, r.center.dy - tp.height / 2));
  }

  /// Person auf der Karte (Belal 13.12. abends): nur das runde Profilbild
  /// mit Rand, darunter ein Namensschild. Kein schwarzer Figur-Körper mehr.
  Future<gm.BitmapDescriptor> _figure(LoclPerson? p, String label, {required bool me}) async {
    const w = 80.0, h = 84.0;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(_pr);
    const c = Offset(w / 2, 34);
    canvas.drawCircle(
        c.translate(0, 2),
        21,
        Paint()
          ..color = const Color(0x40000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    if (p != null) {
      await _avatar(canvas, p, c, 18, ring: me ? const Color(0xFF111111) : LoclColors.pink, ringW: 3);
    } else {
      canvas.drawCircle(c, 21, Paint()..color = Colors.white);
      canvas.drawCircle(c, 18, Paint()..color = LoclColors.pink);
    }
    final tp = TextPainter(
      text: TextSpan(
          text: label,
          style: TextStyle(fontFamily: LoclType.body, fontSize: 10, fontWeight: FontWeight.w800, color: me ? Colors.white : const Color(0xFF111111))),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: w - 20);
    final r = RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(w / 2, 66), width: tp.width + 14, height: 17), const Radius.circular(9));
    canvas.drawRRect(r.inflate(1.5), Paint()..color = Colors.white);
    canvas.drawRRect(r, Paint()..color = me ? const Color(0xFF111111) : Colors.white);
    tp.paint(canvas, Offset(r.left + 7, r.top + (17 - tp.height) / 2));
    final out = await rec.endRecording().toImage((w * _pr).toInt(), (h * _pr).toInt());
    final bytes = await out.toByteData(format: ui.ImageByteFormat.png);
    return gm.BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), imagePixelRatio: _pr);
  }

  Future<gm.BitmapDescriptor> _buildMe(LoclPerson? p) => _figure(p, 'Du', me: true);

  Future<gm.BitmapDescriptor> _buildFriend(LoclPerson p) => _figure(p, p.firstName, me: false);

  /// Pille "🎾 Tennis" für Aktivitäten ohne Ort.
  Future<gm.BitmapDescriptor> _bubbleIcon(String label) async {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(_pr);
    final tp = TextPainter(
      text: TextSpan(text: label, style: TextStyle(fontFamily: LoclType.body, fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 140);
    final w = tp.width + 20, h = 26.0;
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(2, 2, w, h), const Radius.circular(13));
    canvas.drawRRect(
        r.shift(const Offset(0, 1.5)),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    canvas.drawRRect(r, Paint()..color = LoclColors.violet);
    canvas.drawRRect(
        r,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    tp.paint(canvas, Offset(12, 2 + (h - tp.height) / 2));
    final img = await rec.endRecording().toImage(((w + 4) * _pr).ceil(), ((h + 6) * _pr).ceil());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    return gm.BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), imagePixelRatio: _pr);
  }

  static String _fk(LoclPerson p) => '${p.id}|${p.avatarUrl}|${p.figure}';

  /// Pin-Daten wie gezeigt: ohne Platz als Punkt (siehe [_visible]).
  IconData _iconOf(LoclSpot s) => widget.iconFor?.call(s) ?? spotIcon(s);

  SpotPinData _pd(String id, [LoclSpot? s]) {
    final d = widget.pins[id] ?? const SpotPinData();
    // Home: Titel und Art stehen fest an den Daten, egal ob der Ort gerade
    // ausgewählt ist. So ist der Schlüssel beim Wischen derselbe und beide
    // Fassungen (Punkt, Pille) liegen schon gezeichnet bereit.
    // labels = id -> (Art, Titel), wie todayLabel sie liefert.
    if (widget.labels?[id] case (final k, final t)) return d.labeled(t, k);
    return _asDot.contains(id) ? d.asDot : _named(d, s);
  }

  /// Belal 17.12.: In jeder Pille steht fett der Name des Orts, nie die Art
  /// oder "Will ich hin". Die bisherige Zeile (Event, Andrang, Aktivitäten,
  /// Geschmack) rutscht klein darunter.
  static SpotPinData _named(SpotPinData d, LoclSpot? s) {
    if (s == null || d.dot || d.sub != null || _isPhoto(d) || s.name.trim().isEmpty) return d;
    final old = _pinText(s, d);
    final name = _shortName(s.name);
    if (old == null || old == name) return d;
    return d.labeled(name, old);
  }

  /// Wie der Pin gerade aussieht: im Home ist alles außer der Auswahl ein Punkt.
  SpotPinData _shape(LoclSpot s) => widget.compact && s.id != widget._hl ? _pd(s.id, s).asDot : _pd(s.id, s);

  /// Orte, die gerade nur als Punkt Platz haben.
  Set<String> _asDot = const {};

  /// Freunde an einem Ort stehen als Figur neben dem Pin (Entwurf), max. 2.
  List<LoclPerson> _spotFriends(LoclSpot s) => (widget.pins[s.id]?.friends ?? const <LoclPerson>[]).take(2).toList();

  // Flüssig-Paket 2: Fertige Symbole kommen einzeln an (Bild laden, zeichnen).
  // Früher baute jedes die Karte neu und schickte die Marker einzeln an iOS.
  // Jetzt sammeln wir kurz und übernehmen alle auf einmal.
  Timer? _iconFlush;
  int _iconGen = 0;

  void _iconsChanged() {
    _iconFlush ??= Timer(const Duration(milliseconds: 60), () {
      _iconFlush = null;
      if (!mounted) return;
      setState(() => _iconGen++);
    });
  }

  // Vorausschauen: die hervorgehobene (und die normale) Variante jedes
  // sichtbaren Pins schon zeichnen, solange nichts los ist. Beim Wechsel im
  // Karussell liegt das Symbol dann bereit, statt erst gezeichnet zu werden.
  Timer? _warmTimer;
  List<LoclSpot> _warmFor = const [];

  void _scheduleWarm(List<LoclSpot> shown) {
    _warmFor = shown;
    _warmTimer?.cancel();
    _warmTimer = Timer(const Duration(milliseconds: 450), _warm);
  }

  Future<void> _warm() async {
    if (!mounted) return;
    final list = _warmFor;
    if (_touching || _userMoving || _camBusy) {
      _scheduleWarm(list);
      return;
    }
    for (final s in list) {
      final d = _pd(s.id, s);
      for (final f in const [true, false]) {
        final k = '${s.id}|${s.name}|${d.key}|$f';
        if (!_pinAsked.add(k)) continue;
        final icon = await _spotIcon(s, d, focused: f);
        if (!mounted) return;
        _pinIcons[k] = icon;
        // Wird genau diese Variante gerade gebraucht, gleich zeigen.
        if ((s.id == widget._hl) == f) _iconsChanged();
        // Neue Pins inzwischen: der neue Lauf übernimmt.
        if (!identical(list, _warmFor)) return;
        // Eins nach dem anderen, und sofort Platz machen, wenn jemand wischt.
        if (_touching || _userMoving || _camBusy) {
          _scheduleWarm(list);
          return;
        }
      }
    }
    _trimIcons();
  }

  /// Alte Pin-Symbole wegräumen (jede Gegend und jeder Zustand zeichnet neue).
  void _trimIcons() {
    if (_pinIcons.length <= 260) return;
    final keep = {for (final s in _warmFor) s.id};
    for (final k in _pinIcons.keys.toList()) {
      if (_pinIcons.length <= 180) break;
      if (keep.contains(k.substring(0, k.indexOf('|')))) continue;
      _pinIcons.remove(k);
      _pinAsked.remove(k);
    }
  }

  void _ensureIcons(List<LoclSpot> shown) {
    for (final p in [for (final f in widget.friends) f.person, for (final s in shown) ..._spotFriends(s)]) {
      final k = _fk(p);
      if (_friendAsked.add(k)) {
        _buildFriend(p).then((i) {
          _friendIcons[k] = i;
          _iconsChanged();
        });
      }
    }
    for (final b in widget.bubbles) {
      if (_bubbleAsked.add(b.label)) {
        _bubbleIcon(b.label).then((i) {
          _bubbleIcons[b.label] = i;
          _iconsChanged();
        });
      }
    }
    // Neu-Ping: Steigt an einem Ort eine echte Zahl (Moment, Zusage, Leute
    // da), gibt der Pin 3 s einen Ring und ein Schild. Beim ersten Laden
    // einer Gegend nie (vorher keine Zahl bekannt).
    final shownIds = {for (final s in shown) s.id};
    for (final e in widget.pins.entries) {
      final d = e.value;
      final before = _lastSnap[e.key];
      final now = (d.count, d.moments, d.joins);
      _lastSnap[e.key] = now;
      if (before == null || !shownIds.contains(e.key)) continue;
      final text = d.moments > before.$2
          ? 'Neuer Moment'
          : d.joins > before.$3
              ? 'Jemand macht mit'
              : d.count > before.$1
                  ? (d.count - before.$1 == 1 ? 'Gerade jemand gekommen' : '${d.count - before.$1} Leute neu da')
                  : null;
      if (text == null) continue;
      _popUntil[e.key] = DateTime.now().add(const Duration(milliseconds: 3000));
      _popText[e.key] = text;
      if (!_popIcons.containsKey(text)) {
        _popLabel(text).then((i) {
          _popIcons[text] = i;
          _iconsChanged();
        });
      }
      // Nach Ablauf einmal neu zeichnen, damit Schild und Ring sicher weg sind.
      _popEnd?.cancel();
      _popEnd = Timer(const Duration(milliseconds: 3100), () {
        if (mounted) setState(() {});
      });
    }
    for (final s in shown) {
      final d = _pd(s.id, s);
      final f = s.id == widget._hl;
      final k = '${s.id}|${s.name}|${d.key}|$f';
      if (_pinAsked.add(k)) {
        _spotIcon(s, d, focused: f).then((i) {
          _pinIcons[k] = i;
          _iconsChanged();
        });
      }
    }
    final mk = '${widget.me?.id}|${widget.me?.avatarUrl}|${widget.me?.figure}';
    if (_meKey != mk) {
      _meKey = mk;
      _buildMe(widget.me).then((i) {
        _meIcon = i;
        _iconsChanged();
      });
    }
  }

  Future<void> _buildDots() async {
    for (final mood in LoclMood.values) {
      _dots[mood.name] = await _dotIcon(mood.color);
    }
    if (mounted) setState(() {});
  }

  Future<gm.BitmapDescriptor> _dotIcon(Color c) async {
    const size = 30.0;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(_pr);
    const center = Offset(size / 2, size / 2);
    canvas.drawCircle(
        center.translate(0, 1.5),
        7,
        Paint()
          ..color = const Color(0x33000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    canvas.drawCircle(center, 7, Paint()..color = Colors.white);
    canvas.drawCircle(center, 4.5, Paint()..color = c);
    final img = await rec.endRecording().toImage((size * _pr).toInt(), (size * _pr).toInt());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    return gm.BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), imagePixelRatio: _pr);
  }

  gm.LatLngBounds? _pending;
  String _shownKey = '';
  DateTime _frozenUntil = DateTime(2000);
  bool _userMoving = false;

  /// Die Kamera fährt gerade (von Hand oder vom Karussell). Höchstens 4 s,
  /// falls iOS das Ende einer Fahrt einmal nicht meldet.
  DateTime? _camSince;
  bool get _camBusy => _camSince != null && DateTime.now().difference(_camSince!) < const Duration(seconds: 4);
  double _zoom = 14.5;

  /// Meter pro Bildschirmpunkt beim aktuellen Zoom.
  /// Höhe des Pin-Inhalts über der Spitze (für das Neu-Schild).
  static double _topUp(SpotPinData d) => _isPhoto(d) ? _h - 10 : _isPill(d) ? _stem + _pillHOf(d) : _stem + 32;

  /// Ein Ring für die Puls-Ebene: Form des Pins (Punkt, Pille, Kachel)
  /// relativ zur Pin-Spitze, Farbe und Takt.
  _GlowItem _glow(LoclSpot s, SpotPinData d) {
    final up = _centerUp(d);
    double w, h, r;
    if (_isPhoto(d)) {
      w = _tileW;
      h = _tileH;
      r = 14;
    } else if (_isPill(d)) {
      w = math.max(_pillW(_pinText(s, d)!), d.sub == null ? 0.0 : _pillW(d.sub!, size: 10.5));
      h = _pillHOf(d);
      r = h / 2;
    } else {
      w = h = 32;
      r = 16;
    }
    return _GlowItem(
      lat: s.lat!,
      lng: s.lng!,
      body: RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, -up), width: w + 2, height: h + 2), Radius.circular(r + 1)),
      color: d.trending ? const Color(0xFFF0783C) : LoclColors.pink,
      // Voller = kräftiger; beliebter werdend = schneller (2,4 s statt 3,6 s).
      strength: (d.pulse / 15).clamp(0.0, 1.0),
      period: d.trending ? 2.4 : 3.6,
      offset: (s.id.hashCode % 100) / 100,
      // Ruhige Orte atmen nur, belebte senden zusätzlich feine Wellen aus.
      ripple: d.pulse > 0 || s.id == widget._hl,
      pop: _popUntil[s.id]?.isAfter(DateTime.now()) ?? false,
    );
  }

  /// Neu-Schild: weiße Pille mit pinkem Punkt und kurzem Text.
  Future<gm.BitmapDescriptor> _popLabel(String text) async {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(_pr);
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontFamily: LoclType.body, fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF111111))),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: 180);
    final w = 10 + 8 + 6 + tp.width + 12;
    const h = 28.0;
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(3, 2, w, h), const Radius.circular(h / 2));
    canvas.drawRRect(
        r.shift(const Offset(0, 2)),
        Paint()
          ..color = const Color(0x38000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    canvas.drawRRect(r, Paint()..color = Colors.white);
    canvas.drawCircle(Offset(r.left + 10 + 4, r.center.dy), 4, Paint()..color = LoclColors.pink);
    tp.paint(canvas, Offset(r.left + 10 + 8 + 6, r.center.dy - tp.height / 2));
    final img = await rec.endRecording().toImage(((w + 6) * _pr).ceil(), ((h + 8) * _pr).ceil());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    return gm.BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), imagePixelRatio: _pr);
  }

  double _mPerPx(double lat) => 156543.03392 * math.cos(lat * math.pi / 180) / math.pow(2, _zoom);

  /// Während "Hier schauen" lädt: diese Pins bleiben stehen (kein Nachploppen).
  List<LoclSpot>? _held;
  bool _loadingArea = false;

  /// Neu eingeblendete Pins und wann das Einblenden begann.
  Set<String> _fadeIds = {};
  DateTime? _fadeStart;
  Timer? _fadeTimer;
  static const _fadeMs = 280;

  double _alpha(String id) {
    final t0 = _fadeStart;
    if (t0 == null || !_fadeIds.contains(id)) return 1;
    return (DateTime.now().difference(t0).inMilliseconds / _fadeMs).clamp(0.0, 1.0);
  }

  Future<void> _searchHere() async {
    final p = _pending;
    if (p == null || _loadingArea || _outside) return;
    final c = ((p.northeast.latitude + p.southwest.latitude) / 2, (p.northeast.longitude + p.southwest.longitude) / 2);
    _lastCenter = c;
    final load = widget.onLoadArea;
    if (load == null) {
      setState(() {
        _bounds = p;
        _pending = null;
      });
      widget.onAreaChanged?.call(c.$1, c.$2);
      widget.onVisible?.call(_visible(area: true));
      return;
    }
    // Belal 14.12.: erst alles laden (Orte im Ausschnitt, Namen, Titelbilder),
    // dann die Pins auf einmal zeigen. Vorher ploppten sie einzeln auf.
    final before = _visible();
    setState(() {
      _held = before;
      _loadingArea = true;
    });
    try {
      await load(p.southwest.latitude, p.southwest.longitude, p.northeast.latitude, p.northeast.longitude)
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Zu langsam oder offline: zeigen, was da ist.
    }
    if (!mounted) return;
    // Ein Bild warten, damit die Seite die neuen Orte schon weitergereicht hat.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    _bounds = p;
    _pending = null;
    final next = _visible(area: true);
    await _prepareIcons(next).timeout(const Duration(seconds: 3), onTimeout: () {});
    if (!mounted) return;
    final old = {for (final x in before) x.id};
    for (final x in next) {
      // Ohne Foto nicht extra warten: alle kommen gleichzeitig.
      _noImgSince[x.id] = DateTime(2000);
    }
    setState(() {
      _held = null;
      _loadingArea = false;
      _fadeIds = {for (final x in next) if (!old.contains(x.id)) x.id};
      _fadeStart = DateTime.now();
    });
    _fadeTimer?.cancel();
    _fadeTimer = Timer.periodic(const Duration(milliseconds: 40), (t) {
      if (!mounted) return t.cancel();
      final done = DateTime.now().difference(_fadeStart!).inMilliseconds >= _fadeMs;
      setState(() {
        if (done) _fadeIds = {};
      });
      if (done) t.cancel();
    });
    _shownKey = next.map((x) => x.id).join(',');
    widget.onVisible?.call(next);
  }

  /// Zeichnet die Pin-Symbole vorab, damit alle gleichzeitig erscheinen.
  Future<void> _prepareIcons(List<LoclSpot> shown) async {
    final jobs = <Future<void>>[];
    for (final s in shown) {
      final d = _pd(s.id, s);
      for (final f in [false, true]) {
        final k = '${s.id}|${s.name}|${d.key}|$f';
        if (_pinIcons.containsKey(k) || !_pinAsked.add(k)) continue;
        jobs.add(_spotIcon(s, d, focused: f).then((i) => _pinIcons[k] = i));
      }
      for (final p in _spotFriends(s)) {
        final k = _fk(p);
        if (!_friendAsked.add(k)) continue;
        jobs.add(_buildFriend(p).then((i) => _friendIcons[k] = i));
      }
    }
    await Future.wait(jobs);
  }

  /// Kamera fährt, weil die Karte es will (Einpassen, Pin antippen), nicht
  /// weil jemand wischt. Bis zum nächsten Stillstand gilt die Bewegung nicht
  /// als "neue Gegend", sonst schaukeln sich Karte und Liste gegenseitig auf.
  bool _moveBySelf = false;

  void _selfMove(gm.GoogleMapController c, gm.CameraUpdate u, {bool animate = false}) {
    _moveBySelf = true;
    animate ? c.animateCamera(u) : c.moveCamera(u);
  }

  Future<void> _idle() async {
    final ctrl = _ctrl;
    if (ctrl == null) return;
    // Belal 17.12. (Build nach PR 109): Kam der Stillstand während der
    // Sperre (Karussell fährt zum Ort), ging er bisher verloren. Dann blieb
    // der alte, kleine Ausschnitt gespeichert und fast alle Pins fielen
    // heraus. Jetzt nach der Sperre noch einmal nachsehen.
    final now = DateTime.now();
    if (_loadingArea) return;
    if (now.isBefore(_frozenUntil)) {
      _idleRetry?.cancel();
      _idleRetry = Timer(_frozenUntil.difference(now) + const Duration(milliseconds: 60), () {
        if (mounted && !_userMoving && !_camBusy) _idle();
      });
      return;
    }
    final bySelf = _moveBySelf;
    _moveBySelf = false;
    final b = await ctrl.getVisibleRegion();
    if (!mounted) return;
    final c = ((b.northeast.latitude + b.southwest.latitude) / 2, (b.northeast.longitude + b.southwest.longitude) / 2);
    final last = _lastCenter;
    // Mit Knopf (große Karte, wie im Entwurf): Verschieben oder Zoomen ändert
    // nichts an Pins und Karussell. Erst "Hier schauen" lädt die neue Gegend.
    // Selbst gefahren (Einpassen auf die Liste, Pin antippen): neuer
    // Ausschnitt gilt sofort, kein "In diesem Bereich suchen".
    if (widget.searchButton && bySelf) {
      _lastCenter = c;
      setState(() {
        _bounds = b;
        _pending = null;
      });
      return;
    }
    if (widget.searchButton) {
      final out = !Regions.covers(c.$1, c.$2);
      if (out != _outside) setState(() => _outside = out);
    }
    if (widget.searchButton && _bounds != null && last != null) {
      final cur = _bounds!;
      final span = (cur.northeast.latitude - cur.southwest.latitude).abs();
      final newSpan = (b.northeast.latitude - b.southwest.latitude).abs();
      final moved = (last.$1 - c.$1).abs() > span * 0.12 || (last.$2 - c.$2).abs() > span * 0.12 || (newSpan / span - 1).abs() > 0.3;
      if (moved != (_pending != null)) setState(() => _pending = moved ? b : null);
      if (moved) _pending = b;
      return;
    }
    setState(() => _bounds = b);
    if (last == null) {
      _lastCenter = c;
      widget.onAreaChanged?.call(c.$1, c.$2);
    } else if (bySelf) {
      // Selbst gefahren: neue Mitte merken, aber keine neue Gegend melden.
      _lastCenter = c;
    } else if ((last.$1 - c.$1).abs() + (last.$2 - c.$2).abs() > 0.006) {
      _lastCenter = c;
      widget.onUserMoved?.call();
      widget.onAreaChanged?.call(c.$1, c.$2);
    }
  }

  /// Zoom passt sich an, was los ist (Belal 13.12.): so weit raus, dass
  /// etwa 10 Orte (zuerst die mit Leben) zu sehen sind, zwischen ~400 m und 3 km.
  void _autoFit(gm.GoogleMapController c) {
    _fitKey = _preferKey();
    // Belal 14.12.: Karte zeigt zuerst dieselben Orte wie die Karten im Home
    // (prefer). Dann passt der Ausschnitt genau auf sie (und auf dich).
    final prefSpots = [
      for (final id in widget.prefer.take(_fitCount)) ...widget.spots.where((x) => x.id == id && x.lat != null && x.lng != null)
    ];
    if (widget.showAll || (prefSpots.length >= 2 && (widget.focus == null || widget.compact))) {
      final all = widget.showAll ? widget.spots.where((x) => x.lat != null && x.lng != null).toList() : prefSpots;
      if (all.isEmpty) return;
      final me = widget.showAll ? null : widget.myPosition;
      var s = all.first.lat!, n = s, w = all.first.lng!, e = w;
      for (final x in all) {
        s = math.min(s, x.lat!);
        n = math.max(n, x.lat!);
        w = math.min(w, x.lng!);
        e = math.max(e, x.lng!);
      }
      if (me != null) {
        s = math.min(s, me.$1);
        n = math.max(n, me.$1);
        w = math.min(w, me.$2);
        e = math.max(e, me.$2);
      }
      // Mindestens ~600 m, damit ein einzelner Ort nicht maximal gezoomt ist.
      const m = 0.003;
      if (n - s < m) {
        s -= m;
        n += m;
      }
      if (e - w < m) {
        w -= m;
        e += m;
      }
      // Belal 15.12. (Screenshot 11:11): Pins oben ragten aus der Mini-Karte,
      // der Ort aus dem Karussell war nicht zu sehen. Ausschnitt selbst
      // rechnen, mit Platz für die Pin-Kachel über dem Punkt, statt
      // newLatLngBounds (rechnet auf iOS teils mit falscher Kartengröße).
      _fitBox(c, s, n, w, e);
      return;
    }
    final ctr = widget.center ?? widget.myPosition;
    if (ctr == null || widget.focus != null) return;
    double km(LoclSpot x) {
      final dy = (x.lat! - ctr.$1) * 111.0;
      final dx = (x.lng! - ctr.$2) * 111.0 * math.cos(ctr.$1 * math.pi / 180);
      return math.sqrt(dx * dx + dy * dy);
    }

    final all = widget.spots.where((x) => x.lat != null && x.lng != null).toList();
    if (all.isEmpty) return;
    final lively = all.where((x) => widget.pins[x.id]?.notable ?? false).map(km).where((d) => d <= 3).toList()..sort();
    final any = all.map(km).toList()..sort();
    // Radius: bis zum 8. belebten Ort, sonst bis zum 10. Ort überhaupt.
    var r = lively.length >= 8 ? lively[7] : any[math.min(9, any.length - 1)];
    r = r.clamp(0.4, 3.0) * 1.1;
    final dLat = r / 111.0;
    final dLng = r / (111.0 * math.cos(ctr.$1 * math.pi / 180));
    _selfMove(c, gm.CameraUpdate.newLatLngBounds(
        gm.LatLngBounds(southwest: gm.LatLng(ctr.$1 - dLat, ctr.$2 - dLng), northeast: gm.LatLng(ctr.$1 + dLat, ctr.$2 + dLng)), 24));
  }

  /// Schlüssel der Orte, auf die der Ausschnitt zuletzt gepasst wurde.
  String _fitKey = '';
  // Home: alle Orte aus dem Blatt (bis 10), als Menge. Umsortieren beim
  // Wischen passt die Karte nicht neu ein.
  int get _fitCount => widget.compact ? 10 : 8;
  String _preferKey() => widget.compact ? (widget.prefer.take(10).toList()..sort()).join(',') : widget.prefer.take(8).join(',');

  /// Liegt der Ort im freien Teil der Karte (nicht unter Kopf, Blatt, Rand)?
  bool _inFree(LoclSpot s) {
    final b = _bounds;
    if (b == null || s.lat == null || s.lng == null) return false;
    final size = _size, pad = widget.padding;
    final latSpan = (b.northeast.latitude - b.southwest.latitude).abs();
    final lngSpan = (b.northeast.longitude - b.southwest.longitude).abs();
    final north = b.northeast.latitude - latSpan * ((pad.top + 60) / size.height);
    final south = b.southwest.latitude + latSpan * ((pad.bottom + 20) / size.height);
    final west = b.southwest.longitude + lngSpan * (40 / size.width);
    final east = b.northeast.longitude - lngSpan * (40 / size.width);
    return s.lat! <= north && s.lat! >= south && s.lng! >= west && s.lng! <= east;
  }

  /// Kamera so setzen, dass der Kasten s/n/w/e samt Pin-Kacheln (ragen
  /// ~[_h] pt über den Punkt) und Abstand zum Rand (Pins am Rand blendet
  /// [_visible] aus) in den freien Bereich der Karte passt.
  void _fitBox(gm.GoogleMapController c, double s, double n, double w, double e) {
    _fitKey = _preferKey();
    final size = _size;
    final pad = widget.padding;
    final viewW = size.width - pad.left - pad.right;
    final viewH = size.height - pad.top - pad.bottom;
    const side = 76.0, top = _h + 6, bottom = 18.0;
    double y(double lat) {
      final r = math.sin(lat.clamp(-85.0, 85.0) * math.pi / 180);
      return 0.5 - math.log((1 + r) / (1 - r)) / (4 * math.pi);
    }

    double lat(double yy) => 90 - 360 * math.atan(math.exp((yy - 0.5) * 2 * math.pi)) / math.pi;
    final dx = ((e - w) / 360).abs().clamp(1e-7, 1.0);
    final yn = y(n), ys = y(s);
    final dy = (ys - yn).abs().clamp(1e-7, 1.0);
    final fitW = math.max(40.0, viewW - 2 * side), fitH = math.max(40.0, viewH - top - bottom);
    // Weltbreite in pt bei Zoom z = 256 * 2^z.
    final zoom = (math.log(math.min(fitW / dx, fitH / dy) / 256) / math.ln2).clamp(3.0, 16.0);
    final scale = 256 * math.pow(2, zoom);
    // Kasten-Mitte liegt (top - bottom) / 2 pt unter der Mitte des freien Bereichs.
    final cy = (yn + ys) / 2 - (top - bottom) / 2 / scale;
    _selfMove(c, gm.CameraUpdate.newCameraPosition(gm.CameraPosition(target: gm.LatLng(lat(cy), (w + e) / 2), zoom: zoom.toDouble())));
  }

  // Flüssig-Paket 2: Die Auswahl der Pins (filtern, nach Rang sortieren,
  // Abstände prüfen) lief bei jedem Aufbau neu, auch beim Puls alle 450 ms
  // und für jedes fertige Symbol. Sie ändert sich aber nur, wenn die Seite
  // neue Daten gibt, der Ausschnitt wechselt oder die Auswahl rotiert.
  List<LoclSpot>? _visCache;
  SpotMap? _visWidget;
  gm.LatLngBounds? _visBounds;
  int _visRot = -1;
  Size? _visSize;

  /// Kasten eines Pins in Bildschirm-Punkten (Spitze bei [p]).
  Rect _pinBox(LoclSpot s, SpotPinData d, Offset p) {
    double w, h;
    if (_isPhoto(d)) {
      final t = _pinText(s, d);
      w = math.max(_tileW, t == null ? 0 : math.min(_pillW(t) - 30, 192));
      h = _h - 2;
    } else if (_isPill(d)) {
      w = math.max(_pillW(_pinText(s, d)!), d.sub == null ? 0.0 : _pillW(d.sub!, size: 10.5));
      h = _stem + _pillHOf(d);
    } else {
      w = 34;
      h = _stem + 34;
    }
    if (_hereText(d, _pinText(s, d)) != null) h += 12;
    // Freunde-Figuren links/rechts neben dem Pin.
    final fr = _spotFriends(s).length;
    if (fr > 0) w += (_isPill(d) ? 80 : 44) * 2 * (fr >= 2 ? 1 : 0.5) + 24;
    return Rect.fromLTWH(p.dx - w / 2, p.dy - h, w, h);
  }

  void _placeBoxes(gm.LatLngBounds b, Size size, List<LoclSpot> ordered, List<LoclSpot> out, Set<String> dots,
      {required int limit, required bool Function(LoclSpot) noPhoto, required Set<LoclSpot> pref}) {
    double my(double lat) {
      final r = math.sin(lat.clamp(-85.0, 85.0) * math.pi / 180);
      return math.log((1 + r) / (1 - r)) / 2;
    }

    final yN = my(b.northeast.latitude), yS = my(b.southwest.latitude);
    final west = b.southwest.longitude, lngSpan = (b.northeast.longitude - west).abs();
    Offset at(double lat, double lng) => Offset((lng - west) / lngSpan * size.width, (yN - my(lat)) / (yN - yS) * size.height);
    const gap = 4.0;
    final taken = <Rect>[];
    final me = widget.myPosition;
    if (me != null) {
      final p = at(me.$1, me.$2);
      // Figur: Kopf ~56 pt über dem Punkt, Namensschild darunter.
      taken.add(Rect.fromLTRB(p.dx - 26, p.dy - 38, p.dx + 26, p.dy + 28));
    }
    bool free(Rect r) => !taken.any((t) => t.inflate(gap).overlaps(r));
    final hl = widget._hl;
    final first = [
      ...ordered.where((x) => x.id == hl),
      ...ordered.where((x) => x.id != hl),
    ];
    if (hl != null && !first.any((x) => x.id == hl)) {
      final h = widget.spots.where((x) => x.id == hl && x.lat != null && b.contains(gm.LatLng(x.lat!, x.lng!))).firstOrNull;
      if (h != null) first.insert(0, h);
    }
    for (final s in first) {
      if (out.length >= limit) break;
      final isHl = s.id == hl;
      if (!isHl && noPhoto(s)) continue;
      final d = _named(widget.pins[s.id] ?? const SpotPinData(), s);
      final p = at(s.lat!, s.lng!);
      // Home: alle außer der Auswahl als kleiner Punkt. Die Auswahl liegt
      // obenauf (zIndex) und verdrängt keinen Punkt, damit beim Wischen im
      // Karussell nichts verschwindet; Punkte weichen nur einander und dir aus.
      if (widget.compact) {
        if (isHl) {
          out.add(s);
          continue;
        }
        // Belal 17.12.: ALLE Orte aus dem Blatt stehen auf der Karte. Ein
        // Punkt fällt nicht mehr weg, nur weil er einen anderen berührt.
        out.add(s);
        taken.add(_pinBox(s, d.asDot, p));
        continue;
      }
      final full = _pinBox(s, d, p);
      // Der ausgewählte Ort steht immer da, mit voller Pille, und ganz vorne.
      if (isHl || free(full)) {
        out.add(s);
        taken.add(full);
        continue;
      }
      // Orte aus dem Blatt: lieber als Punkt als gar nicht.
      if (pref.contains(s) || (widget.pins[s.id]?.notable ?? false)) {
        final small = _pinBox(s, d.asDot, p);
        if (free(small)) {
          out.add(s);
          dots.add(s.id);
          taken.add(small);
        }
      }
    }
  }

  List<LoclSpot> _visibleCached() {
    final c = _visCache;
    if (c != null && identical(_visWidget, widget) && _visBounds == _bounds && _visRot == _rot && _visSize == _viewSize) return c;
    final out = _visible();
    _visCache = out;
    _visWidget = widget;
    _visBounds = _bounds;
    _visRot = _rot;
    _visSize = _viewSize;
    return out;
  }

  /// [area]: nur Orte im Ausschnitt (für "In diesem Bereich suchen").
  List<LoclSpot> _visible({bool area = false}) {
    final located = widget.spots.where((s) => s.lat != null && s.lng != null);
    if (widget.showAll) return located.take(widget.maxPins).toList();
    final b = _bounds;
    // Nur Spots im freien Bereich: nicht unter Kopfzeile/Filtern oben und
    // nicht unter den Karten unten (Pin ragt ~90 pt nach oben).
    // Echte Größe der Karte (Kartenausschnitt im Feed ist viel kleiner als
    // der Bildschirm): sonst rechnet der Abstand falsch und Pins überlappen.
    final size = _size;
    final pad = widget.padding;
    List<LoclSpot> inView;
    // Home: ALLE Orte aus dem Blatt stehen auf der Karte, egal welcher
    // Ausschnitt gerade gespeichert ist (Pins außerhalb sieht man eben nicht).
    if (b == null || (widget.compact && !area)) {
      inView = located.toList();
    } else {
      final latSpan = (b.northeast.latitude - b.southwest.latitude).abs();
      // Home: Punkte sind klein, sie brauchen weniger Rand als Pillen.
      final edgeTop = widget.compact ? 24.0 : 80.0, edgeSide = widget.compact ? 24.0 : 70.0;
      final north = b.northeast.latitude - latSpan * ((pad.top + edgeTop) / size.height);
      final south = b.southwest.latitude + latSpan * (pad.bottom / size.height);
      // Links/rechts Rand frei lassen, damit Text-Pins nicht abgeschnitten werden.
      final lngSpan = (b.northeast.longitude - b.southwest.longitude).abs();
      final west = b.southwest.longitude + lngSpan * (edgeSide / size.width);
      final east = b.northeast.longitude - lngSpan * (edgeSide / size.width);
      inView = located.where((s) => b.contains(gm.LatLng(s.lat!, s.lng!)) && s.lat! <= north && s.lat! >= south && s.lng! >= west && s.lng! <= east).toList();
    }
    final rank = widget.rank;
    if (rank != null) {
      // Rang je Ort einmal ausrechnen, nicht bei jedem Vergleich.
      final r = {for (final s in inView) s.id: rank(s)};
      inView.sort((x, y) => r[y.id]!.compareTo(r[x.id]!));
    }
    // Nie zwei Pins übereinander: liegt ein Spot fast auf einem besser
    // platzierten (z. B. Halle im Park), zeigt die Karte nur den wichtigeren.
    // Lieber weniger, aber gezielt: nur Spots mit Leben (Freunde, Andrang,
    // Moment, Event/Gesuch). Ist im Ausschnitt kaum was los, ergänzen die
    // besten ruhigen Spots bis 4 Pins, damit die Karte nie leer ist.
    bool live(LoclSpot s) => widget.pins[s.id]?.notable ?? false;
    // Entwurf: nur Pins mit Grund (Moment, Aktivität, Freunde, Andrang, Event).
    // Reine Namens-Pins nur, wenn im Ausschnitt gar nichts los ist (max. 3).
    // Belal 13.12. abends: trotzdem 8-12 Sachen sehen. Ruhige Orte füllen auf,
    // aber nur als kleiner Symbol-Punkt ohne Text (Name erst beim Antippen).
    bool hot(LoclSpot s) => live(s) && !(widget.pins[s.id]?.tip ?? false);
    // Belal 14.12.: Parks, Plätze & Co. nur mit Leben, nie als ruhiger Füller.
    final rest = inView.where((s) => !hot(s) && !(s.needsLife && !live(s))).toList();
    // Wechselnde Auswahl: die ruhigen/beliebten Orte rücken pro Takt weiter.
    if (widget.rotate && rest.length > 4) {
      final k = (_rot * 3) % rest.length;
      rest.setAll(0, [...rest.sublist(k), ...rest.sublist(0, k)]);
    }
    final pref = [for (final id in widget.prefer) ...inView.where((x) => x.id == id)];
    final ordered = [...pref, ...inView.where((x) => hot(x) && !pref.contains(x)), ...rest.where((x) => !pref.contains(x))];
    // Immer bis maxPins: die Karte zeigt dieselben Spots wie der Feed.
    final limit = widget.maxPins;
    final out = <LoclSpot>[];
    final me = widget.myPosition;
    // Ein Pin braucht ~120 x 70 pt (Text-Pille bzw. Bild-Kachel): so weit auseinander.
    final dLat = b == null ? 0.0006 : (b.northeast.latitude - b.southwest.latitude).abs() * (70 / size.height);
    // Text-Pillen sind bis ~200 pt breit: seitlich mehr Abstand, sonst stapeln sie sich.
    final dLng = b == null ? 0.0018 : (b.northeast.longitude - b.southwest.longitude).abs() * (170 / size.width);
    final missing = <LoclSpot>[];
    bool noPhoto(LoclSpot x) {
      if (live(x) || x.id == widget._hl || widget.pins[x.id]?.image != null) return false;
      // Orte aus dem Home immer zeigen (als Symbol-Punkt, bis das Foto da ist).
      if (pref.contains(x)) {
        if (missing.length < 12) missing.add(x);
        return false;
      }
      if (missing.length < 12) missing.add(x);
      return true;
    }

    if (widget.compact) {
      // Home: alle Orte aus dem Blatt, Auswahl immer dabei. Punkte dürfen
      // sich berühren, die Auswahl liegt per zIndex obenauf.
      // Belal 18.12.: Bei "In diesem Bereich suchen" (area) zählt nur der neue
      // Ausschnitt. Die alte Auswahl kam sonst weit weg wieder mit ins Blatt.
      final hl = area ? null : widget._hl;
      out.addAll([
        ...ordered.where((x) => x.id == hl),
        ...ordered.where((x) => x.id != hl),
      ].take(limit));
      if (hl != null && !out.any((x) => x.id == hl)) {
        final h = located.where((x) => x.id == hl).firstOrNull;
        if (h != null) out.insert(0, h);
      }
      _asDot = const {};
    } else if (b != null) {
      // Belal 15.12. nachts (Build 87): Titel dürfen sich NIE überlagern, der
      // ausgewählte Pin liegt vorne, und es sollen mehr als 3 Pins sein.
      // Darum echte Kästen in Bildschirm-Punkten statt grober Abstände:
      // ausgewählter Ort zuerst, dann die Orte aus dem Blatt. Passt die
      // Pille nicht, kommt der Ort als kleiner Punkt; passt auch der nicht,
      // fällt er weg. Die eigene Figur ("Du") ist immer ein Hindernis.
      final dots = <String>{};
      _placeBoxes(b, size, ordered, out, dots, limit: limit, noPhoto: noPhoto, pref: pref.toSet());
      _asDot = dots;
    } else {
      _asDot = const {};
      for (final s in ordered) {
        if (out.length >= limit) break;
        if (noPhoto(s)) continue;
        // Abstand in Bildschirmanteilen statt fester Meter: so überlappen sich
        // Kacheln in keiner Zoomstufe (Kachel ~50x60 pt auf ~400 pt Karte).
        // Punkt-Pins sind klein (~36 pt): brauchen weniger Abstand als Text-Pillen.
        bool big(LoclSpot x) => widget.pins[x.id] != null && (_isPhoto(widget.pins[x.id]!) || _isPill(widget.pins[x.id]));
        // Breite: Text-Pille ~170 pt, Kachel mit Zeile ~100 pt, Punkt ~40 pt;
        // Freunde-Figuren daneben machen den Pin breiter.
        double fx(LoclSpot x) {
          if (!big(x)) return 0.3;
          final w = _isPill(widget.pins[x.id]) ? 1.0 : 0.6;
          return _spotFriends(x).isEmpty ? w : w + 0.5;
        }

        double fy(LoclSpot x) => big(x) ? 1.0 : 0.6;
        // Orte aus dem Home stehen drauf, aber nie übereinander (Belal 14.12.):
        // liegt einer fast auf einem schon gesetzten Pin, fällt er weg.
        if (pref.contains(s)) {
          final onTop = out.any((o) =>
              (o.lat! - s.lat!).abs() < dLat * 0.7 * math.max(fy(o), fy(s)) && (o.lng! - s.lng!).abs() < dLng * 0.7 * math.max(fx(o), fx(s)));
          if (!onTop) out.add(s);
          continue;
        }
        final clash = out.any((o) => (o.lat! - s.lat!).abs() < dLat * math.max(fy(o), fy(s)) && (o.lng! - s.lng!).abs() < dLng * math.max(fx(o), fx(s))) ||
            // Nie über der eigenen Figur ("Du").
            (me != null && (me.$1 - s.lat!).abs() < dLat * fy(s) && (me.$2 - s.lng!).abs() < dLng * 0.5 * math.max(fx(s), 0.4));
        if (!clash) out.add(s);
      }
      // Belal 13.12.: immer 8-12 Sachen. Reicht es nicht, rücken ruhige
      // Punkte enger zusammen (sie sind klein und überdecken kaum etwas).
      if (out.length < math.min(8, limit)) {
        for (final s in ordered) {
          if (out.length >= math.min(10, limit)) break;
          if (out.contains(s) || live(s) || missing.contains(s) || noPhoto(s)) continue;
          final clash = out.any((o) => (o.lat! - s.lat!).abs() < dLat * 0.45 && (o.lng! - s.lng!).abs() < dLng * 0.22) ||
              (me != null && (me.$1 - s.lat!).abs() < dLat * 0.6 && (me.$2 - s.lng!).abs() < dLng * 0.2);
          if (!clash) out.add(s);
        }
      }
    }

    final mk = missing.map((x) => x.id).join(',');
    if (mk.isNotEmpty && mk != _missingKey && widget.onMissingImages != null) {
      _missingKey = mk;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onMissingImages!(missing);
      });
    }
    // Der hervorgehobene Spot ist immer zu sehen, auch wenn er sonst wegfiele.
    final hl = widget._hl;
    if (b == null && hl != null && !out.any((o) => o.id == hl)) {
      final h = located.where((x) => x.id == hl).firstOrNull;
      // Belal 14.12.: nur, wenn er im Ausschnitt liegt. Sonst rutschte nach
      // "Hier schauen" ein Ort aus der alten Gegend mit ins Karussell.
      if (h != null && (b == null || b.contains(gm.LatLng(h.lat!, h.lng!)))) {
        out.removeWhere((o) => (o.lat! - h.lat!).abs() < dLat && (o.lng! - h.lng!).abs() < dLng);
        out.add(h);
      }
    }
    return out;
  }

  Size? _viewSize;
  String _missingKey = '';
  Size get _size => _viewSize ?? MediaQuery.sizeOf(context);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (c.hasBoundedWidth && c.hasBoundedHeight) _viewSize = c.biggest;
        return _build(context);
      });

  Widget _build(BuildContext context) {
    final located = widget.spots.where((s) => s.lat != null && s.lng != null).toList();
    // Echte Karte auch ohne Orte (Belal 13.12.: die gezeichnete Grafik wirkte
    // wie ein Platzhalter). Gezeichnet nur ohne Google (Tests, Web).
    if (!SpotMap.useGoogle) {
      return _DrawnMap(spots: located.isEmpty ? widget.spots : located, onSpotTap: widget.onSpotTap);
    }
    final shown = _held ?? _visibleCached();
    // Wer die sichtbaren Pins kennt (Karussell unten), erfährt jede Änderung.
    final shownKey = shown.map((x) => x.id).join(',');
    if (_held == null && shownKey != _shownKey && _bounds != null) {
      _shownKey = shownKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onVisible?.call(shown);
      });
    }
    final center = widget.center;
    _ensureIcons(shown);
    if (!identical(shown, _warmFor)) _scheduleWarm(shown);
    final heat = _heatData(located);
    // Neue Pins, Auswahl, Stil oder Pin-Bilder: kurz aufwachen, neu festhalten.
    final scene = '$shownKey|${widget._hl}|${LoclTheme.dark.value}|$_iconGen|${widget.bubbles.length}|${widget.friends.length}|${_fadeIds.length}';
    if (scene != _sceneKey) {
      _sceneKey = scene;
      _shotStale = true;
      if (_ctrl != null) {
        if (widget.preview) _awake = true;
        _scheduleShot();
      }
    }
    final me = widget.myPosition;
    final map = gm.GoogleMap(
      initialCameraPosition: gm.CameraPosition(
        target: center != null ? gm.LatLng(center.$1, center.$2) : gm.LatLng(located.first.lat!, located.first.lng!),
        zoom: 14.5,
      ),
      style: LoclTheme.dark.value ? _darkStyle : _mapStyle,
      myLocationEnabled: false,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      buildingsEnabled: false,
      padding: widget.padding,
      onMapCreated: (c) {
        _ctrl = c;
        // Startposition für die Puls-Ebene, bis die erste Bewegung kommt.
        _cam.value ??= gm.CameraPosition(
          target: center != null ? gm.LatLng(center.$1, center.$2) : gm.LatLng(located.first.lat!, located.first.lng!),
          zoom: 14.5,
        );
        // Auf iOS setzt das SDK den Stil nach dem ersten Laden teils zurück:
        // deshalb nach dem Start noch einmal direkt setzen.
        _reapplyStyle(c);
        _autoFit(c);
        Future.delayed(const Duration(milliseconds: 400), _idle);
        // Stil wird bis 3 s nach dem Start nachgesetzt: erst danach festhalten.
        _scheduleShot(const Duration(milliseconds: 3300));
      },
      onCameraMove: (p) {
        _zoom = p.zoom;
        _cam.value = p;
        _movedSinceShot = true;
      },
      onCameraMoveStarted: () {
        _camSince = DateTime.now();
        _userMoving = DateTime.now().isAfter(_frozenUntil);
      },
      onCameraIdle: () {
        _camSince = null;
        _userMoving = false;
        _idle();
        // Große Karte: gleich nach der Fahrt festhalten (wenn niemand tippt),
        // dann ist das Standbild da, bevor jemand den Ort öffnet.
        if (_movedSinceShot || _shot == null) _scheduleShot(widget.preview ? null : const Duration(milliseconds: 250));
      },
      circles: {
        // Aktivitäten ohne Ort: weiche, pulsierende Fläche in ihrer Gegend.
        for (final b in widget.bubbles)
          gm.Circle(
            circleId: gm.CircleId('b_${b.id}'),
            center: gm.LatLng(b.lat, b.lng),
            radius: 280,
            fillColor: LoclColors.violet.withValues(alpha: 0.12),
            strokeColor: LoclColors.violet.withValues(alpha: 0.3),
            strokeWidth: 1,
            zIndex: 0,
          ),
        // Freunde mit geteiltem Standort: ruhiger Hof, weil nur ungefähr.
        for (final f in widget.friends)
          gm.Circle(
            circleId: gm.CircleId('f_${f.person.id}'),
            center: gm.LatLng(f.lat, f.lng),
            radius: 350,
            fillColor: LoclColors.pink.withValues(alpha: 0.07),
            strokeColor: LoclColors.pink.withValues(alpha: 0.25),
            strokeWidth: 1,
            zIndex: 0,
          ),
        // Puls, Atem-Hof und Neu-Ring malt jetzt die Puls-Ebene (_GlowPainter).
      },
      // Heatmap als weiche Fläche (wie eine Wärmekarte über der Stadt):
      // alle Spots mit Aktivität, nicht nur die mit Pin.
      heatmaps: {
        if (heat.isNotEmpty)
          gm.Heatmap(
            heatmapId: const gm.HeatmapId('heat'),
            data: heat,
            // iOS erlaubt größere Radien (Android max. 50): weicher, flächiger.
            radius: gm.HeatmapRadius.fromPixels(defaultTargetPlatform == TargetPlatform.iOS ? 80 : 50),
            opacity: 0.7,
            maxIntensity: 5,
            gradient: const gm.HeatmapGradient([
              gm.HeatmapGradientColor(Color(0x00B9A7FF), 0.0),
              gm.HeatmapGradientColor(Color(0x99B9A7FF), 0.08),
              gm.HeatmapGradientColor(Color(0xFFB9A7FF), 0.25),
              gm.HeatmapGradientColor(Color(0xFFE07BA0), 0.55),
              gm.HeatmapGradientColor(Color(0xFFC8466E), 0.8),
              gm.HeatmapGradientColor(Color(0xFFFF8A5B), 1.0),
            ]),
          ),
      },
      markers: {
        for (final s in shown)
          if (_readyToShow(s))
            // Fehlt das Symbol im neuen Zustand noch, das alte zeigen (kein Aufblitzen).
            if (_pinIcons['${s.id}|${s.name}|${_pd(s.id, s).key}|${s.id == widget._hl}'] ??
                    _pinIcons['${s.id}|${s.name}|${_pd(s.id, s).key}|${s.id != widget._hl}']
                case final icon?)
              gm.Marker(
                markerId: gm.MarkerId(s.id),
                position: gm.LatLng(s.lat!, s.lng!),
                icon: icon,
                alpha: _alpha(s.id),
                anchor: const Offset(0.5, 1),
                zIndexInt:
                    s.id == widget._hl ? 11 : 2 + ((widget.pins[s.id]?.friends.isNotEmpty ?? false) ? 2 : 0) + ((widget.pins[s.id]?.count ?? 0) > 0 ? 1 : 0),
                onTap: () => widget.onSpotTap(s),
              ),
        // Neu-Schild über dem Pin, 3 s lang.
        for (final s in shown)
          if (_readyToShow(s) && (_popUntil[s.id]?.isAfter(DateTime.now()) ?? false))
            if (_popIcons[_popText[s.id] ?? ''] case final icon?)
              gm.Marker(
                markerId: gm.MarkerId('new_${s.id}'),
                position: gm.LatLng(s.lat! + _mPerPx(s.lat!) * (_topUp(_shape(s)) + 6) / 111320, s.lng!),
                icon: icon,
                anchor: const Offset(0.5, 1),
                zIndexInt: 12,
                consumeTapEvents: true,
                onTap: () => widget.onSpotTap(s),
              ),
        for (final b in widget.bubbles)
          if (_bubbleIcons[b.label] case final icon?)
            gm.Marker(
              markerId: gm.MarkerId('b_${b.id}'),
              position: gm.LatLng(b.lat, b.lng),
              icon: icon,
              anchor: const Offset(0.5, 0.5),
              zIndexInt: 1,
              onTap: b.onTap,
            ),
        // Freunde am Ort: Figur links (und rechts) neben dem Pin, wie im Entwurf.
        for (final s in shown)
          if (_readyToShow(s))
            for (final (i, p) in _spotFriends(s).indexed)
              if (_friendIcons[_fk(p)] case final icon?)
                gm.Marker(
                  markerId: gm.MarkerId('sf_${s.id}_${p.id}'),
                  position: gm.LatLng(s.lat!,
                      s.lng! + (i == 0 ? -1 : 1) * _mPerPx(s.lat!) * (_isPill(_shape(s)) ? 80 : 44) / (111320 * math.cos(s.lat! * math.pi / 180))),
                  icon: icon,
                  alpha: _alpha(s.id),
                  anchor: const Offset(0.5, 1),
                  zIndexInt: 7,
                  onTap: widget.onFriendTap == null ? null : () => widget.onFriendTap!(p),
                ),
        for (final f in widget.friends)
          if (_friendIcons[_fk(f.person)] case final icon?)
            gm.Marker(
              markerId: gm.MarkerId('f_${f.person.id}'),
              position: gm.LatLng(f.lat, f.lng),
              icon: icon,
              anchor: const Offset(0.5, 56 / 84),
              zIndexInt: 8,
              onTap: widget.onFriendTap == null ? null : () => widget.onFriendTap!(f.person),
            ),
        if (me != null && _meIcon != null)
          gm.Marker(
            markerId: const gm.MarkerId('_me'),
            position: gm.LatLng(me.$1, me.$2),
            icon: _meIcon!,
            anchor: const Offset(0.5, 56 / 84),
            zIndexInt: 10,
          ),
      },
    );
    // Neue Gegend lädt erst auf Knopfdruck (Belal 12.12. spät).
    // Immer derselbe Baum (Stack > Positioned.fill > GoogleMap): sonst baut
    // Flutter die Karte neu, sobald der Knopf erscheint, und sie springt
    // auf den Startpunkt zurück.
    final glows = [
      for (final s in shown)
        if (_readyToShow(s) &&
            (widget.compact || (widget.pins[s.id]?.pulse ?? 0) > 0 || (_popUntil[s.id]?.isAfter(DateTime.now()) ?? false)) &&
            // Die ausgewählte Pille im Home ist schon groß genug, kein Hof darüber.
            !(widget.compact && s.id == widget._hl))
          _glow(s, _shape(s)),
    ];
    final shown2 = _withShot(context, map, glows);
    if (!widget.searchButton) return shown2;
    return Stack(children: [
      Positioned.fill(child: shown2),
      Positioned(
        // Belal 14.12.: nicht mitten in der Karte, sondern direkt unter dem Ticker.
        // Belal 16.12. nachts: der Knopf verdeckte die Filter-Chips. Jetzt
        // mit Abstand darunter.
        top: widget.padding.top + 10,
        left: 0,
        right: 0,
        child: Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: _outside
                ? _OutsideHint(onBack: _backToRegion)
                : _pending == null
                ? const SizedBox.shrink()
                : Semantics(
                    button: true,
                    label: 'In diesem Bereich suchen',
                    excludeSemantics: true,
                    child: Pressable(
                      onTap: _searchHere,
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: LoclColors.ink,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: const [BoxShadow(color: Color(0x33111111), blurRadius: 14, offset: Offset(0, 6))],
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (_loadingArea)
                            SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: LoclColors.white))
                          else
                            Icon(Icons.refresh_rounded, size: 18, color: LoclColors.white),
                          const SizedBox(width: 6),
                          Text('In diesem Bereich suchen', style: LoclType.textStrong.copyWith(fontSize: 14, color: LoclColors.white)),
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

/// "Hier ist dale noch nicht" auf der großen Karte (Belal 15.12.).
class _OutsideHint extends StatelessWidget {
  const _OutsideHint({required this.onBack});
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: BoxDecoration(
          color: LoclColors.card,
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [BoxShadow(color: Color(0x26111111), blurRadius: 24, offset: Offset(0, 10))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Hier ist dale noch nicht.', textAlign: TextAlign.center, style: LoclType.heading.copyWith(fontSize: 19)),
          const SizedBox(height: 6),
          Text(
            'Bisher nur in und um ${Regions.preview.name}. Hier laden wir nichts, bis wir starten.',
            textAlign: TextAlign.center,
            style: LoclType.meta.copyWith(color: LoclColors.grey, height: 1.4),
          ),
          const SizedBox(height: 12),
          LoclButton(label: 'Zurück nach ${Regions.preview.name}', expand: true, height: 44, onPressed: onBack),
        ]),
      );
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
            child: highlight ? DaleIcon(DaleIcons.place, size: 20, color: spot.mood.onColor) : null,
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

/// Symbol pro Kategorie (für Pins ohne Bild).
IconData categoryIcon(String category) => switch (category) {
      'cafe' => DaleIcons.cafe,
      'food' => DaleIcons.food,
      'bar' => DaleIcons.bar,
      'nightlife' => DaleIcons.nightlife,
      'outdoor' => DaleIcons.outdoor,
      'culture' => DaleIcons.culture,
      'sport' => DaleIcons.sport,
      'shopping' => DaleIcons.shopping,
      _ => DaleIcons.place,
    };

/// Symbol für einen Ort nach seiner feinen Art (OSM "kind_label"), sonst
/// nach der groben Kategorie. Belal 16.12. nachts: "Warum ist bei den Spots
/// immer der Tannenbaum?" Olympiaturm, Theresienwiese & Co. hängen in
/// "Draußen", bekommen jetzt aber ihr eigenes Bild.
IconData spotIcon(LoclSpot s) {
  final t = '${s.info?.typeLabel ?? ''} ${s.info?.type ?? ''}'.toLowerCase();
  bool has(String re) => RegExp(re).hasMatch(t);
  if (t.trim().isEmpty) return categoryIcon(s.category);
  if (has(r'aussicht|turm|tower|viewpoint')) return Icons.cell_tower_rounded;
  if (has(r'theater|theatre|\boper|kabarett|comedy')) return Icons.theater_comedy_rounded;
  if (has(r'museum')) return Icons.museum_rounded;
  if (has(r'galerie|gallery')) return Icons.palette_rounded;
  if (has(r'kino|cinema|movie')) return Icons.movie_rounded;
  if (has(r'jazz|livemusik|konzert|philharmon')) return Icons.music_note_rounded;
  if (has(r'club|night')) return DaleIcons.nightlife;
  if (has(r'bad\b|freibad|hallenbad|schwimm|swimming|\bsee\b|strand|beach')) return Icons.pool_rounded;
  if (has(r'biergarten|beer_garden|kneipe|\bpub\b|brauerei')) return Icons.sports_bar_rounded;
  if (has(r'rooftop|cocktail|wein|wine')) return Icons.local_bar_rounded;
  if (has(r'eisdiele|ice_cream|gelato')) return Icons.icecream_rounded;
  if (has(r'bäckerei|baeckerei|bakery|konditor')) return Icons.bakery_dining_rounded;
  if (has(r'rösterei|roaster')) return DaleIcons.cafe;
  if (has(r'pizz')) return Icons.local_pizza_rounded;
  if (has(r'sushi|ramen|japan|korea|vietnam|thai|chines|asiat')) return Icons.ramen_dining_rounded;
  if (has(r'burger|steak|amerikan')) return Icons.lunch_dining_rounded;
  if (has(r'kletter|boulder|climbing')) return Icons.terrain_rounded;
  if (has(r'fitness|gym|yoga')) return Icons.fitness_center_rounded;
  if (has(r'surf')) return Icons.surfing_rounded;
  if (has(r'eisbahn|eislauf|ice_rink')) return Icons.ice_skating_rounded;
  if (has(r'markt|market')) return Icons.storefront_rounded;
  if (has(r'platz|square|wiese')) return Icons.location_city_rounded;
  if (has(r'kirche|dom\b|church|kapelle')) return Icons.church_rounded;
  if (has(r'sehensw|attraction|denkmal|monument|schloss|tor\b')) return Icons.account_balance_rounded;
  if (has(r'kulturzentrum')) return DaleIcons.culture;
  return categoryIcon(s.category);
}

/// dale-Symbol auf die Leinwand: erst der weiche Fleck, dann die Form.
void paintDaleIcon(Canvas canvas, IconData icon, Offset center, double size, Color color) {
  final back = DaleIcons.backOf(icon);
  for (final (i, c) in [if (back != null) (back, daleAccent(color)), (icon, color)]) {
    final tp = TextPainter(
      text: TextSpan(text: String.fromCharCode(i.codePoint), style: TextStyle(fontSize: size, fontFamily: i.fontFamily, package: i.fontPackage, color: c)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }
}


/// Ein pulsierender Ort für [_GlowPainter].
class _GlowItem {
  const _GlowItem({
    required this.lat,
    required this.lng,
    required this.body,
    required this.color,
    required this.strength,
    required this.period,
    required this.offset,
    required this.ripple,
    required this.pop,
  });
  final double lat, lng;

  /// Umriss des Pins in Bildschirm-Punkten, relativ zur Pin-Spitze.
  final RRect body;
  final Color color;
  final double strength, period, offset;
  final bool ripple, pop;
}

/// Puls der Karte (Belal 17.12.): weicher Atem-Hof um jeden Pin, feine
/// Wellen an belebten Orten und ein kräftiger Doppelring bei Neuem. Läuft
/// mit 60 Bildern pro Sekunde in Flutter über der nativen Karte und rechnet
/// die Lage der Pins selbst aus der Kamera (Web-Mercator, 256 pt je Kachel).
class _GlowPainter extends CustomPainter {
  _GlowPainter({required this.items, required this.anim, required this.cam, required this.padding, required this.dark})
      : super(repaint: Listenable.merge([anim, cam]));
  final List<_GlowItem> items;
  final AnimationController anim;
  final ValueNotifier<gm.CameraPosition?> cam;
  final EdgeInsets padding;
  final bool dark;

  static Offset _world(double lat, double lng, double scale) {
    final r = math.sin(lat.clamp(-85.0, 85.0) * math.pi / 180);
    return Offset((lng + 180) / 360 * scale, (0.5 - math.log((1 + r) / (1 - r)) / (4 * math.pi)) * scale);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = cam.value;
    if (c == null) return;
    final scale = 256 * math.pow(2, c.zoom).toDouble();
    final t0 = _world(c.target.latitude, c.target.longitude, scale);
    // Die Kamera zielt auf die Mitte des freien Bereichs (Karten-Padding).
    final mid = Offset(padding.left + (size.width - padding.left - padding.right) / 2,
        padding.top + (size.height - padding.top - padding.bottom) / 2);
    final rot = -c.bearing * math.pi / 180;
    final cs = math.cos(rot), sn = math.sin(rot);
    // Zeit in Sekunden innerhalb des 36-s-Umlaufs (teilbar durch alle Takte).
    final t = anim.value * 36;
    final screen = Offset.zero & size;
    for (final g in items) {
      final d = _world(g.lat, g.lng, scale) - t0;
      final tip = mid + Offset(d.dx * cs - d.dy * sn, d.dx * sn + d.dy * cs);
      final body = g.body.shift(tip);
      if (!screen.inflate(80).overlaps(body.outerRect)) continue;
      // Atem: sanfte Sinuskurve, je Ort versetzt.
      final ph = (t / g.period + g.offset) % 1.0;
      final b = 0.5 - 0.5 * math.cos(2 * math.pi * ph);
      final base = (dark ? 0.30 : 0.24) + 0.22 * g.strength;
      // Weicher Schein außen um den Pin (Unschärfe auf der GPU).
      final halo = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7 + 4 * b
        ..color = g.color.withValues(alpha: base * (0.55 + 0.45 * b))
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 + 3 * b);
      canvas.drawRRect(body.inflate(4 + 3 * b + 3 * g.strength), halo);
      // Feine Welle: wandert nach außen und verblasst (ease-out).
      if (g.ripple) _ring(canvas, body, (t / (g.period * 0.9) + g.offset) % 1.0, g.color, 0.55 + 0.3 * g.strength, 26 + 10 * g.strength, 1.4);
      // Neues am Ort: zwei kräftige Ringe kurz hintereinander.
      if (g.pop) {
        final p = (t / 1.1) % 1.0;
        _ring(canvas, body, p, g.color, 0.95, 44, 2.6);
        _ring(canvas, body, (p + 0.5) % 1.0, g.color, 0.75, 44, 2.0);
      }
    }
  }

  void _ring(Canvas canvas, RRect body, double p, Color color, double alpha, double reach, double width) {
    final e = 1 - math.pow(1 - p, 3).toDouble();
    final fade = (1 - p) * (1 - p);
    canvas.drawRRect(
      body.inflate(3 + reach * e),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * (1 - 0.5 * p)
        ..color = color.withValues(alpha: alpha * fade),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) => !identical(old.items, items) || old.padding != padding || old.dark != dark;
}

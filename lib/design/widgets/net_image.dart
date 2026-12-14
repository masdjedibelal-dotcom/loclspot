import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../locl_colors.dart';

/// Netzbild mit Cache auf dem Gerät und sanftem Einblenden. Solange es lädt,
/// liegt ein ruhiger Schimmer darunter, damit nichts "nachploppt".
class NetImage extends StatelessWidget {
  const NetImage(this.url, {super.key, this.fit, this.width, this.height, this.alignment = Alignment.center, this.errorBuilder, this.shimmer = true});

  /// Für Bildwechsel über einem anderen Bild: ohne Lade-Schimmer.
  final bool shimmer;

  /// Zum Vorladen (precacheImage) mit demselben Cache.
  static ImageProvider provider(String url) => CachedNetworkImageProvider(url);
  final String url;
  final BoxFit? fit;
  final double? width;
  final double? height;
  final Alignment alignment;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) => width != null && height != null ? _image(context, const BoxConstraints()) : LayoutBuilder(builder: _image);

  Widget _image(BuildContext context, BoxConstraints c) {
    // Nur so groß dekodieren, wie das Bild angezeigt wird (Fotos kommen
    // mit 1280 px+). Spart Speicher und macht das Scrollen flüssig.
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final w = width ?? (c.hasBoundedWidth ? c.maxWidth : null);
    final h = height ?? (c.hasBoundedHeight ? c.maxHeight : null);
    final side = [if (w != null && w.isFinite) w, if (h != null && h.isFinite) h];
    // Bei "cover" bestimmt die größere Seite; Breite reicht als Grenze.
    final target = side.isEmpty ? null : (side.reduce((a, b) => a > b ? a : b) * dpr).round().clamp(64, 2000);
    return CachedNetworkImage(
      imageUrl: url,
      fit: fit,
      width: width,
      height: height,
      alignment: alignment,
      memCacheWidth: target,
      fadeInDuration: const Duration(milliseconds: 180),
      fadeOutDuration: Duration.zero,
      placeholder: (_, __) => shimmer ? const Shimmer() : const SizedBox.shrink(),
      errorWidget: (c, _, e) => errorBuilder?.call(c, e, null) ?? const SizedBox(),
    );
  }
}

/// Ruhiger Lade-Schimmer (Skeleton). Ohne Kind füllt er die Fläche.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, this.child, this.radius = 0});
  final Widget? child;
  final double radius;
  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = LoclColors.ink.withValues(alpha: 0.06);
    final hi = LoclColors.ink.withValues(alpha: 0.11);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          gradient: LinearGradient(
            begin: Alignment(-1.6 + 3.2 * _c.value, -0.3),
            end: Alignment(-0.6 + 3.2 * _c.value, 0.3),
            colors: [base, hi, base],
          ),
        ),
        child: widget.child ?? const SizedBox.expand(),
      ),
    );
  }
}

/// Platzhalter-Block für Skeleton-Listen.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height = 16, this.radius = 10});
  final double? width;
  final double height;
  final double radius;
  @override
  Widget build(BuildContext context) => SizedBox(width: width, height: height, child: Shimmer(radius: radius));
}

/// Skeleton für Listen (Personen, Chats, Orte): Kreis/Kachel + zwei Zeilen.
/// Statt Lade-Kreisel überall, wo eine Liste nachlädt (Belal 13.12.).
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 6, this.square = false, this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 0)});
  final int count;

  /// Kachel statt Kreis (Orte, Listen).
  final bool square;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(children: [
                SkeletonBox(width: square ? 56 : 44, height: square ? 56 : 44, radius: square ? 14 : 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SkeletonBox(width: 120.0 + (i % 3) * 30, height: 13, radius: 6),
                    const SizedBox(height: 8),
                    SkeletonBox(width: 80.0 + (i % 2) * 40, height: 10, radius: 5),
                  ]),
                ),
              ]),
            ),
        ]),
      );
}

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../locl_colors.dart';

/// Netzbild mit Cache auf dem Gerät und sanftem Einblenden. Solange es lädt,
/// liegt ein ruhiger Schimmer darunter, damit nichts "nachploppt".
class NetImage extends StatelessWidget {
  const NetImage(this.url, {super.key, this.fit, this.width, this.height, this.alignment = Alignment.center, this.errorBuilder});
  final String url;
  final BoxFit? fit;
  final double? width;
  final double? height;
  final Alignment alignment;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) => CachedNetworkImage(
        imageUrl: url,
        fit: fit,
        width: width,
        height: height,
        alignment: alignment,
        fadeInDuration: const Duration(milliseconds: 180),
        fadeOutDuration: Duration.zero,
        placeholder: (_, __) => const Shimmer(),
        errorWidget: (c, _, e) => errorBuilder?.call(c, e, null) ?? const SizedBox(),
      );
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

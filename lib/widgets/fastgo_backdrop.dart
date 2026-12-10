import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/fastgo_colors.dart';

/// The login background, reused behind every screen of the app:
/// orange → rust → dark brown gradient, the staggered white dot pattern on
/// the upper half and three soft white circles.
///
/// It is applied once per route by [FastGoPageTransitionsBuilder], so
/// screens keep a transparent [Scaffold] and never paint their own
/// background.
class FastGoBackdrop extends StatelessWidget {
  final Widget child;

  const FastGoBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    if (Theme.of(context).brightness == Brightness.light) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFDFC8), Color(0xFFFAF5EF), Color(0xFFFAF5EF)],
              stops: [0, .27, 1],
            ),
          ),
          child: child,
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.0, 0.48, 1.0],
                colors: [
                  FastGoColors.gradientTop,
                  FastGoColors.gradientMiddle,
                  FastGoColors.gradientBottom,
                ],
              ),
            ),
            child: const RepaintBoundary(
              child: CustomPaint(painter: FastGoPatternPainter()),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Keep the existing order experience independent from shopping themes.
class FastGoLegacySurface extends StatelessWidget {
  const FastGoLegacySurface({
    super.key,
    required this.theme,
    required this.child,
  });
  final ThemeData theme;
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: theme,
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: FastGoBackdrop(child: child),
    ),
  );
}

/// The login dot grid (and its two soft circles), faded out toward the
/// middle so it never sits behind dense content. Public so sheets that
/// float over the backdrop can repeat it on their own surface.
class FastGoPatternPainter extends CustomPainter {
  final double alpha;
  final double coverage;
  final bool circles;

  const FastGoPatternPainter({
    this.alpha = 0.13,
    this.coverage = 0.5,
    this.circles = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const spacing = 24.0;
    const radius = 2.5;
    final patternHeight = size.height * coverage;
    final dot = Paint();
    for (var y = 0.0; y < patternHeight; y += spacing) {
      final progress = (y / patternHeight).clamp(0.0, 1.0);
      final fade = progress < 0.5 ? 1.0 : (1.0 - (progress - 0.5) / 0.5);
      dot.color = Colors.white.withValues(alpha: alpha * fade);
      final row = (y / spacing).round();
      final offset = row.isOdd ? spacing / 2 : 0.0;
      for (var x = 0.0; x < size.width + spacing; x += spacing) {
        canvas.drawCircle(Offset(x + offset, y), radius, dot);
      }
    }

    if (!circles) return;
    final soft = Paint()..color = Colors.white.withValues(alpha: 0.08);
    final h = patternHeight;
    canvas.drawCircle(Offset(size.width * 0.15, h * 0.15), 90, soft);
    canvas.drawCircle(Offset(size.width * 0.88, h * 0.2), 70, soft);
  }

  @override
  bool shouldRepaint(covariant FastGoPatternPainter oldDelegate) =>
      oldDelegate.alpha != alpha ||
      oldDelegate.coverage != coverage ||
      oldDelegate.circles != circles;
}

/// Wraps any platform page transition so every pushed route is painted on
/// top of [FastGoBackdrop]. Routes stay opaque during the transition, which
/// avoids two screens showing through each other.
class FastGoPageTransitionsBuilder extends PageTransitionsBuilder {
  final PageTransitionsBuilder inner;

  const FastGoPageTransitionsBuilder(this.inner);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return inner.buildTransitions<T>(
      route,
      context,
      animation,
      secondaryAnimation,
      FastGoBackdrop(child: child),
    );
  }
}

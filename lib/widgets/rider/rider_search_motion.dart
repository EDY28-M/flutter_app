import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/fastgo_colors.dart';
import 'rider_type.dart';

/// A small, indeterminate search indicator. It never represents a percentage
/// of orders found or actual server-side search progress.
class RiderSearchMotion extends StatefulWidget {
  const RiderSearchMotion({super.key, required this.active});

  final bool active;

  @override
  State<RiderSearchMotion> createState() => _RiderSearchMotionState();
}

class _RiderSearchMotionState extends State<RiderSearchMotion>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _phase = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );

  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  void _sync() {
    final run =
        widget.active &&
        _foreground &&
        TickerMode.valuesOf(context).enabled &&
        !AppMotion.reduceMotion(context);
    if (run && !_phase.isAnimating) {
      _phase.repeat();
    } else if (!run && _phase.isAnimating) {
      _phase.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant RiderSearchMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    final enabled = widget.active && !AppMotion.reduceMotion(context);
    final compact =
        MediaQuery.sizeOf(context).width < 350 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ThinkingTitle(
                    phase: _phase,
                    active: widget.active,
                    animate: enabled,
                    size: compact ? 23 : 28,
                  ),
                  const SizedBox(height: 9),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 204),
                    child: Text(
                      widget.active
                          ? 'Te avisaremos cuando llegue una nueva solicitud.'
                          : 'Actualiza para volver a consultar los pedidos.',
                      style: RiderType.text(
                        12,
                        color: c.textSecondary,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(
                  key: const ValueKey('rider-search-scanner'),
                  size: Size.square(compact ? 60 : 80),
                  painter: _SearchPainter(
                    phase: _phase,
                    colors: c,
                    animate: enabled,
                    rail: false,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 19),
        ExcludeSemantics(
          child: RepaintBoundary(
            child: CustomPaint(
              key: const ValueKey('rider-search-rail'),
              size: const Size(double.infinity, 3),
              painter: _SearchPainter(
                phase: _phase,
                colors: c,
                animate: enabled,
                rail: true,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Only the status glyphs animate; their bounds and accessibility label stay fixed.
class _ThinkingTitle extends StatelessWidget {
  const _ThinkingTitle({
    required this.phase,
    required this.active,
    required this.animate,
    required this.size,
  });

  final Animation<double> phase;
  final bool active, animate;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    final style = RiderType.title(size, height: 1.06, color: c.text);
    if (!active) {
      return Text(
        'Búsqueda\nen pausa',
        style: style,
        semanticsLabel: 'Búsqueda en pausa',
      );
    }
    // Neutral gray, readable even at the brightest point on a white surface.
    final base = Color.lerp(c.text, c.surfaceRaised, .48)!;
    if (!animate) {
      return Text(
        'Buscando\npedidos...',
        style: style.copyWith(color: base),
        semanticsLabel: 'Buscando pedidos',
      );
    }
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: phase,
        builder: (context, _) {
          final t = phase.value;
          final breathing = (1 - math.cos(t * 2 * math.pi)) / 2;
          final gray = Color.lerp(base, c.surfaceRaised, .09 * breathing)!;
          final bright = Color.lerp(gray, c.surfaceRaised, .045)!;
          final highlight = Color.lerp(c.text, gray, .48)!;
          final sweep = -1.8 + 3.6 * t;
          return ShaderMask(
            key: const ValueKey('rider-thinking-shimmer'),
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment(sweep - .72, 0),
              end: Alignment(sweep + .72, 0),
              colors: [gray, bright, highlight, bright, gray],
              stops: const [0, .22, .5, .78, 1],
            ).createShader(bounds),
            child: Text.rich(
              TextSpan(
                text: 'Buscando\npedidos',
                children: [
                  for (var i = 0; i < 3; i++)
                    TextSpan(
                      text: '.',
                      style: TextStyle(
                        color: Colors.white.withValues(
                          alpha:
                              .48 +
                              .52 *
                                  (1 - math.cos((t - i * .10) * 2 * math.pi)) /
                                  2,
                        ),
                      ),
                    ),
                ],
              ),
              style: style.copyWith(color: Colors.white),
              semanticsLabel: 'Buscando pedidos',
            ),
          );
        },
      ),
    );
  }
}

class _SearchPainter extends CustomPainter {
  _SearchPainter({
    required this.phase,
    required this.colors,
    required this.animate,
    required this.rail,
  }) : super(repaint: animate ? phase : null);

  final Animation<double> phase;
  final FastGoColors colors;
  final bool animate, rail;

  @override
  void paint(Canvas canvas, Size size) {
    final t = animate ? phase.value : .5;
    final ink = colors.accent;
    if (rail) {
      const count = 12;
      const gap = 4.0;
      final width = math.max(0.0, (size.width - gap * (count - 1)) / count);
      for (var i = 0; i < count; i++) {
        final p = (t - i * .045 + 1) % 1;
        final alpha = animate && p < .34
            ? .72 * math.pow(math.sin(math.pi * p / .34), 2).toDouble()
            : 0.0;
        final rect = Rect.fromLTWH(i * (width + gap), 0, width, size.height);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2)),
          Paint()..color = Color.lerp(colors.line, ink, alpha)!,
        );
      }
      return;
    }

    canvas.save();
    canvas.scale(size.width / 80, size.height / 80);
    final outline = Paint()
      ..color = colors.lineStrong
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final paper = RRect.fromRectAndRadius(
      const Rect.fromLTWH(21, 17, 38, 47),
      const Radius.circular(8),
    );
    canvas.drawRRect(paper, Paint()..color = colors.surfaceRaised);
    canvas.drawRRect(paper, outline);
    final textLine = Paint()
      ..color = colors.lineStrong
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final line in const [
      (Offset(30, 29), Offset(50, 29)),
      (Offset(30, 37), Offset(44, 37)),
      (Offset(30, 52), Offset(50, 52)),
    ]) {
      canvas.drawLine(line.$1, line.$2, textLine);
    }
    final frame = RRect.fromRectAndRadius(
      const Rect.fromLTWH(12, 8, 56, 64),
      const Radius.circular(12),
    );
    canvas.drawRRect(
      frame,
      Paint()
        ..color = colors.line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final corners = Path()
      ..moveTo(12, 26)
      ..lineTo(12, 20)
      ..quadraticBezierTo(12, 8, 24, 8)
      ..lineTo(30, 8)
      ..moveTo(50, 8)
      ..lineTo(56, 8)
      ..quadraticBezierTo(68, 8, 68, 20)
      ..lineTo(68, 26)
      ..moveTo(68, 54)
      ..lineTo(68, 60)
      ..quadraticBezierTo(68, 72, 56, 72)
      ..lineTo(50, 72)
      ..moveTo(30, 72)
      ..lineTo(24, 72)
      ..quadraticBezierTo(12, 72, 12, 60)
      ..lineTo(12, 54);
    final pulse = animate ? .48 + .40 * math.sin(math.pi * t) : .85;
    canvas.drawPath(
      corners,
      Paint()
        ..color = ink.withValues(alpha: pulse)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.7
        ..strokeCap = StrokeCap.round,
    );
    // Ease in and out at each end; the receipt and text stay completely still.
    final travel = (1 - math.cos(t * math.pi * 2)) / 2;
    final y = 27 + 33 * travel;
    canvas.save();
    canvas.clipRRect(frame);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(17, y - 12, 46, 12),
        const Radius.circular(3),
      ),
      Paint()..color = ink.withValues(alpha: .07),
    );
    canvas.drawLine(
      Offset(17, y),
      Offset(63, y),
      Paint()
        ..color = ink.withValues(alpha: pulse)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      Offset(17, y),
      2,
      Paint()..color = ink.withValues(alpha: pulse),
    );
    canvas.drawCircle(
      Offset(63, y),
      2,
      Paint()..color = ink.withValues(alpha: pulse),
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SearchPainter oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.animate != animate ||
      oldDelegate.phase != phase ||
      oldDelegate.rail != rail;
}

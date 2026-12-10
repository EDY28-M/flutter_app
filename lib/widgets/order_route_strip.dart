import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../utils/order_status.dart';

/// Store → home strip that shows how far an order has gone, driven only by
/// its status (no GPS): the yellow line fills step by step, the store
/// tile pulses while it prepares and the rider marker rides with a bit of
/// wind once the order is on its way.
class OrderRouteStrip extends StatefulWidget {
  /// Tracker step, 0-4 (see [trackingStep]).
  final int step;
  final double height;

  const OrderRouteStrip({super.key, required this.step, this.height = 40});

  @override
  State<OrderRouteStrip> createState() => _OrderRouteStripState();
}

class _OrderRouteStripState extends State<OrderRouteStrip>
    with TickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );
  late final AnimationController _fill = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final CurvedAnimation _fillCurve = CurvedAnimation(
    parent: _fill,
    curve: Curves.easeOutCubic,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant OrderRouteStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.step != widget.step) _syncMotion(restartFill: true);
  }

  void _syncMotion({bool restartFill = false}) {
    final reduce = AppMotion.reduceMotion(context);
    final idle = widget.step >= 4;
    if (reduce || idle) {
      _loop.stop();
      _loop.value = 0;
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
    if (reduce) {
      _fill.value = 1;
    } else if (restartFill || _fill.value == 0) {
      _fill.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    _fillCurve.dispose();
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.step.clamp(0, 4);
    return Semantics(
      label: 'Estado del pedido: ${trackingLabels[step]}',
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: CustomPaint(
          painter: _RoutePainter(
            loop: _loop,
            fill: _fillCurve,
            step: step,
          ),
        ),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  final Animation<double> loop;
  final Animation<double> fill;
  final int step;

  _RoutePainter({required this.loop, required this.fill, required this.step})
    : super(repaint: Listenable.merge([loop, fill]));

  static const _orange = Color(0xFFEC5B13);
  static const _yellow = Color(0xFFFFD700);
  static const _brown = Color(0xFF221610);
  static const _progress = [0.0, 0.14, 0.32, 0.62, 1.0];

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.height / 40;
    final y = size.height * 0.65;
    final x0 = 7 * k;
    final xN = size.width - 8 * k;
    final t = loop.value;
    final moving = step == 3;
    final p = _progress[step] * fill.value;
    final px = x0 + (xN - x0) * p;

    // Dashed road, flowing toward the store while the order moves.
    final dash = Paint()
      ..color = Colors.white.withValues(alpha: .35)
      ..strokeWidth = 2 * k;
    final period = 10 * k;
    final shift = moving ? (t * 2 % 1) * period : 0.0;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(x0, 0, xN, size.height));
    for (var x = x0 - shift; x < xN; x += period) {
      canvas.drawLine(Offset(x, y), Offset(x + 6 * k, y), dash);
    }
    canvas.restore();

    // Travelled part.
    if (px > x0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x0, y - 2 * k, px, y + 2 * k),
          Radius.circular(2 * k),
        ),
        Paint()..color = _yellow,
      );
    }

    // Destination.
    if (step == 4) {
      canvas.drawCircle(
        Offset(xN, y),
        12 * k,
        Paint()..color = _yellow.withValues(alpha: .25),
      );
    }
    canvas.drawCircle(Offset(xN, y), 8 * k, Paint()..color = _brown);
    canvas.drawCircle(Offset(xN, y), 5 * k, Paint()..color = _yellow);

    // Store tile, pulsing while the store has the order.
    final storePulse = step < 3 && loop.isAnimating;
    if (storePulse) _pulse(canvas, Offset(x0, y), 9 * k, t);
    final tile = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(x0, y), width: 14 * k, height: 14 * k),
      Radius.circular(4 * k),
    );
    canvas.drawRRect(tile, Paint()..color = _orange);
    canvas.drawRRect(
      tile.deflate(k),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * k,
    );

    if (!moving) return;

    // Wind streaks behind the rider.
    final wind = Paint()
      ..color = _yellow
      ..strokeWidth = 2 * k
      ..strokeCap = StrokeCap.round;
    const lines = [(-7.0, 12.0, 0.0), (-1.0, 16.0, .33), (5.0, 10.0, .66)];
    for (final (dy, length, delay) in lines) {
      final phase = (t * 2 + delay) % 1;
      final alpha = phase < .3 ? phase / .3 * .9 : .9 * (1 - (phase - .3) / .7);
      wind.color = _yellow.withValues(alpha: alpha.clamp(0.0, 1.0));
      final start = px - 18 * k - phase * 22 * k;
      canvas.drawLine(
        Offset(start - length * k, y + dy * k),
        Offset(start, y + dy * k),
        wind,
      );
    }

    // Rider marker with a small bob.
    final bob = math.sin(t * math.pi * 8) * 2 * k;
    final rider = Offset(px, y - bob.abs());
    _pulse(canvas, rider, 12 * k, t);
    canvas.drawCircle(rider, 12 * k, Paint()..color = _orange);
    canvas.drawCircle(rider, 6 * k, Paint()..color = Colors.white);
  }

  void _pulse(Canvas canvas, Offset center, double radius, double t) {
    final phase = t;
    final scale = .6 + 1.8 * phase;
    canvas.drawCircle(
      center,
      radius * scale,
      Paint()..color = _yellow.withValues(alpha: .45 * (1 - phase)),
    );
  }

  @override
  bool shouldRepaint(covariant _RoutePainter oldDelegate) =>
      oldDelegate.step != step;
}

/// Small yellow dot that breathes, next to live statuses ("En camino").
class FastGoBlinkDot extends StatefulWidget {
  final Color color;

  const FastGoBlinkDot({super.key, this.color = const Color(0xFFFFD700)});

  @override
  State<FastGoBlinkDot> createState() => _FastGoBlinkDotState();
}

class _FastGoBlinkDotState extends State<FastGoBlinkDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  late final Animation<double> _opacity = Tween<double>(
    begin: 1,
    end: .35,
  ).animate(_blink);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduceMotion(context)) {
      _blink.stop();
      _blink.value = 0;
    } else if (!_blink.isAnimating) {
      _blink.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: FadeTransition(
        opacity: _opacity,
        child: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';

import '../../core/app_theme.dart';
import '../../core/fastgo_colors.dart';
import 'rider_type.dart';

/// Drag-to-commit control for irreversible delivery steps ("Recogí el
/// pedido", "Pedido entregado"). A deliberate swipe can't be triggered by a
/// pocket or glove tap; screen readers get a plain button action instead.
class SlideToConfirm extends StatefulWidget {
  const SlideToConfirm({
    super.key,
    required this.label,
    required this.onConfirmed,
    this.busy = false,
    this.enabled = true,
    this.color,
  });

  final String label;

  /// Runs once the thumb passes the threshold. The control stays in its
  /// busy state until the future completes, then springs back.
  final Future<void> Function() onConfirmed;
  final bool busy;
  final bool enabled;
  final Color? color;

  @override
  State<SlideToConfirm> createState() => _SlideToConfirmState();
}

class _SlideToConfirmState extends State<SlideToConfirm>
    with SingleTickerProviderStateMixin {
  static const double _height = 62;
  static const double _thumb = 52;
  static const double _inset = 5;
  static const double _threshold = 0.82;

  late final AnimationController _position = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  bool _committing = false;

  bool get _locked => !widget.enabled || widget.busy || _committing;

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  double _travel(double width) => width - _thumb - _inset * 2;

  void _onDragUpdate(DragUpdateDetails details, double travel) {
    if (_locked || travel <= 0) return;
    _position.value = (_position.value + details.delta.dx / travel).clamp(
      0.0,
      1.0,
    );
  }

  Future<void> _onDragEnd() async {
    if (_locked) return;
    if (_position.value >= _threshold) {
      await _commit();
    } else {
      await _springBack();
    }
  }

  Future<void> _commit() async {
    setState(() => _committing = true);
    unawaited(HapticFeedback.mediumImpact());
    await _position.animateTo(1, curve: Curves.easeOut);
    try {
      await widget.onConfirmed();
    } finally {
      if (mounted) {
        setState(() => _committing = false);
        await _springBack();
      }
    }
  }

  Future<void> _springBack() {
    if (AppMotion.reduceMotion(context)) {
      _position.value = 0;
      return Future.value();
    }
    return _position.animateTo(0, curve: Curves.easeOutBack);
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final fill = widget.color ?? colors.accent;
    final working = widget.busy || _committing;
    final active = widget.enabled && !working;

    return Semantics(
      container: true,
      button: true,
      enabled: active,
      label: widget.label,
      hint: 'Desliza a la derecha o toca dos veces para confirmar',
      onTap: active ? _commit : null,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final travel = _travel(width);
          return GestureDetector(
            onHorizontalDragUpdate: (d) => _onDragUpdate(d, travel),
            onHorizontalDragEnd: (_) => _onDragEnd(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: _height,
              decoration: BoxDecoration(
                color: widget.enabled ? fill : colors.lineStrong,
                borderRadius: BorderRadius.circular(_height / 2),
              ),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  // Filled trail behind the thumb.
                  AnimatedBuilder(
                    animation: _position,
                    builder: (context, _) => Container(
                      width: _thumb + _inset * 2 + travel * _position.value,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(_height / 2),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    left: _thumb + _inset * 2,
                    right: 16,
                    child: Center(
                      child: Text(
                        working ? 'Confirmando…' : widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RiderType.text(
                          16,
                          weight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  AnimatedBuilder(
                    animation: _position,
                    builder: (context, child) => Transform.translate(
                      offset: Offset(_inset + travel * _position.value, 0),
                      child: child,
                    ),
                    child: _Thumb(color: fill, working: working),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.color, required this.working});

  final Color color;
  final bool working;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _SlideToConfirmState._thumb,
      height: _SlideToConfirmState._thumb,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: working
          ? SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: color),
            )
          : Icon(LucideIcons.chevronRight, color: color, size: 30),
    );
  }
}

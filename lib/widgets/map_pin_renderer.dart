import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:maplibre/maplibre.dart';

import '../core/fastgo_type.dart';
import '../core/fastgo_colors.dart';

const Color _kStorePinFill = Color(0xFFD3420C);
const Color _kHomePinFill = Color(0xFF241B17);
const Color _kRiderPinFill = Color(0xFF207747);
const Color _kPinInk = Color(0xFF241B17);

/// Pre-rasterized high-DPI native GPU pin icons for [MapLibreMap] [MarkerLayer]s.
@immutable
class FastGoMapPins {
  const FastGoMapPins({
    required this.storePin,
    required this.homePin,
    required this.riderPin,
    required this.pixelRatio,
    required this.isDark,
  });

  /// Warm white `'Tienda'` pill + terracotta storefront pin (bottom-anchored).
  final MarkerIconBytes storePin;

  /// Warm white destination pill (`'Tu casa'` / `'Cliente'`) + espresso home pin (bottom-anchored).
  final MarkerIconBytes homePin;

  /// Circular emerald rider badge without halo (center-anchored).
  final MarkerIconBytes riderPin;

  /// Quantized device pixel ratio used to rasterize these icons.
  final double pixelRatio;

  /// Theme brightness variant used to rasterize these icons.
  final bool isDark;
}

/// Rasterizes FastGo's map pins into high-DPI PNG [MarkerIconBytes] once per
/// quantized `(pixelRatio, isDark, destinationLabel)` with in-flight
/// deduplication. The destination pin reads "Tu casa" for customers and
/// "Cliente" in the rider console.
class MapPinRenderer {
  MapPinRenderer._();

  static const String customerDestinationLabel = 'Tu casa';
  static const String riderDestinationLabel = 'Cliente';

  static final Map<(double, bool, String), FastGoMapPins> _cache =
      <(double, bool, String), FastGoMapPins>{};
  static final Map<(double, bool, String), Future<FastGoMapPins>> _inFlight =
      <(double, bool, String), Future<FastGoMapPins>>{};

  /// Quantizes a raw device pixel ratio to 0.5x steps within `[1.0, 4.0]`.
  static double quantizePixelRatio(double pixelRatio) {
    final safe = pixelRatio.isFinite ? pixelRatio.clamp(1.0, 4.0) : 1.0;
    return (safe * 2.0).round() / 2.0;
  }

  /// Synchronously returns cached pins if already rasterized for this variant.
  static FastGoMapPins? peek({
    required double pixelRatio,
    required bool isDark,
    String destinationLabel = customerDestinationLabel,
  }) {
    final key = (quantizePixelRatio(pixelRatio), isDark, destinationLabel);
    return _cache[key];
  }

  /// Loads (or reuses) rasterized pins for the quantized `(pixelRatio, isDark)`.
  static Future<FastGoMapPins> load({
    required double pixelRatio,
    required bool isDark,
    String destinationLabel = customerDestinationLabel,
  }) {
    final dpr = quantizePixelRatio(pixelRatio);
    final key = (dpr, isDark, destinationLabel);

    final cached = _cache[key];
    if (cached != null) {
      return Future<FastGoMapPins>.value(cached);
    }

    final pending = _inFlight[key];
    if (pending != null) {
      return pending;
    }

    late final Future<FastGoMapPins> task;
    task =
        _rasterizeAll(
              dpr: dpr,
              isDark: isDark,
              destinationLabel: destinationLabel,
            )
            .then((pins) {
              _cache[key] = pins;
              return pins;
            })
            .whenComplete(() {
              if (identical(_inFlight[key], task)) {
                _inFlight.remove(key);
              }
            });

    _inFlight[key] = task;
    return task;
  }

  /// Clears all cached and in-flight entries (for unit tests).
  @visibleForTesting
  static void clearCache() {
    _cache.clear();
    _inFlight.clear();
  }

  static Future<FastGoMapPins> _rasterizeAll({
    required double dpr,
    required bool isDark,
    required String destinationLabel,
  }) async {
    final riderPalette = destinationLabel == riderDestinationLabel;
    final results = await Future.wait<MarkerIconBytes>([
      _rasterizeLabeledPin(
        label: 'Tienda',
        icon: Icons.storefront_rounded,
        fill: riderPalette ? FastGoColors.rider.accentText : _kStorePinFill,
        dpr: dpr,
        isDark: isDark,
      ),
      _rasterizeLabeledPin(
        label: destinationLabel,
        icon: Icons.home_rounded,
        fill: riderPalette ? FastGoColors.gradientBottom : _kHomePinFill,
        dpr: dpr,
        isDark: isDark,
      ),
      _rasterizeRiderPin(dpr: dpr, isDark: isDark),
    ]);

    return FastGoMapPins(
      storePin: results[0],
      homePin: results[1],
      riderPin: results[2],
      pixelRatio: dpr,
      isDark: isDark,
    );
  }

  static Future<MarkerIconBytes> _rasterizeLabeledPin({
    required String label,
    required IconData icon,
    required Color fill,
    required double dpr,
    required bool isDark,
  }) async {
    const double horizontalMargin = 8.0;
    const double topMargin = 4.0;
    const double pillPadX = 9.0;
    const double pillPadY = 3.5;
    const double pillGap = 4.0;
    const double circleDiameter = 36.0;
    const double circleRadius = circleDiameter / 2.0;
    const double ringWidth = 2.8;
    const double pointerWidth = 11.0;
    const double pointerProtrusion = 5.5;
    const double bottomMargin = 1.0;
    const double glyphSize = 17.5;

    final Color pillBg = isDark
        ? const Color(0xFAFFF6EC)
        : const Color(0xFAFFFDF9);
    final Color pillBorder = isDark
        ? const Color(0x33241B17)
        : const Color(0x1A241B17);
    final Color pillShadowColor = isDark
        ? const Color(0x3D140D0A)
        : const Color(0x28241B17);
    final Color pinShadowColor = isDark
        ? const Color(0x4A140D0A)
        : const Color(0x38241B17);

    final labelPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: FastGoType.text(
          11.5,
          weight: FontWeight.w700,
          color: _kPinInk,
          height: 1.15,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    );
    final iconPainter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: glyphSize,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: Colors.white,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    );

    ui.Picture? picture;
    ui.Image? image;
    try {
      labelPainter.layout();
      iconPainter.layout();

      final pillWidth = labelPainter.width + pillPadX * 2.0;
      final pillHeight = labelPainter.height + pillPadY * 2.0;

      // Round logical dimensions up to even values for crisp center alignment.
      final rawWidth =
          math.max(pillWidth, circleDiameter) + horizontalMargin * 2.0;
      final logicalWidth = (rawWidth / 2.0).ceil() * 2.0;
      final logicalHeight =
          (topMargin +
                  pillHeight +
                  pillGap +
                  circleDiameter +
                  pointerProtrusion +
                  bottomMargin)
              .ceilToDouble();

      final pixelWidth = math.max(1, (logicalWidth * dpr).round());
      final pixelHeight = math.max(1, (logicalHeight * dpr).round());

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, pixelWidth.toDouble(), pixelHeight.toDouble()),
      );
      canvas.scale(dpr, dpr);

      final centerX = logicalWidth / 2.0;

      // 1. Warm white label pill with subtle drop shadow and hairline rim.
      final pillRect = Rect.fromLTWH(
        centerX - pillWidth / 2.0,
        topMargin,
        pillWidth,
        pillHeight,
      );
      final pillRRect = RRect.fromRectAndRadius(
        pillRect,
        Radius.circular(pillHeight / 2.0),
      );
      canvas.drawRRect(
        pillRRect.shift(const Offset(0, 2.0)),
        Paint()
          ..color = pillShadowColor
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
      );
      canvas.drawRRect(pillRRect, Paint()..color = pillBg);
      canvas.drawRRect(
        pillRRect,
        Paint()
          ..color = pillBorder
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.75,
      );
      labelPainter.paint(
        canvas,
        Offset(
          centerX - labelPainter.width / 2.0,
          pillRect.top + (pillHeight - labelPainter.height) / 2.0,
        ),
      );

      // 2. Pin circle and bottom triangular pointer anchored to bottom-center.
      final circleCenterY = topMargin + pillHeight + pillGap + circleRadius;
      final circleCenter = Offset(centerX, circleCenterY);
      final pointerTipY = circleCenterY + circleRadius + pointerProtrusion;
      final pointerTopY = circleCenterY + circleRadius - 3.5;

      final pointerPath = Path()
        ..moveTo(centerX - pointerWidth / 2.0, pointerTopY)
        ..lineTo(centerX, pointerTipY)
        ..lineTo(centerX + pointerWidth / 2.0, pointerTopY)
        ..close();

      final shadowPaint = Paint()
        ..color = pinShadowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0);
      canvas.drawCircle(
        circleCenter.translate(0, 2.5),
        circleRadius,
        shadowPaint,
      );
      canvas.drawPath(pointerPath.shift(const Offset(0, 1.5)), shadowPaint);

      // Subtle white pointer casing + colored triangular pointer.
      canvas.drawPath(
        pointerPath,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawPath(pointerPath, Paint()..color = fill);

      // White outer ring + colored inner disc.
      canvas.drawCircle(
        circleCenter,
        circleRadius,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        circleCenter,
        circleRadius - ringWidth,
        Paint()..color = fill,
      );

      // Crisp centered glyph.
      iconPainter.paint(
        canvas,
        Offset(
          centerX - iconPainter.width / 2.0,
          circleCenterY - iconPainter.height / 2.0,
        ),
      );

      picture = recorder.endRecording();
      image = await picture.toImage(pixelWidth, pixelHeight);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Failed to encode map pin PNG bytes for "$label".');
      }
      final bytes = Uint8List.fromList(byteData.buffer.asUint8List());
      return MarkerIconBytes(bytes, pixelRatio: dpr);
    } finally {
      labelPainter.dispose();
      iconPainter.dispose();
      image?.dispose();
      picture?.dispose();
    }
  }

  static Future<MarkerIconBytes> _rasterizeRiderPin({
    required double dpr,
    required bool isDark,
  }) async {
    // 38px logical badge centered inside a symmetric 54px canvas so the drop
    // shadow never clips and IconAnchor.center aligns dead-center with the
    // GPU CircleLayer pulse ring directly underneath.
    const double badgeDiameter = 38.0;
    const double outerRadius = badgeDiameter / 2.0;
    const double ringWidth = 3.0;
    const double logicalSize = 54.0;
    const double glyphSize = 20.0;

    final Color shadowColor = isDark
        ? const Color(0x52120B08)
        : const Color(0x42241B17);

    final iconPainter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(Icons.two_wheeler_rounded.codePoint),
        style: TextStyle(
          fontSize: glyphSize,
          fontFamily: Icons.two_wheeler_rounded.fontFamily,
          package: Icons.two_wheeler_rounded.fontPackage,
          color: Colors.white,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    );

    ui.Picture? picture;
    ui.Image? image;
    try {
      iconPainter.layout();

      final pixelSize = math.max(1, (logicalSize * dpr).round());
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, pixelSize.toDouble(), pixelSize.toDouble()),
      );
      canvas.scale(dpr, dpr);

      const center = Offset(logicalSize / 2.0, logicalSize / 2.0);

      // Soft drop shadow (no baked static halo — GPU CircleLayer provides it).
      canvas.drawCircle(
        center.translate(0, 2.2),
        outerRadius,
        Paint()
          ..color = shadowColor
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0),
      );

      // 3px crisp white outer ring + #207747 emerald fill.
      canvas.drawCircle(center, outerRadius, Paint()..color = Colors.white);
      canvas.drawCircle(
        center,
        outerRadius - ringWidth,
        Paint()..color = _kRiderPinFill,
      );

      iconPainter.paint(
        canvas,
        Offset(
          center.dx - iconPainter.width / 2.0,
          center.dy - iconPainter.height / 2.0,
        ),
      );

      picture = recorder.endRecording();
      image = await picture.toImage(pixelSize, pixelSize);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Failed to encode rider map pin PNG bytes.');
      }
      final bytes = Uint8List.fromList(byteData.buffer.asUint8List());
      return MarkerIconBytes(bytes, pixelRatio: dpr);
    } finally {
      iconPainter.dispose();
      image?.dispose();
      picture?.dispose();
    }
  }
}

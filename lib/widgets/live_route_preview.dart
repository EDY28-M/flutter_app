import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:maplibre/maplibre.dart' show Geographic;

import '../core/app_theme.dart';
import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../services/delivery_eta_calculator.dart';
import '../services/geo_service.dart';
import '../utils/order_status.dart';
import 'order_route_strip.dart';

const Color _kCanvasBase = Color(0xFFF2ECE4);
const Color _kCanvasGrid = Color(0xFFE7DFD4);
const Color _kCanvasPark = Color(0xFFE2EBDD);
const Color _kCanvasParkBorder = Color(0xFFD5E1CE);
const Color _kCanvasAvenueCasing = Color(0xFFE2D9CC);
const Color _kCanvasAvenue = Color(0xFFFFFFFF);

const Color _kNavBlue = Color(0xFF1A73E8);
const Color _kNavShadow = Color(0x33102A43);
const Color _kStorePinFill = Color(0xFFD3420C);
const Color _kHomePinFill = Color(0xFF241B17);
const Color _kRiderPinFill = Color(0xFF207747);
const double _kRouteDeviationThresholdMeters = 120.0;

/// Ultra-lightweight, pure-Flutter vector route preview rendered via
/// [CustomPaint] + [RepaintBoundary] with zero native PlatformViews.
///
/// Shares the real OSRM street polyline through [GeoService.route]'s LRU cache
/// and computes identical live telemetry via [DeliveryEtaCalculator].
class LiveRoutePreview extends StatefulWidget {
  const LiveRoutePreview({
    super.key,
    required this.order,
    this.onTelemetryChanged,
    this.showExpandBadge = true,
    this.showHud = true,
  });

  final Map<String, dynamic> order;
  final ValueChanged<DeliveryTelemetry?>? onTelemetryChanged;
  final bool showExpandBadge;
  final bool showHud;

  @override
  State<LiveRoutePreview> createState() => _LiveRoutePreviewState();
}

class _LiveRoutePreviewState extends State<LiveRoutePreview>
    with TickerProviderStateMixin {
  final DeliveryEtaCalculator _etaCalculator = DeliveryEtaCalculator();

  late final AnimationController _riderAnimController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );
  late final CurvedAnimation _riderAnim = CurvedAnimation(
    parent: _riderAnimController,
    curve: Curves.easeOutCubic,
  );

  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  List<Geographic> _route = const [];
  double? _routeDistanceMeters;
  double? _routeDurationSeconds;
  DateTime? _routeRequestedAt;
  Timer? _retryTimer;
  bool _routing = false;
  String? _routeKey;

  Geographic? _prevRider;
  Geographic? _targetRider;
  DateTime? _lastSampleTime;
  DeliveryTelemetry? _telemetry;

  String get _status => '${widget.order['status'] ?? ''}';
  Geographic? get _store => GeoService.point(widget.order['store_location']);
  Geographic? get _destination =>
      GeoService.point(widget.order['delivery_location']);

  bool get _isTerminalStatus => const {
    'delivered',
    'cancelled',
    'rejected_by_store',
    'returned_to_store',
  }.contains(_status);

  bool get _isRiderPhase => const {
    'rider_assigned',
    'picked_up',
    'on_the_way',
    'failed_delivery',
  }.contains(_status);

  RiderLocationSample? get _riderSample {
    final data = widget.order['rider_location'];
    if (data is! Map) return null;
    final point = GeoService.point(data);
    if (point == null) return null;
    final recordedAt = DateTime.tryParse('${data['recorded_at']}');
    if (recordedAt == null ||
        DateTime.now().difference(recordedAt).abs() >
            const Duration(minutes: 2)) {
      return null;
    }
    final speedRaw = data['speed_kph'];
    final speedKph = speedRaw is num
        ? speedRaw.toDouble()
        : double.tryParse('${speedRaw ?? ''}');
    final headingRaw = data['heading'];
    final heading = headingRaw is num
        ? headingRaw.toDouble()
        : double.tryParse('${headingRaw ?? ''}');
    return RiderLocationSample(
      lat: point.lat,
      lng: point.lon,
      recordedAt: recordedAt,
      speedKph: speedKph,
      heading: heading,
    );
  }

  Geographic? get _animatedRider {
    final target = _targetRider;
    if (target == null) return null;
    final prev = _prevRider;
    if (prev == null || !_riderAnimController.isAnimating) return target;
    final t = _riderAnim.value;
    return Geographic(
      lon: prev.lon + (target.lon - prev.lon) * t,
      lat: prev.lat + (target.lat - prev.lat) * t,
    );
  }

  @override
  void initState() {
    super.initState();
    _syncRiderLocation(animate: false);
    _hydrateCachedRouteSync();
    _recomputeTelemetry(notify: true);
    unawaited(_refreshRoute());
  }

  void _syncPulse() {
    if (!mounted) return;
    final shouldPulse =
        _targetRider != null &&
        !_isTerminalStatus &&
        !AppMotion.reduceMotion(context);
    if (shouldPulse) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat();
      }
    } else {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
      }
      if (_pulseController.value != 0) {
        _pulseController.value = 0;
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant LiveRoutePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.order, widget.order) &&
        oldWidget.showExpandBadge == widget.showExpandBadge &&
        oldWidget.showHud == widget.showHud) {
      return;
    }
    _syncRiderLocation(animate: true);
    _syncPulse();
    _recomputeTelemetry(notify: true);
    unawaited(_refreshRoute());
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _riderAnim.dispose();
    _riderAnimController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _syncRiderLocation({required bool animate}) {
    final sample = _riderSample;
    if (sample == null) {
      _prevRider = null;
      _targetRider = null;
      _lastSampleTime = null;
      return;
    }

    final nextPoint = Geographic(lon: sample.lng, lat: sample.lat);
    final isNewSample =
        _lastSampleTime == null ||
        sample.recordedAt.isAfter(_lastSampleTime!) ||
        _targetRider == null ||
        _targetRider!.lat != nextPoint.lat ||
        _targetRider!.lon != nextPoint.lon;

    if (!isNewSample) return;

    _etaCalculator.updateSample(sample);
    _lastSampleTime = sample.recordedAt;

    final current = _animatedRider;
    if (animate &&
        current != null &&
        mounted &&
        !AppMotion.reduceMotion(context)) {
      _prevRider = current;
      _targetRider = nextPoint;
      _riderAnimController.forward(from: 0);
    } else {
      _prevRider = nextPoint;
      _targetRider = nextPoint;
      _riderAnimController.value = 1;
    }
  }

  void _hydrateCachedRouteSync() {
    if (_isTerminalStatus) return;
    final rider = _targetRider;
    final from = rider ?? _store;
    final to = _status == 'rider_assigned' && rider != null
        ? _store
        : _destination;
    if (from == null || to == null) return;

    final key = '$_status:${rider != null}:${to.lat}:${to.lon}';
    final cached = GeoService.peekCachedRoute(from, to);
    if (cached == null) return;
    _routeKey = key;
    _applyRoutePayload(cached);
    _routeRequestedAt = DateTime.now();
  }

  void _applyRoutePayload(Map<String, dynamic> result) {
    final coords = (result['coordinates'] as List? ?? const [])
        .map(GeoService.point)
        .whereType<Geographic>()
        .toList();
    _route = coords;
    _routeDistanceMeters = (result['distance_meters'] as num?)?.toDouble();
    _routeDurationSeconds = (result['duration_seconds'] as num?)?.toDouble();
  }

  void _recomputeTelemetry({bool notify = false}) {
    if (_isTerminalStatus) {
      _setTelemetry(null, notify: notify);
      return;
    }

    final sample = _riderSample;
    final riderPoint = sample != null
        ? Geographic(lon: sample.lng, lat: sample.lat)
        : null;
    final origin = riderPoint ?? _store;
    final destination = (_status == 'rider_assigned' && riderPoint != null)
        ? _store
        : _destination;

    if (origin == null || destination == null) {
      _setTelemetry(null, notify: notify);
      return;
    }

    final next = _etaCalculator.compute(
      orderStatus: _status,
      origin: origin,
      destination: destination,
      route: _route,
      isLiveGps: riderPoint != null,
      routeDistanceMeters: _routeDistanceMeters,
      routeDurationSeconds: _routeDurationSeconds,
      heading: sample?.heading,
    );
    _setTelemetry(next, notify: notify);
  }

  void _setTelemetry(DeliveryTelemetry? next, {required bool notify}) {
    final prev = _telemetry;
    _telemetry = next;
    if (!notify || widget.onTelemetryChanged == null) return;
    final changed =
        prev?.etaMinutes != next?.etaMinutes ||
        prev?.formattedDistance != next?.formattedDistance ||
        prev?.formattedSpeed != next?.formattedSpeed ||
        prev?.formattedArrivalTime != next?.formattedArrivalTime ||
        prev?.isLiveGps != next?.isLiveGps ||
        prev?.phaseLabel != next?.phaseLabel;
    if (!changed && (prev == null) == (next == null)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onTelemetryChanged?.call(_telemetry);
    });
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 8), () {
      if (mounted) unawaited(_refreshRoute());
    });
  }

  Future<void> _refreshRoute() async {
    if (_isTerminalStatus) {
      _retryTimer?.cancel();
      _route = const [];
      _routeDistanceMeters = null;
      _routeDurationSeconds = null;
      _routeKey = null;
      return;
    }

    final rider = _targetRider;
    final from = rider ?? _store;
    final to = _status == 'rider_assigned' && rider != null
        ? _store
        : _destination;
    if (from == null || to == null) return;

    final key = '$_status:${rider != null}:${to.lat}:${to.lon}';
    if (_routeKey != key) {
      _retryTimer?.cancel();
      _route = const [];
      _routeDistanceMeters = null;
      _routeDurationSeconds = null;
      _routeRequestedAt = null;
      _routeKey = key;

      final cached = GeoService.peekCachedRoute(from, to);
      if (cached != null) {
        _applyRoutePayload(cached);
        _routeRequestedAt = DateTime.now();
        _recomputeTelemetry(notify: true);
        if (mounted) setState(() {});
        return;
      }
    }

    final riderDeviated =
        rider != null &&
        _route.length >= 2 &&
        DeliveryEtaCalculator.distanceToRouteMeters(rider, _route) >
            _kRouteDeviationThresholdMeters;

    final throttleWindow = rider != null
        ? const Duration(seconds: 45)
        : const Duration(minutes: 2);
    if (_routing ||
        (!riderDeviated &&
            _routeRequestedAt != null &&
            DateTime.now().difference(_routeRequestedAt!) < throttleWindow)) {
      return;
    }

    _retryTimer?.cancel();
    _routing = true;
    _routeRequestedAt = DateTime.now();
    try {
      final result = await GeoService.route(from, to);
      if (!mounted || _routeKey != key) return;
      setState(() {
        _applyRoutePayload(result);
      });
      _recomputeTelemetry(notify: true);
    } catch (_) {
      _routeRequestedAt = null;
      if (mounted && _routeKey == key) {
        _scheduleRetry();
      }
    } finally {
      _routing = false;
    }
  }

  List<Geographic> _boundsPoints() {
    final points = <Geographic>[];
    if (_store != null) points.add(_store!);
    if (_destination != null) points.add(_destination!);
    if (_targetRider != null) points.add(_targetRider!);
    if (_route.isNotEmpty) points.addAll(_route);
    return points;
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final store = _store;
    final destination = _destination;
    final anchor = _targetRider ?? destination ?? store;

    if (anchor == null) {
      return Container(
        color: _kCanvasBase,
        alignment: Alignment.center,
        child: Text(
          'Ubicación no disponible',
          style: FastGoType.text(14, color: colors.textSecondary),
        ),
      );
    }

    final boundsPoints = _boundsPoints();
    final projectionPadding = EdgeInsets.fromLTRB(
      44,
      widget.showHud ? 54 : 44,
      44,
      widget.showHud ? 54 : 32,
    );
    final seed =
        ((store ?? destination ?? anchor).lat * 10000).round() ^
        ((store ?? destination ?? anchor).lon * 10000).round();

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Static warm cartographic vector canvas isolated in its own layer.
          RepaintBoundary(
            child: CustomPaint(
              painter: _CartographicBackdropPainter(seed: seed),
              isComplex: true,
              willChange: false,
            ),
          ),

          // Real OSRM street polyline + projected markers.
          // AnimatedBuilder listens ONLY to _riderAnim (0Hz when idle).
          LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              if (size.isEmpty) return const SizedBox.shrink();
              final projection = _RouteProjection.fromPoints(
                size: size,
                points: boundsPoints,
                padding: projectionPadding,
              );
              final storeOffset = store != null
                  ? projection.project(store)
                  : null;
              final destOffset = destination != null
                  ? projection.project(destination)
                  : null;

              return RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _riderAnim,
                  builder: (context, staticPins) {
                    final rider = _animatedRider;
                    final riderOffset = rider != null
                        ? projection.project(rider)
                        : null;

                    return Stack(
                      fit: StackFit.expand,
                      clipBehavior: Clip.none,
                      children: [
                        CustomPaint(
                          painter: _VectorRoutePainter(
                            projection: projection,
                            route: _route,
                            rider: rider,
                            store: store,
                            destination: destination,
                            status: _status,
                            isTerminal: _isTerminalStatus,
                          ),
                        ),
                        ?staticPins,
                        if (riderOffset != null)
                          Positioned(
                            left: riderOffset.dx - 22,
                            top: riderOffset.dy - 22,
                            width: 44,
                            height: 44,
                            child: _PreviewRiderPin(
                              pulseListenable: _pulseController,
                            ),
                          ),
                      ],
                    );
                  },
                  child: Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      if (storeOffset != null)
                        Positioned(
                          left: storeOffset.dx - 15,
                          top: storeOffset.dy - 33,
                          width: 30,
                          height: 34,
                          child: const _PreviewStorePin(),
                        ),
                      if (destOffset != null)
                        Positioned(
                          left: destOffset.dx - 36,
                          top: destOffset.dy - 49,
                          width: 72,
                          height: 50,
                          child: const _PreviewHomePin(),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),

          if (widget.showHud)
            Positioned(
              top: 12,
              left: 12,
              child: _PreviewLiveBadge(
                isLiveGps: _telemetry?.isLiveGps ?? false,
                status: _status,
              ),
            ),

          if (widget.showExpandBadge)
            Positioned(
              top: 12,
              right: 12,
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: colors.surfaceRaised.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1F241B17),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.open_in_full_rounded,
                  size: 15,
                  color: colors.text,
                ),
              ),
            ),

          if (widget.showHud)
            Positioned(
              left: 12,
              right: 12,
              bottom: 10,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _PreviewTelemetryPill(
                  telemetry: _telemetry,
                  isRiderPhase: _isRiderPhase,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RouteProjection {
  const _RouteProjection({
    required this.midLat,
    required this.midLon,
    required this.cosLat,
    required this.scale,
    required this.centerX,
    required this.centerY,
  });

  factory _RouteProjection.fromPoints({
    required Size size,
    required List<Geographic> points,
    required EdgeInsets padding,
  }) {
    var minLat = points.first.lat;
    var maxLat = points.first.lat;
    var minLon = points.first.lon;
    var maxLon = points.first.lon;

    for (var i = 1; i < points.length; i++) {
      final p = points[i];
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lon < minLon) minLon = p.lon;
      if (p.lon > maxLon) maxLon = p.lon;
    }

    final midLat = (minLat + maxLat) / 2.0;
    final midLon = (minLon + maxLon) / 2.0;
    final cosLat = math.cos(midLat * math.pi / 180.0).clamp(0.1, 1.0);

    const minSpanDeg = 0.0022;
    final spanX = math.max((maxLon - minLon) * cosLat, minSpanDeg);
    final spanY = math.max(maxLat - minLat, minSpanDeg);

    final padLeft = math.min(padding.left, size.width * 0.35);
    final padRight = math.min(padding.right, size.width * 0.35);
    final padTop = math.min(padding.top, size.height * 0.35);
    final padBottom = math.min(padding.bottom, size.height * 0.35);

    final availW = math.max(1.0, size.width - padLeft - padRight);
    final availH = math.max(1.0, size.height - padTop - padBottom);
    final scale = math.min(availW / spanX, availH / spanY);

    return _RouteProjection(
      midLat: midLat,
      midLon: midLon,
      cosLat: cosLat,
      scale: scale,
      centerX: padLeft + availW / 2.0,
      centerY: padTop + availH / 2.0,
    );
  }

  final double midLat;
  final double midLon;
  final double cosLat;
  final double scale;
  final double centerX;
  final double centerY;

  Offset project(Geographic point) {
    final dx = (point.lon - midLon) * cosLat * scale;
    final dy = -(point.lat - midLat) * scale;
    return Offset(centerX + dx, centerY + dy);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _RouteProjection &&
          midLat == other.midLat &&
          midLon == other.midLon &&
          cosLat == other.cosLat &&
          scale == other.scale &&
          centerX == other.centerX &&
          centerY == other.centerY;

  @override
  int get hashCode =>
      Object.hash(midLat, midLon, cosLat, scale, centerX, centerY);
}

class _CartographicBackdropPainter extends CustomPainter {
  const _CartographicBackdropPainter({required this.seed});

  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = _kCanvasBase);

    canvas.save();
    canvas.clipRect(bounds);

    // Subtle deterministic tilt (-16 deg to -10 deg) for authentic city blocks.
    final angleDeg = -13.0 + ((seed.abs() % 7) - 3) * 0.9;
    final angleRad = angleDeg * math.pi / 180.0;
    final center = bounds.center;
    final diag = math.sqrt(size.width * size.width + size.height * size.height);
    final halfExtent = diag * 0.68;

    canvas.translate(center.dx, center.dy);
    canvas.rotate(angleRad);

    // Subtle park blocks in peripheral city cells.
    final parkFill = Paint()..color = _kCanvasPark;
    final parkStroke = Paint()
      ..color = _kCanvasParkBorder
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    final parkRects = <RRect>[
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-halfExtent * 0.56, -halfExtent * 0.42, 68, 44),
        const Radius.circular(9),
      ),
      RRect.fromRectAndRadius(
        Rect.fromLTWH(halfExtent * 0.24, -halfExtent * 0.34, 58, 36),
        const Radius.circular(8),
      ),
      RRect.fromRectAndRadius(
        Rect.fromLTWH(halfExtent * 0.14, halfExtent * 0.16, 74, 42),
        const Radius.circular(10),
      ),
    ];
    for (final rect in parkRects) {
      canvas.drawRRect(rect, parkFill);
      canvas.drawRRect(rect, parkStroke);
    }

    // Secondary city-block grid lines.
    final gridPaint = Paint()
      ..color = _kCanvasGrid
      ..strokeWidth = 1.25;
    const blockSpacingX = 34.0;
    const blockSpacingY = 26.0;
    for (var x = -halfExtent; x <= halfExtent; x += blockSpacingX) {
      canvas.drawLine(Offset(x, -halfExtent), Offset(x, halfExtent), gridPaint);
    }
    for (var y = -halfExtent; y <= halfExtent; y += blockSpacingY) {
      canvas.drawLine(Offset(-halfExtent, y), Offset(halfExtent, y), gridPaint);
    }

    // White secondary avenues with faint warm casing.
    final avenueCasing = Paint()
      ..color = _kCanvasAvenueCasing
      ..strokeWidth = 5.4
      ..strokeCap = StrokeCap.round;
    final avenueFill = Paint()
      ..color = _kCanvasAvenue
      ..strokeWidth = 3.8
      ..strokeCap = StrokeCap.round;
    final minorAvenueFill = Paint()
      ..color = _kCanvasAvenue.withValues(alpha: 0.9)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    final majorLines = <(Offset, Offset)>[
      (
        Offset(-halfExtent, -blockSpacingY * 1.5),
        Offset(halfExtent, -blockSpacingY * 1.5),
      ),
      (
        Offset(-halfExtent, blockSpacingY * 1.5),
        Offset(halfExtent, blockSpacingY * 1.5),
      ),
      (
        Offset(-blockSpacingX * 2.0, -halfExtent),
        Offset(-blockSpacingX * 2.0, halfExtent),
      ),
      (
        Offset(blockSpacingX * 2.0, -halfExtent),
        Offset(blockSpacingX * 2.0, halfExtent),
      ),
    ];
    for (final (a, b) in majorLines) {
      canvas.drawLine(a, b, avenueCasing);
      canvas.drawLine(a, b, avenueFill);
    }

    final minorLines = <(Offset, Offset)>[
      (Offset(-halfExtent, 0), Offset(halfExtent, 0)),
      (Offset(0, -halfExtent), Offset(0, halfExtent)),
    ];
    for (final (a, b) in minorLines) {
      canvas.drawLine(a, b, minorAvenueFill);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CartographicBackdropPainter oldDelegate) =>
      oldDelegate.seed != seed;
}

class _VectorRoutePainter extends CustomPainter {
  const _VectorRoutePainter({
    required this.projection,
    required this.route,
    required this.rider,
    required this.store,
    required this.destination,
    required this.status,
    required this.isTerminal,
  });

  final _RouteProjection projection;
  final List<Geographic> route;
  final Geographic? rider;
  final Geographic? store;
  final Geographic? destination;
  final String status;
  final bool isTerminal;

  Path _buildPath(List<Geographic> points) {
    final path = Path();
    if (points.isEmpty) return path;
    final first = projection.project(points.first);
    path.moveTo(first.dx, first.dy);
    for (var i = 1; i < points.length; i++) {
      final pt = projection.project(points[i]);
      path.lineTo(pt.dx, pt.dy);
    }
    return path;
  }

  void _drawDashedPath(
    Canvas canvas,
    Path source,
    Paint paint,
    double dashLength,
    double gapLength,
  ) {
    for (final metric in source.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (route.length >= 2) {
      final split = rider != null
          ? DeliveryEtaCalculator.splitRouteAtRider(rider!, route)
          : (completed: const <Geographic>[], remaining: route);

      if (split.completed.length >= 2) {
        final completedPath = _buildPath(split.completed);
        final completedPaint = Paint()
          ..color = _kHomePinFill.withValues(alpha: 0.24)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        _drawDashedPath(canvas, completedPath, completedPaint, 5.5, 4.5);
      }

      final activePoints = split.remaining.length >= 2
          ? split.remaining
          : route;
      if (activePoints.length >= 2) {
        final activePath = _buildPath(activePoints);

        // Soft elevation shadow.
        canvas.save();
        canvas.translate(0, 1.2);
        canvas.drawPath(
          activePath,
          Paint()
            ..color = _kNavShadow
            ..style = PaintingStyle.stroke
            ..strokeWidth = 8.5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        canvas.restore();

        // Crisp white casing.
        canvas.drawPath(
          activePath,
          Paint()
            ..color = const Color(0xFFFFFFFF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6.5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );

        // Vibrant navigation blue core.
        canvas.drawPath(
          activePath,
          Paint()
            ..color = _kNavBlue
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4.2
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
      return;
    }

    // Subtle dashed guide line only while loading or offline.
    if (isTerminal) return;
    final from = rider ?? store;
    final to = (status == 'rider_assigned' && rider != null)
        ? store
        : destination;
    if (from == null || to == null) return;

    final fallbackPath = _buildPath([from, to]);
    final fallbackPaint = Paint()
      ..color = _kNavBlue.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;
    _drawDashedPath(canvas, fallbackPath, fallbackPaint, 6.0, 5.0);
  }

  @override
  bool shouldRepaint(covariant _VectorRoutePainter oldDelegate) =>
      oldDelegate.projection != projection ||
      !identical(oldDelegate.route, route) ||
      oldDelegate.rider != rider ||
      oldDelegate.store != store ||
      oldDelegate.destination != destination ||
      oldDelegate.status != status ||
      oldDelegate.isTerminal != isTerminal;
}

class _PreviewStorePin extends StatelessWidget {
  const _PreviewStorePin();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: _kStorePinFill,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.4),
            boxShadow: const [
              BoxShadow(
                color: Color(0x36241B17),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.storefront_rounded,
            size: 14,
            color: Colors.white,
          ),
        ),
        const CustomPaint(
          size: Size(9, 5),
          painter: _PreviewPinPointerPainter(color: _kStorePinFill),
        ),
      ],
    );
  }
}

class _PreviewHomePin extends StatelessWidget {
  const _PreviewHomePin();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFAFFFFFF),
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color(0x26241B17),
                blurRadius: 5,
                offset: Offset(0, 1.5),
              ),
            ],
          ),
          child: Text(
            'Tu casa',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FastGoType.text(
              9.5,
              weight: FontWeight.w700,
              color: _kHomePinFill,
              height: 1.15,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: _kHomePinFill,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.3),
            boxShadow: const [
              BoxShadow(
                color: Color(0x36241B17),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.home_rounded,
            size: 13.5,
            color: Colors.white,
          ),
        ),
        const CustomPaint(
          size: Size(8, 4),
          painter: _PreviewPinPointerPainter(color: _kHomePinFill),
        ),
      ],
    );
  }
}

class _PreviewPinPointerPainter extends CustomPainter {
  const _PreviewPinPointerPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _PreviewPinPointerPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _PreviewRiderPin extends StatelessWidget {
  const _PreviewRiderPin({required this.pulseListenable});

  final Animation<double> pulseListenable;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Pulse halo isolated in its own RepaintBoundary so the map/route
        // canvas never repaints on pulse frames.
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: pulseListenable,
            builder: (context, _) {
              final pulse = pulseListenable.value;
              final ringScale = 0.78 + (pulse * 0.42);
              final ringAlpha = (1.0 - pulse) * 0.34;
              return Transform.scale(
                scale: ringScale,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _kRiderPinFill.withValues(alpha: ringAlpha),
                  ),
                ),
              );
            },
          ),
        ),
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: _kRiderPinFill,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.4),
            boxShadow: const [
              BoxShadow(
                color: Color(0x42241B17),
                blurRadius: 8,
                offset: Offset(0, 2.5),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.two_wheeler_rounded,
            size: 16.5,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

class _PreviewLiveBadge extends StatelessWidget {
  const _PreviewLiveBadge({required this.isLiveGps, required this.status});

  final bool isLiveGps;
  final String status;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final label = isLiveGps ? 'EN VIVO' : statusLabel(status);
    final dotColor = isLiveGps ? colors.delivered : colors.accentText;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surfaceRaised.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: Color(0x21241B17),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FastGoBlinkDot(color: dotColor),
          const SizedBox(width: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FastGoType.text(
              11,
              weight: FontWeight.w700,
              color: isLiveGps ? colors.delivered : colors.text,
              letterSpacing: isLiveGps ? 0.5 : 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewTelemetryPill extends StatelessWidget {
  const _PreviewTelemetryPill({
    required this.telemetry,
    required this.isRiderPhase,
  });

  final DeliveryTelemetry? telemetry;
  final bool isRiderPhase;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final t = telemetry;

    if (t != null && t.isLiveGps) {
      final etaLabel = t.etaMinutes <= 0 ? 'Llegando' : t.formattedEta;
      final metaParts = <String>[
        t.formattedDistance,
        if (t.formattedSpeed != null) t.formattedSpeed!,
      ];
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: colors.surfaceRaised.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(13),
          boxShadow: const [
            BoxShadow(
              color: Color(0x21241B17),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.navigation_rounded, size: 13, color: _kNavBlue),
            const SizedBox(width: 7),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: t.phaseLabel,
                          style: FastGoType.text(
                            11.5,
                            weight: FontWeight.w700,
                            color: colors.text,
                          ),
                        ),
                        TextSpan(
                          text: ' · $etaLabel',
                          style: FastGoType.text(
                            11.5,
                            weight: FontWeight.w700,
                            tabular: true,
                            color: _kNavBlue,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    metaParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FastGoType.text(
                      10.5,
                      weight: FontWeight.w600,
                      tabular: true,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final String text;
    final IconData icon;
    if (isRiderPhase) {
      text = 'Esperando señal GPS';
      icon = Icons.gps_fixed_rounded;
    } else {
      text = t != null
          ? '${t.phaseLabel} · ${t.formattedDistance}'
          : 'Preparando en tienda';
      icon = Icons.storefront_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceRaised.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: Color(0x21241B17),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: colors.accentText),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: FastGoType.text(
                12,
                weight: FontWeight.w700,
                tabular: true,
                color: colors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

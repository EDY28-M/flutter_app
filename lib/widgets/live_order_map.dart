import 'dart:async';

import 'package:flutter/material.dart';
import 'package:maplibre/maplibre.dart';

import '../core/app_theme.dart';
import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../services/delivery_eta_calculator.dart';
import '../services/geo_service.dart';
import '../utils/order_status.dart';
import 'fastgo_ui.dart';
import 'order_route_strip.dart';

const Color _kNavBlue = Color(0xFF1A73E8);
const Color _kNavShadow = Color(0x33102A43);
const Color _kHomePinFill = Color(0xFF241B17);
const double _kRouteDeviationThresholdMeters = 120.0;

class LiveOrderMap extends StatefulWidget {
  const LiveOrderMap({
    super.key,
    required this.order,
    this.onTelemetryChanged,
    this.interactive = true,
    this.compact = false,
    this.isFullscreen = false,
    this.showHud = true,
    this.onExpandTap,
    this.hudBottomInset = 24,
    this.controlsTopInset = 64,
  });

  final Map<String, dynamic> order;
  final ValueChanged<DeliveryTelemetry?>? onTelemetryChanged;
  final bool interactive;
  final bool compact;
  final bool isFullscreen;
  final bool showHud;
  final VoidCallback? onExpandTap;
  final double hudBottomInset;
  final double controlsTopInset;

  @override
  State<LiveOrderMap> createState() => _LiveOrderMapState();
}

class _LiveOrderMapState extends State<LiveOrderMap>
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

  List<Layer>? _cachedRouteLayers;
  List<Geographic>? _cachedRouteRef;
  Geographic? _cachedRouteRider;
  String? _cachedRouteStatus;
  Geographic? _cachedRouteStore;
  Geographic? _cachedRouteDestination;
  FastGoColors? _cachedRouteColors;

  List<Geographic> _route = const [];
  double? _routeDistanceMeters;
  double? _routeDurationSeconds;
  DateTime? _routeRequestedAt;
  Timer? _retryTimer;
  bool _routing = false;
  String? _routeKey;
  String? _lastFramedPhase;
  bool _hasFramedRoute = false;
  MapController? _controller;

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

  EdgeInsets get _cameraPadding {
    if (widget.compact) {
      return const EdgeInsets.fromLTRB(32, 46, 32, 52);
    }
    return EdgeInsets.fromLTRB(
      48,
      widget.controlsTopInset + 46,
      64,
      widget.hudBottomInset + (widget.showHud ? 76 : 24),
    );
  }

  @override
  void initState() {
    super.initState();
    _syncRiderLocation(animate: false);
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
  void didUpdateWidget(covariant LiveOrderMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.order, widget.order) &&
        oldWidget.compact == widget.compact &&
        oldWidget.isFullscreen == widget.isFullscreen) {
      return;
    }
    final oldStatus = '${oldWidget.order['status'] ?? ''}';
    final statusChanged = oldStatus != _status;
    _syncRiderLocation(animate: true);
    _syncPulse();
    _recomputeTelemetry(notify: true);
    unawaited(_refreshRoute());
    if (statusChanged && _controller != null && _lastFramedPhase != _status) {
      _lastFramedPhase = _status;
      unawaited(_fitBounds(animate: true));
    }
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
      _hasFramedRoute = false;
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
      _hasFramedRoute = false;
      _routeKey = key;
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
      final coords = (result['coordinates'] as List? ?? const [])
          .map(GeoService.point)
          .whereType<Geographic>()
          .toList();
      final distMeters = (result['distance_meters'] as num?)?.toDouble();
      final durationSeconds = (result['duration_seconds'] as num?)?.toDouble();

      setState(() {
        _route = coords;
        _routeDistanceMeters = distMeters;
        _routeDurationSeconds = durationSeconds;
      });
      _recomputeTelemetry(notify: true);
      if (!_hasFramedRoute && _controller != null && coords.length >= 2) {
        _hasFramedRoute = true;
        unawaited(_fitBounds(animate: !widget.compact));
      }
    } catch (_) {
      _routeRequestedAt = null;
      if (mounted && _routeKey == key) {
        _scheduleRetry();
      }
    } finally {
      _routing = false;
    }
  }

  List<Geographic> _pointsToFrame() {
    final points = <Geographic>[];
    if (_store != null) points.add(_store!);
    if (_destination != null) points.add(_destination!);
    if (_targetRider != null) points.add(_targetRider!);
    if (_route.length >= 2) {
      points.add(_route.first);
      points.add(_route[_route.length ~/ 2]);
      points.add(_route.last);
    }
    return points;
  }

  Future<void> _fitBounds({required bool animate}) async {
    final controller = _controller;
    if (controller == null) return;
    final points = _pointsToFrame();
    if (points.isEmpty) return;

    final CameraUpdate update;
    if (points.length == 1) {
      update = CameraUpdate.position(center: points.first, zoom: 15.2);
    } else {
      update = CameraUpdate.points(
        points,
        padding: _cameraPadding,
        maxZoom: widget.compact ? 15.8 : 16.4,
      );
    }

    try {
      if (animate && (!mounted || !AppMotion.reduceMotion(context))) {
        await controller.animateCamera(update);
      } else {
        await controller.moveCamera(update);
      }
    } catch (_) {
      // Ignore camera cancellation during widget disposal.
    }
  }

  Future<void> _centerOnRider() async {
    final controller = _controller;
    final rider = _animatedRider ?? _targetRider;
    if (controller == null || rider == null) return;
    final update = CameraUpdate.position(center: rider, zoom: 16.2);
    try {
      if (!AppMotion.reduceMotion(context)) {
        await controller.animateCamera(update);
      } else {
        await controller.moveCamera(update);
      }
    } catch (_) {
      // Ignore camera cancellation.
    }
  }

  List<Layer> _getRouteLayers(FastGoColors colors) {
    final store = _store;
    final destination = _destination;
    if (_cachedRouteLayers != null &&
        identical(_cachedRouteRef, _route) &&
        _cachedRouteRider == _targetRider &&
        _cachedRouteStatus == _status &&
        _cachedRouteStore == store &&
        _cachedRouteDestination == destination &&
        _cachedRouteColors == colors) {
      return _cachedRouteLayers!;
    }
    final built = _buildRouteLayers(colors);
    _cachedRouteLayers = built;
    _cachedRouteRef = _route;
    _cachedRouteRider = _targetRider;
    _cachedRouteStatus = _status;
    _cachedRouteStore = store;
    _cachedRouteDestination = destination;
    _cachedRouteColors = colors;
    return built;
  }

  List<Layer> _buildRouteLayers(FastGoColors colors) {
    final layers = <Layer>[];
    final rider = _targetRider;

    if (_route.length >= 2) {
      final split = rider != null
          ? DeliveryEtaCalculator.splitRouteAtRider(rider, _route)
          : (completed: const <Geographic>[], remaining: _route);

      if (split.completed.length >= 2) {
        layers.add(
          PolylineLayer(
            id: 'delivery-route-completed',
            polylines: [Feature(geometry: LineString.from(split.completed))],
            color: Expression.literal(colors.text.withValues(alpha: 0.24)),
            width: const Expression.literal(4.0),
            dashArray: const Expression.literal([1.6, 1.4]),
          ),
        );
      }

      final activePath = split.remaining.length >= 2 ? split.remaining : _route;
      if (activePath.length >= 2) {
        final activeFeature = [Feature(geometry: LineString.from(activePath))];
        layers.add(
          PolylineLayer(
            id: 'delivery-route-shadow',
            polylines: activeFeature,
            color: const Expression.literal(_kNavShadow),
            width: const Expression.literal(10.5),
            blur: const Expression.literal(2.5),
          ),
        );
        layers.add(
          PolylineLayer(
            id: 'delivery-route-casing',
            polylines: activeFeature,
            color: const Expression.literal(Color(0xFFFFFFFF)),
            width: const Expression.literal(7.5),
          ),
        );
        layers.add(
          PolylineLayer(
            id: 'delivery-route-active',
            polylines: activeFeature,
            color: const Expression.literal(_kNavBlue),
            width: const Expression.literal(4.8),
          ),
        );
      }
      return layers;
    }

    // Subtle direct dotted fallback ONLY while the street route is loading or offline.
    final fallbackFrom = rider ?? _store;
    final fallbackTo = (_status == 'rider_assigned' && rider != null)
        ? _store
        : _destination;
    if (fallbackFrom != null && fallbackTo != null) {
      layers.add(
        PolylineLayer(
          id: 'delivery-route-fallback',
          polylines: [
            Feature(geometry: LineString.from([fallbackFrom, fallbackTo])),
          ],
          color: Expression.literal(_kNavBlue.withValues(alpha: 0.45)),
          width: const Expression.literal(3.5),
          dashArray: const Expression.literal([2.0, 2.0]),
        ),
      );
    }

    return layers;
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final store = _store;
    final destination = _destination;
    final center = _targetRider ?? destination ?? store;

    if (center == null) {
      return Container(
        color: colors.surface,
        alignment: Alignment.center,
        child: Text(
          'Ubicación no disponible',
          style: FastGoType.text(14, color: colors.textSecondary),
        ),
      );
    }

    final initialPoints = _pointsToFrame();
    final initCamera = initialPoints.length >= 2
        ? CameraUpdate.points(
            initialPoints,
            padding: _cameraPadding,
            maxZoom: widget.compact ? 15.8 : 16.4,
          )
        : CameraUpdate.position(center: center, zoom: 14.8);

    final speedBadge = (!widget.compact &&
            _telemetry != null &&
            _telemetry!.isLiveGps &&
            _telemetry!.isMoving)
        ? _telemetry!.formattedSpeed
        : null;

    return Stack(
      fit: StackFit.expand,
      children: [
        MapLibreMap(
          options: MapOptions(
            style: MapStyle.url(GeoService.style),
            initCamera: initCamera,
            gestures: (!widget.compact && widget.interactive)
                ? const MapGestures()
                : const MapGestures.none(),
          ),
          onMapCreated: (controller) {
            _controller = controller;
            _lastFramedPhase = _status;
            if (_route.length >= 2) _hasFramedRoute = true;
            unawaited(_fitBounds(animate: false));
          },
          layers: _getRouteLayers(colors),
          children: [
            if (!widget.compact) const SourceAttribution(),
            if (store != null || destination != null)
              WidgetLayer(
                markers: [
                  if (store != null)
                    Marker(
                      point: store,
                      alignment: Alignment.bottomCenter,
                      size: widget.compact
                          ? const Size(36, 40)
                          : const Size(74, 62),
                      child: _LabeledMapPin(
                        icon: Icons.storefront_rounded,
                        fill: colors.accent,
                        foreground: colors.onAccent,
                        label: widget.compact ? null : 'Tienda',
                        compact: widget.compact,
                      ),
                    ),
                  if (destination != null)
                    Marker(
                      point: destination,
                      alignment: Alignment.bottomCenter,
                      size: widget.compact
                          ? const Size(76, 56)
                          : const Size(86, 64),
                      child: _LabeledMapPin(
                        icon: Icons.home_rounded,
                        fill: _kHomePinFill,
                        foreground: Colors.white,
                        label: 'Tu casa',
                        compact: widget.compact,
                      ),
                    ),
                ],
              ),
            if (_targetRider != null)
              AnimatedBuilder(
                animation: _riderAnim,
                builder: (context, _) {
                  final rider = _animatedRider;
                  if (rider == null) return const SizedBox.shrink();
                  return WidgetLayer(
                    markers: [
                      Marker(
                        point: rider,
                        alignment: Alignment.center,
                        size: speedBadge != null
                            ? const Size(88, 74)
                            : const Size(54, 54),
                        child: _RiderPin(
                          fill: colors.delivered,
                          foreground: Colors.white,
                          pulseListenable: _pulseController,
                          speedBadge: speedBadge,
                        ),
                      ),
                    ],
                  );
                },
              ),
          ],
        ),

        if (widget.compact) ...[
          // Top-left live / status badge
          Positioned(
            top: 12,
            left: 12,
            child: _CompactLiveBadge(
              isLiveGps: _telemetry?.isLiveGps ?? false,
              status: _status,
            ),
          ),
          // Top-right subtle expand affordance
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
          // Crisp bottom live pill
          Positioned(
            left: 12,
            right: 12,
            bottom: 10,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _CompactTelemetryPill(
                telemetry: _telemetry,
                isRiderPhase: _isRiderPhase,
              ),
            ),
          ),
        ] else ...[
          // Floating right-side map controls
          Positioned(
            top: widget.controlsTopInset,
            right: 12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MapControlButton(
                  icon: Icons.alt_route_rounded,
                  semanticLabel: 'Ver toda la ruta',
                  onTap: () => _fitBounds(animate: true),
                ),
                if (_targetRider != null) ...[
                  const SizedBox(height: 8),
                  _MapControlButton(
                    icon: Icons.my_location_rounded,
                    semanticLabel: 'Centrar en repartidor',
                    onTap: _centerOnRider,
                  ),
                ],
                if (widget.onExpandTap != null && !widget.isFullscreen) ...[
                  const SizedBox(height: 8),
                  _MapControlButton(
                    icon: Icons.open_in_full_rounded,
                    semanticLabel: 'Ampliar mapa',
                    onTap: widget.onExpandTap!,
                  ),
                ],
              ],
            ),
          ),

          // Floating bottom live telemetry HUD
          if (widget.showHud)
            Positioned(
              left: 12,
              right: 12,
              bottom: widget.hudBottomInset,
              child: _TelemetryHud(
                telemetry: _telemetry,
                isRiderPhase: _isRiderPhase,
              ),
            ),
        ],
      ],
    );
  }
}

class _LabeledMapPin extends StatelessWidget {
  const _LabeledMapPin({
    required this.icon,
    required this.fill,
    required this.foreground,
    this.label,
    this.compact = false,
  });

  final IconData icon;
  final Color fill;
  final Color foreground;
  final String? label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final pinSize = compact ? 30.0 : 34.0;
    final iconSize = compact ? 15.0 : 17.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (label != null) ...[
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 7 : 8,
              vertical: compact ? 2 : 3,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFAFFFFFF),
              borderRadius: BorderRadius.circular(999),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x26241B17),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              label!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: FastGoType.text(
                compact ? 10 : 11,
                weight: FontWeight.w700,
                color: _kHomePinFill,
                height: 1.15,
              ),
            ),
          ),
          const SizedBox(height: 3),
        ],
        Container(
          width: pinSize,
          height: pinSize,
          decoration: BoxDecoration(
            color: fill,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x38241B17),
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: iconSize, color: foreground),
        ),
        CustomPaint(
          size: const Size(10, 5),
          painter: _PinPointerPainter(color: fill),
        ),
      ],
    );
  }
}

class _PinPointerPainter extends CustomPainter {
  const _PinPointerPainter({required this.color});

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
  bool shouldRepaint(covariant _PinPointerPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _RiderPin extends StatelessWidget {
  const _RiderPin({
    required this.fill,
    required this.foreground,
    required this.pulseListenable,
    this.speedBadge,
  });

  final Color fill;
  final Color foreground;
  final Animation<double> pulseListenable;
  final String? speedBadge;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (speedBadge != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFAFFFFFF),
              borderRadius: BorderRadius.circular(999),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x26241B17),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              speedBadge!,
              maxLines: 1,
              style: FastGoType.text(
                10,
                weight: FontWeight.w700,
                tabular: true,
                color: fill,
                height: 1.15,
              ),
            ),
          ),
          const SizedBox(height: 2),
        ],
        SizedBox(
          width: 48,
          height: 48,
          child: Stack(
            alignment: Alignment.center,
            children: [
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
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: fill.withValues(alpha: ringAlpha),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: fill,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x42241B17),
                      blurRadius: 10,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.two_wheeler_rounded,
                  size: 19,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CompactLiveBadge extends StatelessWidget {
  const _CompactLiveBadge({required this.isLiveGps, required this.status});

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

class _CompactTelemetryPill extends StatelessWidget {
  const _CompactTelemetryPill({
    required this.telemetry,
    required this.isRiderPhase,
  });

  final DeliveryTelemetry? telemetry;
  final bool isRiderPhase;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final t = telemetry;

    final String text;
    final IconData icon;
    final Color iconColor;

    if (t != null && t.isLiveGps) {
      final eta = t.etaMinutes <= 0 ? 'Llegando' : t.formattedEta;
      final parts = <String>[
        eta,
        t.formattedDistance,
        if (t.formattedSpeed != null) t.formattedSpeed!,
      ];
      text = parts.join(' · ');
      icon = Icons.navigation_rounded;
      iconColor = _kNavBlue;
    } else if (isRiderPhase) {
      text = 'Esperando señal GPS';
      icon = Icons.gps_fixed_rounded;
      iconColor = colors.accentText;
    } else {
      text = t != null
          ? 'Preparando · ${t.formattedDistance}'
          : 'Preparando en tienda';
      icon = Icons.storefront_rounded;
      iconColor = colors.accentText;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceRaised.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: Color(0x24241B17),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: iconColor),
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

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return FastGoPressable(
      semanticLabel: semanticLabel,
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: colors.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26241B17),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 19, color: colors.text),
      ),
    );
  }
}

class _TelemetryHud extends StatelessWidget {
  const _TelemetryHud({required this.telemetry, required this.isRiderPhase});

  final DeliveryTelemetry? telemetry;
  final bool isRiderPhase;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final t = telemetry;

    if (t != null && t.isLiveGps) {
      final speedText = t.formattedSpeed;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.md),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26241B17),
              blurRadius: 14,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            FastGoBlinkDot(color: colors.delivered),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    t.phaseLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FastGoType.text(
                      13,
                      weight: FontWeight.w700,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    speedText != null
                        ? '${t.formattedDistance} · $speedText'
                        : t.formattedDistance,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FastGoType.text(
                      12,
                      tabular: true,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: _kNavBlue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                t.etaMinutes <= 0 ? 'Llegando' : t.formattedEta,
                style: FastGoType.text(
                  13,
                  weight: FontWeight.w700,
                  tabular: true,
                  color: _kNavBlue,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final fallbackLabel = isRiderPhase
        ? 'Esperando señal GPS del repartidor'
        : (t != null
              ? 'Preparando en tienda · Ruta ${t.formattedDistance}'
              : 'Preparando en tienda');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.md),
        boxShadow: const [
          BoxShadow(
            color: Color(0x21241B17),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          FastGoBlinkDot(color: colors.accentText),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              fallbackLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: FastGoType.text(
                13,
                weight: FontWeight.w600,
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

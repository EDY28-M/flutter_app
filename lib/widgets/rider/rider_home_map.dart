import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:maplibre/maplibre.dart';

import '../../core/app_theme.dart';
import '../../core/fastgo_colors.dart';
import '../../models/rider_models.dart';
import '../../services/geo_service.dart';
import '../../services/rider_location_tracker.dart';
import '../map_pin_renderer.dart';

/// Tingo María, used until the first GPS fix arrives.
const Geographic _kFallbackCenter = Geographic(lon: -75.9975, lat: -9.2955);
const double _kFollowZoom = 15.6;

// 54 steps across 1800ms: a 30fps GPU pulse that skips identical frames.
const int _kPulseSteps = 54;

/// Full-screen backdrop map of the rider home: the rider's own position with
/// a brand pulse while on shift, and the pickup points of the open offers.
///
/// GPS ticks and pulse steps only rebuild the map's layer list; the camera
/// follows the rider until they pan, then a recenter button appears.
class RiderHomeMap extends StatefulWidget {
  const RiderHomeMap({
    super.key,
    required this.fix,
    required this.pickups,
    required this.live,
    this.obscured = EdgeInsets.zero,
  });

  final ValueListenable<RiderFix?> fix;

  /// Pickup points of the offers currently in the pool.
  final List<RiderPoint> pickups;

  /// On shift: the rider dot pulses.
  final bool live;

  /// Map area covered by the overlays: the camera centers the rider in what
  /// stays visible and the recenter button sits under the top overlay.
  final EdgeInsets obscured;

  @override
  State<RiderHomeMap> createState() => _RiderHomeMapState();
}

class _RiderHomeMapState extends State<RiderHomeMap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  final ValueNotifier<int> _layerTick = ValueNotifier<int>(0);
  int _pulseStep = -1;

  MapController? _controller;
  FastGoMapPins? _pins;
  (double, bool)? _pinsKey;
  late final CameraUpdate _initialCamera;
  bool _following = true;

  MarkerLayer? _pickupLayer;
  List<RiderPoint>? _pickupLayerSource;
  MarkerIconBytes? _pickupLayerIcon;

  @override
  void initState() {
    super.initState();
    final fix = widget.fix.value;
    _initialCamera = CameraUpdate.position(
      center: fix == null ? _kFallbackCenter : _point(fix),
      zoom: fix == null ? 14.6 : _kFollowZoom,
    );
    widget.fix.addListener(_onFix);
    _pulse.addListener(_onPulseTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPins();
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant RiderHomeMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fix != widget.fix) {
      oldWidget.fix.removeListener(_onFix);
      widget.fix.addListener(_onFix);
    }
    if (oldWidget.live != widget.live) _syncPulse();
    if (oldWidget.obscured != widget.obscured && _following) {
      unawaited(_moveToRider(animate: true));
    }
  }

  @override
  void dispose() {
    widget.fix.removeListener(_onFix);
    _pulse.removeListener(_onPulseTick);
    _pulse.dispose();
    _layerTick.dispose();
    super.dispose();
  }

  static Geographic _point(RiderFix fix) =>
      Geographic(lon: fix.lng, lat: fix.lat);

  void _onFix() {
    _syncPulse();
    _layerTick.value++;
    if (_following) unawaited(_moveToRider(animate: true));
  }

  void _onPulseTick() {
    final step = (_pulse.value * _kPulseSteps).floor();
    if (step == _pulseStep) return;
    _pulseStep = step;
    _layerTick.value++;
  }

  void _syncPulse() {
    if (!mounted) return;
    final shouldPulse =
        widget.live &&
        widget.fix.value != null &&
        !AppMotion.reduceMotion(context) &&
        TickerMode.valuesOf(context).enabled;
    if (shouldPulse) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else if (_pulse.isAnimating || _pulse.value != 0) {
      _pulse
        ..stop()
        ..value = 0;
      _pulseStep = -1;
    }
  }

  void _syncPins() {
    final dpr = MapPinRenderer.quantizePixelRatio(
      MediaQuery.devicePixelRatioOf(context),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final key = (dpr, isDark);
    if (_pinsKey == key && _pins != null) return;
    _pinsKey = key;
    final cached = MapPinRenderer.peek(
      pixelRatio: dpr,
      isDark: isDark,
      destinationLabel: MapPinRenderer.riderDestinationLabel,
    );
    if (cached != null) {
      _pins = cached;
      return;
    }
    unawaited(
      MapPinRenderer.load(
        pixelRatio: dpr,
        isDark: isDark,
        destinationLabel: MapPinRenderer.riderDestinationLabel,
      ).then((loaded) {
        if (!mounted || _pinsKey != key) return;
        _pins = loaded;
        _layerTick.value++;
      }),
    );
  }

  Future<void> _moveToRider({required bool animate}) async {
    final controller = _controller;
    final fix = widget.fix.value;
    if (controller == null || fix == null) return;
    final update = CameraUpdate.position(
      center: _point(fix),
      zoom: _kFollowZoom,
      padding: widget.obscured,
    );
    try {
      if (animate && !AppMotion.reduceMotion(context)) {
        await controller.animateCamera(update);
      } else {
        await controller.moveCamera(update);
      }
    } catch (_) {
      // A newer camera move or disposal cancelled this one.
    }
  }

  void _recenter() {
    setState(() => _following = true);
    unawaited(_moveToRider(animate: true));
  }

  MarkerLayer? _pickupsLayer(MarkerIconBytes? icon) {
    if (icon == null || widget.pickups.isEmpty) return null;
    if (_pickupLayer != null &&
        identical(_pickupLayerSource, widget.pickups) &&
        identical(_pickupLayerIcon, icon)) {
      return _pickupLayer;
    }
    _pickupLayerSource = widget.pickups;
    _pickupLayerIcon = icon;
    return _pickupLayer = MarkerLayer(
      id: 'pool-pickups',
      points: [
        for (final p in widget.pickups)
          Feature(
            geometry: Point(Geographic(lon: p.lng, lat: p.lat)),
          ),
      ],
      icon: icon,
      iconAnchor: const Expression.literal(IconAnchor.bottom),
      iconAllowOverlap: const Expression.literal(true),
      iconIgnorePlacement: const Expression.literal(true),
    );
  }

  List<Layer> _riderLayers(Color pulseColor) {
    final fix = widget.fix.value;
    final icon = _pins?.riderPin;
    if (fix == null) return const [];
    final points = [Feature(geometry: Point(_point(fix)))];
    final layers = <Layer>[];
    if (widget.live) {
      final t = _pulse.isAnimating
          ? Curves.easeOut.transform(
              (_pulseStep.clamp(0, _kPulseSteps) / _kPulseSteps).toDouble(),
            )
          : 0.35;
      layers.add(
        CircleLayer(
          id: 'rider-home-pulse',
          points: points,
          radius: Expression.literal(16.0 + 26.0 * t),
          color: Expression.literal(pulseColor),
          opacity: Expression.literal((1 - t) * 0.28),
          strokeWidth: const Expression.literal(1.5),
          strokeColor: Expression.literal(pulseColor),
          strokeOpacity: Expression.literal((1 - t) * 0.5),
        ),
      );
    }
    if (icon != null) {
      layers.add(
        MarkerLayer(
          id: 'rider-home-pin',
          points: points,
          icon: icon,
          iconAnchor: const Expression.literal(IconAnchor.center),
          iconAllowOverlap: const Expression.literal(true),
          iconIgnorePlacement: const Expression.literal(true),
        ),
      );
    }
    return layers;
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final options = MapOptions(
      style: MapStyle.url(GeoService.riderStyle),
      initCamera: _initialCamera,
      minPitch: 0,
      maxPitch: 0,
      movements: const MapMovements(rotate: false, pitch: false),
      gestures: const MapGestures(twoFingerDrag: false, secondaryDrag: false),
    );
    final pad = widget.obscured;

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: ValueListenableBuilder<int>(
            valueListenable: _layerTick,
            builder: (context, _, _) => MapLibreMap(
              options: options,
              onMapCreated: (controller) {
                _controller = controller;
                unawaited(_moveToRider(animate: false));
              },
              onCameraMoveStart: (event) {
                if (event.reason == CameraChangeReason.gesture && _following) {
                  setState(() => _following = false);
                }
              },
              layers: <Layer>[
                ?_pickupsLayer(_pins?.storePin),
                ..._riderLayers(colors.delivered),
              ],
            ),
          ),
        ),
        Positioned(
          right: pad.right + 16,
          top: pad.top,
          child: ValueListenableBuilder<RiderFix?>(
            valueListenable: widget.fix,
            builder: (context, fix, _) => AnimatedScale(
              scale: !_following && fix != null ? 1 : 0,
              duration: AppMotion.reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              child: _RecenterButton(
                onTap: !_following && fix != null ? _recenter : null,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RecenterButton extends StatelessWidget {
  const _RecenterButton({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Semantics(
      button: true,
      label: 'Centrar en mi ubicación',
      excludeSemantics: true,
      child: Material(
        color: colors.surfaceRaised,
        shape: const CircleBorder(),
        elevation: 4,
        shadowColor: const Color(0x24000000),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(LucideIcons.navigation, color: colors.text, size: 22),
          ),
        ),
      ),
    );
  }
}

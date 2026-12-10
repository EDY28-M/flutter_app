import 'dart:math' as math;

import 'package:maplibre/maplibre.dart' show Geographic;

/// A single timestamped GPS fix reported by the rider.
class RiderLocationSample {
  const RiderLocationSample({
    required this.lat,
    required this.lng,
    required this.recordedAt,
    this.speedKph,
    this.heading,
  });

  final double lat;
  final double lng;
  final DateTime recordedAt;
  final double? speedKph;
  final double? heading;
}

/// Computed live delivery telemetry surfaced on the tracking map and detail UI.
class DeliveryTelemetry {
  const DeliveryTelemetry({
    required this.remainingMeters,
    required this.etaMinutes,
    required this.arrivalTime,
    required this.speedKph,
    required this.isMoving,
    required this.isLiveGps,
    required this.heading,
    required this.phaseLabel,
  });

  final double remainingMeters;
  final int etaMinutes;
  final DateTime arrivalTime;
  final double? speedKph;
  final bool isMoving;
  final bool isLiveGps;
  final double? heading;
  final String phaseLabel;

  String get formattedDistance {
    if (remainingMeters < 1000) {
      return '${remainingMeters.round()} m';
    }
    return '${(remainingMeters / 1000.0).toStringAsFixed(1)} km';
  }

  String get formattedEta => etaMinutes <= 1 ? '1 min' : '$etaMinutes min';

  String? get formattedSpeed {
    if (!isLiveGps || speedKph == null) return null;
    if (isMoving) return '${speedKph!.round()} km/h';
    return 'Detenido';
  }

  String get formattedArrivalTime {
    final local = arrivalTime.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeliveryTelemetry &&
          etaMinutes == other.etaMinutes &&
          formattedDistance == other.formattedDistance &&
          formattedSpeed == other.formattedSpeed &&
          formattedArrivalTime == other.formattedArrivalTime &&
          isMoving == other.isMoving &&
          isLiveGps == other.isLiveGps &&
          phaseLabel == other.phaseLabel;

  @override
  int get hashCode => Object.hash(
    etaMinutes,
    formattedDistance,
    formattedSpeed,
    formattedArrivalTime,
    isMoving,
    isLiveGps,
    phaseLabel,
  );
}

/// Pure-Dart speed-aware dynamic ETA and remaining-distance engine.
class DeliveryEtaCalculator {
  static const double _earthRadiusMeters = 6371000.0;
  static const double _emaAlpha = 0.35;
  static const double _movingThresholdKph = 4.0;
  static const double _defaultBaselineKph = 22.0;

  RiderLocationSample? _lastSample;
  double? _smoothedSpeedKph;

  double? get smoothedSpeedKph => _smoothedSpeedKph;

  void reset() {
    _lastSample = null;
    _smoothedSpeedKph = null;
  }

  /// Great-circle distance in meters between two WGS84 coordinates.
  static double haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    final dLat = _toRad(lat2 - lat1);
    final dLon = _toRad(lon2 - lon1);
    final sinLat = math.sin(dLat / 2);
    final sinLon = math.sin(dLon / 2);
    final a =
        sinLat * sinLat +
        math.cos(_toRad(lat1)) * math.cos(_toRad(lat2)) * sinLon * sinLon;
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(math.max(0.0, 1.0 - a)));
    return _earthRadiusMeters * c;
  }

  /// Projects [point] onto the closest segment of [route] (must have >= 2 vertices).
  static ({int segIndex, double projLat, double projLon, double snapMeters})
  _projectOntoRoute(Geographic point, List<Geographic> route) {
    final cosLat = math.cos(_toRad(point.lat)).clamp(0.01, 1.0);
    var bestSegIndex = 0;
    var bestDistSq = double.infinity;
    var bestProjLat = route.first.lat;
    var bestProjLon = route.first.lon;

    for (var i = 0; i < route.length - 1; i++) {
      final a = route[i];
      final b = route[i + 1];

      final ax = (a.lon - point.lon) * cosLat;
      final ay = a.lat - point.lat;
      final bx = (b.lon - point.lon) * cosLat;
      final by = b.lat - point.lat;

      final dx = bx - ax;
      final dy = by - ay;
      final lenSq = dx * dx + dy * dy;

      double t = 0.0;
      if (lenSq > 1e-18) {
        t = (-(ax * dx + ay * dy) / lenSq).clamp(0.0, 1.0);
      }

      final px = ax + t * dx;
      final py = ay + t * dy;
      final distSq = px * px + py * py;
      if (distSq < bestDistSq) {
        bestDistSq = distSq;
        bestSegIndex = i;
        bestProjLat = a.lat + t * (b.lat - a.lat);
        bestProjLon = a.lon + t * (b.lon - a.lon);
      }
    }

    final snapMeters = haversineMeters(
      point.lat,
      point.lon,
      bestProjLat,
      bestProjLon,
    );
    return (
      segIndex: bestSegIndex,
      projLat: bestProjLat,
      projLon: bestProjLon,
      snapMeters: snapMeters,
    );
  }

  /// Perpendicular/snap distance in meters from [point] to [route].
  /// Returns `double.infinity` when [route] has fewer than 2 vertices.
  static double distanceToRouteMeters(
    Geographic point,
    List<Geographic> route,
  ) {
    if (route.length < 2) return double.infinity;
    return _projectOntoRoute(point, route).snapMeters;
  }

  /// Splits [route] at the closest projected position of [rider] into:
  /// - `completed`: path from route start up to the rider's projected point.
  /// - `remaining`: path from the rider's projected point to the destination.
  ///
  /// When [route] has fewer than 2 vertices, returns empty `completed` and
  /// `remaining` equal to [route].
  static ({List<Geographic> completed, List<Geographic> remaining})
  splitRouteAtRider(Geographic rider, List<Geographic> route) {
    if (route.length < 2) {
      return (completed: const [], remaining: route);
    }

    final projection = _projectOntoRoute(rider, route);
    final projected = Geographic(
      lon: projection.projLon,
      lat: projection.projLat,
    );
    final segIndex = projection.segIndex;

    bool isSamePoint(Geographic a, Geographic b) =>
        (a.lat - b.lat).abs() < 1e-7 && (a.lon - b.lon).abs() < 1e-7;

    final completed = <Geographic>[...route.sublist(0, segIndex + 1)];
    if (!isSamePoint(completed.last, projected)) {
      completed.add(projected);
    }

    final remaining = <Geographic>[projected];
    final tailStart = segIndex + 1;
    for (var i = tailStart; i < route.length; i++) {
      final pt = route[i];
      if (i == tailStart && isSamePoint(projected, pt)) continue;
      remaining.add(pt);
    }

    return (
      completed: completed.length >= 2 ? completed : const [],
      remaining: remaining.length >= 2 ? remaining : const [],
    );
  }

  /// Projects [rider] onto [route] and returns the remaining distance along the
  /// polyline to its end (plus snap offset). Falls back to road-factored
  /// Haversine distance when [route] has fewer than 2 vertices.
  static double remainingRouteMeters(
    Geographic rider,
    List<Geographic> route,
    Geographic destination,
  ) {
    if (route.length < 2) {
      return haversineMeters(
            rider.lat,
            rider.lon,
            destination.lat,
            destination.lon,
          ) *
          1.28;
    }

    final projection = _projectOntoRoute(rider, route);
    var total = projection.snapMeters;
    final nextVertex = route[projection.segIndex + 1];
    total += haversineMeters(
      projection.projLat,
      projection.projLon,
      nextVertex.lat,
      nextVertex.lon,
    );

    for (var j = projection.segIndex + 1; j < route.length - 1; j++) {
      total += haversineMeters(
        route[j].lat,
        route[j].lon,
        route[j + 1].lat,
        route[j + 1].lon,
      );
    }

    return total;
  }

  /// Incorporates a new rider GPS sample into the EMA speed tracker.
  void updateSample(RiderLocationSample sample) {
    final prev = _lastSample;
    if (prev != null && !sample.recordedAt.isAfter(prev.recordedAt)) {
      return;
    }

    double? instantSpeedKph;
    if (sample.speedKph != null &&
        sample.speedKph!.isFinite &&
        sample.speedKph! >= 0 &&
        sample.speedKph! <= 140) {
      instantSpeedKph = sample.speedKph!;
    } else if (prev != null) {
      final dtSeconds =
          sample.recordedAt.difference(prev.recordedAt).inMilliseconds / 1000.0;
      if (dtSeconds >= 1.0 && dtSeconds <= 120.0) {
        final distMeters = haversineMeters(
          prev.lat,
          prev.lng,
          sample.lat,
          sample.lng,
        );
        if (distMeters >= 3.0) {
          instantSpeedKph = ((distMeters / dtSeconds) * 3.6).clamp(0.0, 140.0);
        } else {
          instantSpeedKph = 0.0;
        }
      }
    }

    if (instantSpeedKph != null) {
      _smoothedSpeedKph = _smoothedSpeedKph == null
          ? instantSpeedKph
          : (_emaAlpha * instantSpeedKph +
                (1.0 - _emaAlpha) * _smoothedSpeedKph!);
    }

    _lastSample = sample;
  }

  /// Computes current [DeliveryTelemetry] for the active leg.
  DeliveryTelemetry compute({
    required String orderStatus,
    required Geographic origin,
    required Geographic destination,
    required List<Geographic> route,
    required bool isLiveGps,
    double? routeDistanceMeters,
    double? routeDurationSeconds,
    double? heading,
    DateTime? now,
  }) {
    final double remainingMeters;
    if (route.length >= 2) {
      remainingMeters = remainingRouteMeters(origin, route, destination);
    } else if (routeDistanceMeters != null && routeDistanceMeters > 0) {
      remainingMeters = routeDistanceMeters;
    } else {
      remainingMeters =
          haversineMeters(
            origin.lat,
            origin.lon,
            destination.lat,
            destination.lon,
          ) *
          1.28;
    }

    final double baselineSpeedKph;
    if (routeDistanceMeters != null &&
        routeDistanceMeters > 0 &&
        routeDurationSeconds != null &&
        routeDurationSeconds > 0) {
      baselineSpeedKph = ((routeDistanceMeters / routeDurationSeconds) * 3.6)
          .clamp(12.0, 45.0);
    } else {
      baselineSpeedKph = _defaultBaselineKph;
    }

    final liveSpeed = isLiveGps ? _smoothedSpeedKph : null;
    final isMoving = liveSpeed != null && liveSpeed >= _movingThresholdKph;
    final isStopped =
        isLiveGps && liveSpeed != null && liveSpeed < _movingThresholdKph;

    final effectiveSpeedKph = isMoving
        ? (0.75 * liveSpeed + 0.25 * baselineSpeedKph).clamp(6.0, 75.0)
        : baselineSpeedKph;

    final int etaMinutes;
    if (remainingMeters <= 50.0) {
      etaMinutes = 0;
    } else {
      var etaSeconds = (remainingMeters / 1000.0) / effectiveSpeedKph * 3600.0;
      if (isStopped && remainingMeters > 150.0) {
        etaSeconds += 60.0;
      }
      etaMinutes = (etaSeconds / 60.0).ceil().clamp(1, 999);
    }

    final currentTime = now ?? DateTime.now();
    return DeliveryTelemetry(
      remainingMeters: remainingMeters,
      etaMinutes: etaMinutes,
      arrivalTime: currentTime.add(Duration(minutes: etaMinutes)),
      speedKph: liveSpeed,
      isMoving: isMoving,
      isLiveGps: isLiveGps,
      heading: heading,
      phaseLabel: _phaseLabelFor(orderStatus),
    );
  }

  static String _phaseLabelFor(String status) {
    switch (status) {
      case 'rider_assigned':
        return 'Rumbo a la tienda';
      case 'picked_up':
      case 'on_the_way':
        return 'En camino hacia ti';
      case 'failed_delivery':
        return 'Reintentando entrega';
      default:
        return 'Preparando en tienda';
    }
  }

  static double _toRad(double deg) => deg * math.pi / 180.0;
}

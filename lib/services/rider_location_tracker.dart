import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// One GPS reading of the rider's device.
@immutable
class RiderFix {
  const RiderFix({
    required this.lat,
    required this.lng,
    required this.recordedAt,
    this.heading,
    this.accuracyMeters,
    this.speedKph,
  });

  factory RiderFix.fromPosition(Position position) {
    double? nonNegative(double value) =>
        value.isFinite && value >= 0 ? value : null;
    final speed = nonNegative(position.speed);
    final heading = nonNegative(position.heading);
    return RiderFix(
      lat: position.latitude,
      lng: position.longitude,
      recordedAt: DateTime.now(),
      heading: heading?.clamp(0, 359.99).toDouble(),
      accuracyMeters: nonNegative(position.accuracy)?.clamp(0, 9999).toDouble(),
      speedKph: speed == null ? null : (speed * 3.6).clamp(0, 200).toDouble(),
    );
  }

  final double lat;
  final double lng;
  final DateTime recordedAt;
  final double? heading;
  final double? accuracyMeters;
  final double? speedKph;

  /// Same fix, re-stamped now (heartbeat while the rider stands still).
  RiderFix refreshed() => RiderFix(
    lat: lat,
    lng: lng,
    recordedAt: DateTime.now(),
    heading: heading,
    accuracyMeters: accuracyMeters,
    speedKph: 0,
  );

  /// `rider_location` shape consumed by `LiveOrderMap`.
  Map<String, dynamic> toLiveJson() => {
    'lat': lat,
    'lng': lng,
    'heading': heading,
    'speed_kph': speedKph,
    'accuracy_meters': accuracyMeters,
    'recorded_at': recordedAt.toUtc().toIso8601String(),
  };
}

enum RiderGpsState { off, searching, live, denied, serviceDisabled }

typedef RiderFixUploader = Future<void> Function(RiderFix fix);

/// Follows the device position while the rider is on shift and, when
/// [sharing] is on (an active delivery), uploads it at most once per
/// [minUploadInterval] — the backend rejects bursts under 1.5 s and caps 45/min.
/// A heartbeat re-sends the last fix so a rider waiting at a store doesn't
/// vanish from the customer's map (which drops samples older than 2 min).
///
/// Readings are exposed through [fix] / [state] notifiers so GPS ticks only
/// repaint the widgets listening to them, never whole screens.
class RiderLocationTracker {
  RiderLocationTracker({
    required RiderFixUploader upload,
    Stream<Position> Function()? positionStream,
    Stream<ServiceStatus> Function()? serviceStatusStream,
    Future<RiderGpsState> Function()? ensurePermission,
    this.minUploadInterval = const Duration(seconds: 2),
    this.heartbeatInterval = const Duration(seconds: 12),
    DateTime Function()? clock,
  }) : _upload = upload,
       _positionStream = positionStream ?? _devicePositions,
       _serviceStatusStream = serviceStatusStream ?? _deviceServiceStatus,
       _ensurePermission = ensurePermission ?? _requestDevicePermission,
       _clock = clock ?? DateTime.now;

  final RiderFixUploader _upload;
  final Stream<Position> Function() _positionStream;
  final Stream<ServiceStatus> Function() _serviceStatusStream;
  final Future<RiderGpsState> Function() _ensurePermission;
  final DateTime Function() _clock;
  final Duration minUploadInterval;
  final Duration heartbeatInterval;

  final ValueNotifier<RiderFix?> fix = ValueNotifier<RiderFix?>(null);
  final ValueNotifier<RiderGpsState> state = ValueNotifier(RiderGpsState.off);

  StreamSubscription<Position>? _subscription;
  StreamSubscription<ServiceStatus>? _serviceStatusSub;
  Timer? _uploadTimer;
  Timer? _heartbeat;
  RiderFix? _pending;
  DateTime? _lastUploadAt;
  bool _uploading = false;
  bool _sharing = false;
  int _generation = 0;

  bool get sharing => _sharing;
  bool get isRunning => _subscription != null;

  /// Turns uploading on/off. Turning it on pushes the latest fix right away
  /// (within the throttle window) so the customer sees the rider instantly.
  set sharing(bool value) {
    if (_sharing == value) return;
    _sharing = value;
    if (value) {
      _pending = fix.value;
      _scheduleUpload();
      // Checked at upload cadence so a still rider is re-sent as soon as
      // [heartbeatInterval] passes, not up to twice that.
      _heartbeat = Timer.periodic(minUploadInterval, (_) => _beat());
    } else {
      _cancelUploads();
    }
  }

  /// Starts following the device and watches OS location-service toggles so
  /// turning GPS off/on in system settings is reflected immediately. Safe to
  /// call repeatedly.
  Future<void> start() async {
    _watchServiceStatus();
    if (_subscription != null) return;
    final generation = ++_generation;
    state.value = RiderGpsState.searching;
    final permission = await _ensurePermission();
    if (generation != _generation) return;
    if (permission != RiderGpsState.live) {
      state.value = permission;
      return;
    }
    _subscription = _positionStream().listen(
      (position) => _onFix(RiderFix.fromPosition(position)),
      onError: (Object error) {
        if (error is LocationServiceDisabledException) {
          unawaited(_subscription?.cancel());
          _subscription = null;
          state.value = RiderGpsState.serviceDisabled;
        } else {
          state.value = RiderGpsState.searching;
        }
      },
    );
  }

  /// Re-checks location service & permission when the app returns to foreground.
  /// If GPS is already running, stays silent without prompting again.
  Future<void> ensureActive() async {
    if (_subscription != null) return;
    await start();
  }

  void _watchServiceStatus() {
    if (_serviceStatusSub != null) return;
    try {
      _serviceStatusSub = _serviceStatusStream().listen(
        (status) {
          if (status == ServiceStatus.disabled) {
            unawaited(_subscription?.cancel());
            _subscription = null;
            state.value = RiderGpsState.serviceDisabled;
          } else if (status == ServiceStatus.enabled) {
            unawaited(start());
          }
        },
        onError: (_) {
          // Some platforms/tests do not emit service status events.
        },
      );
    } catch (_) {
      // Ignore on unsupported platforms/test harnesses.
    }
  }

  /// Asks again after a denial, sending the rider to system settings when the
  /// OS will no longer prompt (permanently denied, or location switched off).
  Future<void> retry() async {
    if (_subscription != null) return;
    if (state.value == RiderGpsState.serviceDisabled) {
      await Geolocator.openLocationSettings();
    } else if (state.value == RiderGpsState.denied &&
        await Geolocator.checkPermission() ==
            LocationPermission.deniedForever) {
      await Geolocator.openAppSettings();
    }
    await start();
  }

  /// Stops following the device and drops pending uploads.
  void stop() {
    _generation++;
    unawaited(_subscription?.cancel());
    _subscription = null;
    unawaited(_serviceStatusSub?.cancel());
    _serviceStatusSub = null;
    _sharing = false;
    _cancelUploads();
    fix.value = null;
    state.value = RiderGpsState.off;
  }

  void dispose() {
    stop();
    fix.dispose();
    state.dispose();
  }

  void _onFix(RiderFix next) {
    fix.value = next;
    state.value = RiderGpsState.live;
    if (!_sharing) return;
    _pending = next;
    _scheduleUpload();
  }

  void _beat() {
    final last = fix.value;
    if (!_sharing || last == null) return;
    final lastUpload = _lastUploadAt;
    if (lastUpload != null &&
        _clock().difference(lastUpload) < heartbeatInterval) {
      return;
    }
    _pending = last.refreshed();
    _scheduleUpload();
  }

  void _scheduleUpload() {
    if (!_sharing || _pending == null || _uploading || _uploadTimer != null) {
      return;
    }
    final last = _lastUploadAt;
    final wait = last == null
        ? Duration.zero
        : minUploadInterval - _clock().difference(last);
    if (wait <= Duration.zero) {
      unawaited(_flush());
    } else {
      _uploadTimer = Timer(wait, () {
        _uploadTimer = null;
        unawaited(_flush());
      });
    }
  }

  Future<void> _flush() async {
    final next = _pending;
    if (!_sharing || next == null || _uploading) return;
    _pending = null;
    _uploading = true;
    _lastUploadAt = _clock();
    final generation = _generation;
    try {
      await _upload(next);
    } catch (error) {
      // A dropped sample is superseded by the next one; the delivery itself
      // never depends on a single upload.
      debugPrint('RiderLocationTracker: upload skipped ($error)');
    } finally {
      if (generation == _generation) {
        _uploading = false;
        _scheduleUpload();
      }
    }
  }

  void _cancelUploads() {
    _uploadTimer?.cancel();
    _uploadTimer = null;
    _heartbeat?.cancel();
    _heartbeat = null;
    _pending = null;
    _uploading = false;
  }

  static Stream<Position> _devicePositions() {
    final LocationSettings settings;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        settings = AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 3,
          intervalDuration: const Duration(seconds: 2),
        );
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        settings = AppleSettings(
          accuracy: LocationAccuracy.high,
          activityType: ActivityType.otherNavigation,
          distanceFilter: 3,
          pauseLocationUpdatesAutomatically: false,
        );
      default:
        settings = const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 3,
        );
    }
    return Geolocator.getPositionStream(locationSettings: settings);
  }

  static Stream<ServiceStatus> _deviceServiceStatus() {
    return Geolocator.getServiceStatusStream();
  }

  static Future<RiderGpsState> _requestDevicePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return RiderGpsState.serviceDisabled;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever
        ? RiderGpsState.denied
        : RiderGpsState.live;
  }
}

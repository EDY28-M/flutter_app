import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../models/rider_models.dart';
import '../services/rider_api.dart';
import '../services/rider_location_tracker.dart';
import '../services/socket_service.dart';
import '../utils/rider_flow.dart';

/// Everything the rider console shows and does while signed in: profile and
/// shift, the shared order pool, the rider's own deliveries, and their
/// history. Live data arrives through the rider socket (BackendAdminweb
/// `riders_pool_room` + own user room); GPS lives in [tracker] notifiers so
/// position ticks never rebuild listeners of this provider.
class RiderDispatchProvider extends ChangeNotifier {
  RiderDispatchProvider({RiderLocationTracker? tracker, SocketService? socket})
    : tracker = tracker ?? RiderLocationTracker(upload: _uploadFix),
      _socket = socket ?? SocketService.rider;

  final RiderLocationTracker tracker;
  final SocketService _socket;

  static const Duration _safetyPollInterval = Duration(seconds: 45);
  static const Duration _eventDebounce = Duration(milliseconds: 300);

  RiderProfile? _profile;
  List<RiderOrder> _pool = const [];
  List<RiderOrder> _active = const [];
  List<RiderTrip>? _history;
  final Set<String> _busyOrderIds = <String>{};
  final Set<String> _skippedPoolIds = <String>{};
  Set<String>? _knownPoolIds;

  bool _attached = false;
  bool _loading = true;
  bool _togglingShift = false;
  bool _loadingHistory = false;
  String? _error;
  int _generation = 0;

  Future<void>? _refreshing;
  bool _refreshQueued = false;
  Timer? _eventDebounceTimer;
  Timer? _safetyPoll;
  AppLifecycleListener? _lifecycle;
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  RiderProfile? get profile => _profile;
  bool get isOnline => _profile?.isOnline ?? false;
  bool get isLoading => _loading;
  bool get isTogglingShift => _togglingShift;
  bool get isLoadingHistory => _loadingHistory;
  String? get error => _error;
  List<RiderOrder> get activeOrders => _active;
  List<RiderTrip>? get history => _history;
  bool get hasActiveDeliveries => _active.isNotEmpty;

  /// Pool offers the rider hasn't skipped on this device.
  List<RiderOrder> get pool => _pool
      .where((order) => !_skippedPoolIds.contains(order.id))
      .toList(growable: false);

  bool isBusy(String orderId) => _busyOrderIds.contains(orderId);

  RiderOrder? activeById(String orderId) {
    for (final order in _active) {
      if (order.id == orderId) return order;
    }
    return null;
  }

  /// Follows the rider session. Called from a `ProxyProvider.update`, so it
  /// never notifies synchronously.
  void bindSession({required bool signedIn}) {
    if (signedIn && !_attached) {
      _attach();
    } else if (!signedIn && _attached) {
      _detach();
    }
  }

  void _attach() {
    _attached = true;
    _generation++;
    _loading = true;
    _subscriptions
      ..add(_socket.orderStatusChanges.listen((_) => _onRemoteChange()))
      ..add(_socket.onReconnected.listen((_) => _onRemoteChange()));
    _lifecycle = AppLifecycleListener(
      onResume: () {
        unawaited(tracker.ensureActive());
        unawaited(refresh());
      },
    );
    unawaited(tracker.start());
    unawaited(_socket.connect());
    unawaited(refresh());
  }

  void _detach() {
    _attached = false;
    _generation++;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    _lifecycle?.dispose();
    _lifecycle = null;
    _eventDebounceTimer?.cancel();
    _safetyPoll?.cancel();
    _safetyPoll = null;
    _socket.disconnect();
    tracker.stop();
    _profile = null;
    _pool = const [];
    _active = const [];
    _history = null;
    _busyOrderIds.clear();
    _skippedPoolIds.clear();
    _knownPoolIds = null;
    _refreshQueued = false;
    _loading = true;
    _togglingShift = false;
    _error = null;
  }

  void _onRemoteChange() {
    _eventDebounceTimer?.cancel();
    _eventDebounceTimer = Timer(_eventDebounce, () => unawaited(refresh()));
  }

  /// Reloads profile, deliveries and (on shift) the pool. Concurrent calls
  /// coalesce, and a call arriving mid-flight queues exactly one more pass so
  /// the latest server state always wins.
  Future<void> refresh() {
    final inFlight = _refreshing;
    if (inFlight != null) {
      _refreshQueued = true;
      return inFlight;
    }
    final future = _doRefresh().whenComplete(() {
      _refreshing = null;
      if (_refreshQueued && _attached) {
        _refreshQueued = false;
        unawaited(refresh());
      }
    });
    _refreshing = future;
    return future;
  }

  Future<void> _doRefresh() async {
    if (!_attached) return;
    final generation = _generation;
    try {
      final results = await Future.wait<Object>([
        RiderApi.profile(),
        RiderApi.activeOrders(),
      ]);
      if (generation != _generation) return;
      _profile = results[0] as RiderProfile;
      _active = results[1] as List<RiderOrder>;

      if (isOnline) {
        final pool = await RiderApi.availableOrders();
        if (generation != _generation) return;
        _setPool(pool);
      } else {
        _setPool(const []);
      }
      _error = null;
    } catch (error) {
      if (generation != _generation) return;
      _error = _message(error);
    }
    _loading = false;
    _syncShiftSideEffects();
    notifyListeners();
  }

  void _setPool(List<RiderOrder> next) {
    final ids = next.map((order) => order.id).toSet();
    final known = _knownPoolIds;
    if (known != null && ids.difference(known).isNotEmpty) {
      unawaited(HapticFeedback.mediumImpact());
    }
    _knownPoolIds = ids;
    _skippedPoolIds.retainAll(ids);
    _pool = next;
  }

  /// Starts/ends GPS sharing and polling with the shift, and keeps the
  /// backend's busy/available flag in step with the rider's load.
  void _syncShiftSideEffects() {
    final profile = _profile;
    if (profile == null) return;
    // Keep rider GPS warm while signed in; never disable it when pausing shift.
    unawaited(tracker.start());
    if (profile.isOnline) {
      tracker.sharing = _active.isNotEmpty;
      _safetyPoll ??= Timer.periodic(
        _safetyPollInterval,
        (_) => unawaited(refresh()),
      );
      final desired = riderAvailabilityState(
        online: true,
        hasActiveDeliveries: _active.isNotEmpty,
      );
      final current = profile.isAvailable ? 'available' : 'busy';
      if (desired != current) unawaited(_pushAvailability(desired));
    } else {
      _safetyPoll?.cancel();
      _safetyPoll = null;
      tracker.sharing = false;
    }
  }

  Future<void> _pushAvailability(String state) async {
    final generation = _generation;
    try {
      await RiderApi.setAvailability(state);
      if (generation != _generation || _profile == null) return;
      _profile = _profile!.copyWith(
        isOnline: state != 'offline',
        isAvailable: state == 'available',
      );
    } catch (error) {
      debugPrint('RiderDispatchProvider: availability sync skipped ($error)');
    }
  }

  /// Starts or ends the shift. Ending is refused while carrying deliveries.
  Future<bool> setOnline(bool online) async {
    if (_togglingShift || _profile == null) return false;
    if (!online && _active.isNotEmpty) {
      _error = 'Termina tus entregas activas antes de cerrar el turno.';
      notifyListeners();
      return false;
    }
    _togglingShift = true;
    _error = null;
    notifyListeners();
    final generation = _generation;
    try {
      final state = riderAvailabilityState(
        online: online,
        hasActiveDeliveries: _active.isNotEmpty,
      );
      await RiderApi.setAvailability(state);
      if (generation != _generation) return false;
      _profile = _profile!.copyWith(
        isOnline: online,
        isAvailable: state == 'available',
      );
      if (online) {
        _knownPoolIds = null;
        _setPool(await RiderApi.availableOrders());
      } else {
        _setPool(const []);
      }
      if (generation != _generation) return false;
      _syncShiftSideEffects();
      return true;
    } catch (error) {
      if (generation == _generation) _error = _message(error);
      return false;
    } finally {
      if (generation == _generation) {
        _togglingShift = false;
        notifyListeners();
      }
    }
  }

  /// Ends the shift before signing out. Never throws.
  Future<void> endShiftForSignOut() async {
    if (!isOnline) return;
    try {
      await RiderApi.setAvailability('offline');
    } catch (_) {}
  }

  /// Takes a pool order. Returns the accepted delivery, or `null` when it
  /// failed (see [error]).
  Future<RiderOrder?> accept(RiderOrder order) async {
    final ok = await _run(order.id, () => RiderApi.accept(order.id));
    if (!ok) {
      _pool = _pool.where((o) => o.id != order.id).toList(growable: false);
      notifyListeners();
      return null;
    }
    return activeById(order.id);
  }

  /// Hides an offer on this device only; it stays open for other riders.
  void skip(String orderId) {
    _skippedPoolIds.add(orderId);
    notifyListeners();
  }

  /// Runs [action] on [order] and refreshes. Returns whether it succeeded.
  Future<bool> perform(RiderOrder order, RiderAction action) {
    return _run(order.id, () {
      switch (action.kind) {
        case RiderActionKind.release:
          return RiderApi.release(order.id);
        case RiderActionKind.status:
          return RiderApi.updateStatus(order.id, action.toStatus!);
      }
    });
  }

  Future<void> loadHistory() async {
    if (_loadingHistory) return;
    _loadingHistory = true;
    notifyListeners();
    final generation = _generation;
    try {
      final history = await RiderApi.history();
      if (generation != _generation) return;
      _history = history;
      _error = null;
    } catch (error) {
      if (generation == _generation) _error = _message(error);
    } finally {
      if (generation == _generation) {
        _loadingHistory = false;
        notifyListeners();
      }
    }
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  Future<bool> _run(String orderId, Future<void> Function() call) async {
    if (_busyOrderIds.contains(orderId)) return false;
    _busyOrderIds.add(orderId);
    _error = null;
    notifyListeners();
    final generation = _generation;
    var ok = false;
    try {
      await call();
      ok = true;
    } catch (error) {
      if (generation == _generation) {
        _error = error is RiderApiException && error.isConflict
            ? 'Este pedido ya cambió. Actualizamos tu lista.'
            : _message(error);
      }
    }
    if (generation != _generation) return false;
    await refresh();
    _busyOrderIds.remove(orderId);
    notifyListeners();
    return ok;
  }

  static Future<void> _uploadFix(RiderFix fix) => RiderApi.sendLocation(
    latitude: fix.lat,
    longitude: fix.lng,
    heading: fix.heading,
    accuracyMeters: fix.accuracyMeters,
    speedKph: fix.speedKph,
  );

  static String _message(Object error) {
    if (error is RiderApiException) return error.message;
    final text = '$error';
    if (text.contains('TimeoutException') ||
        text.contains('SocketException') ||
        text.contains('ClientException')) {
      return 'Sin conexión con FastGo. Reintentando…';
    }
    return 'Algo salió mal. Intenta de nuevo.';
  }

  @override
  void dispose() {
    if (_attached) _detach();
    tracker.dispose();
    super.dispose();
  }
}

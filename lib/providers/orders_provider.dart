import 'dart:async';

import 'package:flutter/foundation.dart';
import '../services/order_service.dart';
import '../services/socket_service.dart';

/// Signature of [OrderService.getMyOrders], injectable so tests can supply a
/// fake without touching the network.
typedef OrdersFetcher = Future<List<Map<String, dynamic>>> Function({
  String tab,
});

/// Holds the customer's "active" and "history" orders in one place so any
/// screen — the bottom-nav tab, the checkout flow, a socket event — can
/// trigger a reload without depending on `OrdersScreen`'s lifecycle.
///
/// Previously `OrdersScreen` lived inside `MainShell`'s `IndexedStack`, so
/// its `initState` (and therefore its first load) only ran once per app
/// session: switching to the "Pedidos" tab never refetched, and a freshly
/// placed order stayed invisible until the app restarted.
class OrdersProvider extends ChangeNotifier {
  OrdersProvider({OrdersFetcher? fetchOrders, this.listenToSocket = true})
    : _fetchOrders = fetchOrders ?? OrderService.getMyOrders;

  final OrdersFetcher _fetchOrders;

  /// Skipped in tests so a provider instance never touches the real socket.
  final bool listenToSocket;

  List<Map<String, dynamic>> _active = [];
  List<Map<String, dynamic>> _history = [];
  bool _isLoading = false;
  bool _hasLoaded = false;
  String? _lastError;
  bool _disposed = false;

  // A trigger arriving mid-fetch (tab switch + socket event landing at the
  // same time) queues exactly one more reload: the in-flight response may
  // predate it.
  bool _refreshInFlight = false;
  bool _reloadQueued = false;
  bool _socketSubscribed = false;
  // Bumped by clear() so an in-flight fetch can tell it's stale.
  int _generation = 0;

  StreamSubscription<Map<String, dynamic>>? _orderStatusSub;
  StreamSubscription<Map<String, dynamic>>? _riderLocationSub;
  StreamSubscription<void>? _reconnectSub;

  List<Map<String, dynamic>> get active => _active;
  List<Map<String, dynamic>> get history => _history;
  bool get isLoading => _isLoading;
  bool get hasLoaded => _hasLoaded;
  String? get lastError => _lastError;

  /// Loads both tabs. `silent` skips the full-screen spinner (`isLoading`)
  /// for background triggers: tab switch, pull-to-refresh, socket events.
  Future<void> load({bool silent = false}) async {
    if (listenToSocket) {
      if (!_socketSubscribed) _subscribeToSocket();
      // No-op if a socket already exists; revives it after a logout/login or
      // a server-side disconnect (the stream subscriptions survive both).
      SocketService.instance.connect();
    }

    if (_refreshInFlight) {
      _reloadQueued = true;
      return;
    }

    _refreshInFlight = true;
    if (!silent) {
      _isLoading = true;
      _safeNotify();
    }

    final generation = _generation;
    try {
      final results = await Future.wait([
        _fetchOrders(tab: 'active'),
        _fetchOrders(tab: 'history'),
      ]);
      // A logout happened mid-fetch: drop the previous account's response.
      if (generation != _generation) return;
      _active = results[0];
      _history = results[1];
      _lastError = null;
      _hasLoaded = true;
    } catch (e) {
      if (generation != _generation) return;
      // Keep whatever was loaded before; only surface the error.
      _lastError = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoading = false;
      _refreshInFlight = false;
      _safeNotify();
      if (_reloadQueued) {
        _reloadQueued = false;
        unawaited(load(silent: true));
      }
    }
  }

  /// Resets state on logout, so one account's orders never leak into the
  /// next session that logs in. Pass `notify: false` when called from a
  /// provider `update` callback, which runs during build.
  void clear({bool notify = true}) {
    _generation++;
    _reloadQueued = false;
    _active = [];
    _history = [];
    _isLoading = false;
    _hasLoaded = false;
    _lastError = null;
    if (notify) _safeNotify();
  }

  /// Applies an incoming `rider_location_updated` socket payload to the
  /// matching active order in-place without triggering an HTTP reload.
  @visibleForTesting
  void applyRiderLocationUpdate(Map<String, dynamic> event) {
    final orderId = event['order_id']?.toString();
    if (orderId == null || orderId.isEmpty) return;

    final index = _active.indexWhere(
      (order) => order['id']?.toString() == orderId,
    );
    if (index == -1) return;

    final updatedOrder = Map<String, dynamic>.from(_active[index]);
    updatedOrder['rider_location'] = {
      'lat': event['lat'],
      'lng': event['lng'],
      'heading': event['heading'],
      'speed_kph': event['speed_kph'],
      'accuracy_meters': event['accuracy_meters'],
      'recorded_at': event['recorded_at'],
    };

    final nextActive = List<Map<String, dynamic>>.from(_active);
    nextActive[index] = updatedOrder;
    _active = nextActive;
    _safeNotify();
  }

  void _subscribeToSocket() {
    _socketSubscribed = true;
    // Sockets aren't replayed while disconnected, so any status change or a
    // reconnect after being offline must trigger a fresh REST reload.
    _orderStatusSub = SocketService.instance.orderStatusChanges.listen(
      (_) => load(silent: true),
    );
    _riderLocationSub = SocketService.instance.riderLocationUpdates.listen(
      applyRiderLocationUpdate,
    );
    _reconnectSub = SocketService.instance.onReconnected.listen(
      (_) => load(silent: true),
    );
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _orderStatusSub?.cancel();
    _riderLocationSub?.cancel();
    _reconnectSub?.cancel();
    super.dispose();
  }
}

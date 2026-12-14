import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as socket_io;
import 'package:web_socket/web_socket.dart' show WebSocketConnectionClosed;

import '../config/app_config.dart';
import 'api_session.dart';

/// Owns one Socket.IO connection for one [ApiSession] and exposes its
/// order-status events as broadcast streams.
///
/// Both backends attach Socket.IO at the server ROOT (default `/socket.io`
/// path), not under any HTTP prefix, and join the socket to the caller's
/// rooms themselves based on the JWT sent in the handshake `auth` payload —
/// this client never sends a userId/role/room. The rider socket therefore
/// lands in BackendAdminweb's `riders_pool_room` automatically.
///
/// Events are not replayed while disconnected, so screens must re-fetch
/// state via REST whenever [onReconnected] fires.
class SocketService {
  SocketService._(this._session);

  /// Customer connection to app_backend.
  static final SocketService instance = SocketService._(ApiSession.customer);

  /// Rider connection to BackendAdminweb.
  static final SocketService rider = SocketService._(ApiSession.rider);

  final ApiSession _session;
  static const int _maxAuthRefreshAttempts = 3;
  static const Duration _authResetStabilityDelay = Duration(seconds: 3);

  socket_io.Socket? _socket;
  Timer? _authResetTimer;
  bool _connecting = false;
  bool _hasConnectedOnce = false;
  bool _refreshingAuth = false;
  int _authRefreshAttempts = 0;
  int _generation = 0;

  final _orderStatusController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _riderLocationController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _reconnectedController = StreamController<void>.broadcast();

  /// Emits the payload of every `order_status_changed` event received.
  Stream<Map<String, dynamic>> get orderStatusChanges =>
      _orderStatusController.stream;

  /// Emits the payload of every `rider_location_updated` event received.
  Stream<Map<String, dynamic>> get riderLocationUpdates =>
      _riderLocationController.stream;

  /// Fires after every successful connection that is NOT the first one for
  /// this instance, so screens know they may have missed events while the
  /// socket was offline and should re-fetch via REST.
  Stream<void> get onReconnected => _reconnectedController.stream;

  bool get isConnected => _socket?.connected ?? false;

  bool _isAuthError(dynamic error) {
    final text = '$error'.toLowerCase();
    return text.contains('jwt') ||
        text.contains('token') ||
        text.contains('auth') ||
        text.contains('unauthorized') ||
        text.contains('expired') ||
        text.contains('401') ||
        text.contains('403');
  }

  void _cancelAuthResetTimer() {
    _authResetTimer?.cancel();
    _authResetTimer = null;
  }

  void _dropSocket(socket_io.Socket socket) {
    if (!identical(_socket, socket)) return;
    _cancelAuthResetTimer();
    socket.dispose();
    _socket = null;
  }

  Future<void> _refreshAndReconnect(
    socket_io.Socket socket,
    int generation,
  ) async {
    if (_refreshingAuth || generation != _generation) return;
    _dropSocket(socket);
    if (_authRefreshAttempts >= _maxAuthRefreshAttempts) return;

    _refreshingAuth = true;
    _authRefreshAttempts++;
    try {
      final refreshed = await _session.refreshAccessToken();
      if (!refreshed || generation != _generation) return;
      unawaited(connect());
    } finally {
      if (generation == _generation) _refreshingAuth = false;
    }
  }

  /// Connects to the backend socket. No-op if a socket already exists (the
  /// library owns reconnection from there) or a connection attempt is in
  /// flight. No-op if there is no access token yet (e.g. logged out).
  Future<void> connect() async {
    // Guard on the socket's existence, not on `isConnected`: while the
    // handshake is pending — or while the library is retrying against a down
    // server — `isConnected` is false, and checking it would stack up
    // duplicate sockets, each delivering every event again.
    if (_connecting || _socket != null) return;

    // Claim the connecting lock BEFORE awaiting async storage reads so
    // concurrent callers cannot slip past the guard and leak sockets.
    _connecting = true;
    final generation = _generation;
    try {
      final token = await _session.accessToken;
      if (token == null || token.isEmpty || generation != _generation) return;

      // The socket lives at the server ROOT. A path component here would be
      // parsed by socket_io_client as a NAMESPACE (e.g. `/api`) rather than a
      // URL path, which the server doesn't have and would fail with "Invalid
      // namespace". Deriving the origin keeps this correct even if the base
      // URL ever gains a path.
      final origin = Uri.parse(_session.baseUrl).origin;

      final options = socket_io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          // Called again on every (re)connection attempt, including the
          // first one, so the handshake always carries the CURRENT access
          // token even if the session refreshed it while offline.
          .setAuthFn((callback) {
            unawaited(
              _session.accessToken.then(
                (currentToken) => callback({'token': currentToken ?? ''}),
              ),
            );
          });
      if (AppConfig.useNgrok) {
        options.setExtraHeaders({'ngrok-skip-browser-warning': 'true'});
      }

      // socket_io_client 3.1.6 closes an already-closed websocket without
      // awaiting it when the server goes away (e.g. API restart). The socket
      // and its timers live in this zone, so that one known error is dropped
      // here; anything else still reaches the app's uncaught-error handler.
      runZonedGuarded(
        () {
          final socket = socket_io.io(origin, options.build());
          _socket = socket;

          socket.onConnect((_) {
            if (!identical(_socket, socket)) return;
            // EventsGateway authenticates post-handshake and disconnects on invalid
            // JWTs; only reset the retry budget once the connection stays stable.
            _cancelAuthResetTimer();
            _authResetTimer = Timer(_authResetStabilityDelay, () {
              if (identical(_socket, socket) && socket.connected) {
                _authRefreshAttempts = 0;
              }
            });
            if (_hasConnectedOnce) {
              _reconnectedController.add(null);
            }
            _hasConnectedOnce = true;
          });

          socket.on('order_status_changed', (data) {
            final payload = _asStringKeyedMap(data);
            if (payload != null) _orderStatusController.add(payload);
          });

          socket.on('rider_location_updated', (data) {
            final payload = _asStringKeyedMap(data);
            if (payload != null) _riderLocationController.add(payload);
          });

          socket.onConnectError((error) {
            debugPrint('SocketService: connect_error -> $error');
            if (_isAuthError(error) && identical(_socket, socket)) {
              unawaited(_refreshAndReconnect(socket, generation));
            }
          });

          socket.onDisconnect((reason) {
            debugPrint('SocketService: disconnected ($reason)');
            if (!identical(_socket, socket)) return;
            _cancelAuthResetTimer();
            // The server kicked us (e.g. rejected/expired token). Drop the dead
            // socket and try refreshing the token before rebuilding it, rather than
            // looping forever with a stale JWT.
            if (reason == 'io server disconnect') {
              unawaited(_refreshAndReconnect(socket, generation));
            }
          });

          socket.connect();
        },
        (error, stack) {
          if (error is WebSocketConnectionClosed) return;
          Zone.current.handleUncaughtError(error, stack);
        },
      );
    } finally {
      if (generation == _generation) _connecting = false;
    }
  }

  Map<String, dynamic>? _asStringKeyedMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  /// Fully disconnects and disposes the socket (e.g. on logout), so a new
  /// login gets a fresh connection/identity instead of reusing stale auth.
  void disconnect() {
    _generation++;
    _cancelAuthResetTimer();
    _socket?.dispose();
    _socket = null;
    _hasConnectedOnce = false;
    _connecting = false;
    _refreshingAuth = false;
    _authRefreshAttempts = 0;
  }
}

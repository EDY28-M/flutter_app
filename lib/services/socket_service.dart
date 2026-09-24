import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as socket_io;

import '../config/app_config.dart';
import 'auth_service.dart';

/// App-wide singleton that owns the Socket.IO connection to the backend and
/// exposes order-status events as broadcast streams.
///
/// The backend attaches Socket.IO at the server ROOT (default `/socket.io`
/// path), not under the `/api` HTTP prefix, and joins the socket to the
/// caller's `user_<id>` room itself based on the JWT sent in the handshake
/// `auth` payload — this client never sends a userId/role/room.
///
/// Events are not replayed while disconnected, so screens must re-fetch
/// state via REST whenever [onReconnected] fires.
class SocketService {
  SocketService._internal();

  static final SocketService instance = SocketService._internal();

  socket_io.Socket? _socket;
  bool _connecting = false;
  bool _hasConnectedOnce = false;

  final _orderStatusController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _reconnectedController = StreamController<void>.broadcast();

  /// Emits the payload of every `order_status_changed` event received.
  Stream<Map<String, dynamic>> get orderStatusChanges =>
      _orderStatusController.stream;

  /// Fires after every successful connection that is NOT the first one for
  /// this instance, so screens know they may have missed events while the
  /// socket was offline and should re-fetch via REST.
  Stream<void> get onReconnected => _reconnectedController.stream;

  bool get isConnected => _socket?.connected ?? false;

  /// Connects to the backend socket. No-op if a socket already exists (the
  /// library owns reconnection from there) or a connection attempt is in
  /// flight. No-op if there is no access token yet (e.g. logged out).
  Future<void> connect() async {
    // Guard on the socket's existence, not on `isConnected`: while the
    // handshake is pending — or while the library is retrying against a down
    // server — `isConnected` is false, and checking it would stack up
    // duplicate sockets, each delivering every event again.
    if (_connecting || _socket != null) return;

    final token = await AuthService.accessToken;
    if (token == null || token.isEmpty) return;

    _connecting = true;
    try {
      // The socket lives at the server ROOT, not under `/api`. A path
      // component here would be parsed by socket_io_client as a NAMESPACE
      // (e.g. `/api`) rather than a URL path, which the server doesn't have
      // and would fail with "Invalid namespace". Deriving the origin keeps
      // this correct even if apiBaseUrl ever gains a path.
      final origin = Uri.parse(AppConfig.apiBaseUrl).origin;

      final socket = socket_io.io(
        origin,
        socket_io.OptionBuilder()
            .setTransports(['websocket'])
            .disableAutoConnect()
            // Called again on every (re)connection attempt, including the
            // first one, so the handshake always carries the CURRENT access
            // token even if it was refreshed by ApiClient while offline.
            .setAuthFn((callback) {
              unawaited(
                AuthService.accessToken.then(
                  (currentToken) => callback({'token': currentToken ?? ''}),
                ),
              );
            })
            .build(),
      );
      _socket = socket;

      socket.onConnect((_) {
        if (_hasConnectedOnce) {
          _reconnectedController.add(null);
        }
        _hasConnectedOnce = true;
      });

      socket.on('order_status_changed', (data) {
        final payload = _asStringKeyedMap(data);
        if (payload != null) _orderStatusController.add(payload);
      });

      socket.onConnectError((error) {
        debugPrint('SocketService: connect_error -> $error');
      });

      socket.onDisconnect((reason) {
        debugPrint('SocketService: disconnected ($reason)');
        // The server kicked us (e.g. rejected/expired token). The library
        // does NOT auto-reconnect in this case, so drop the dead socket and
        // let the next connect() — after a login or token refresh — build a
        // fresh one instead of no-op'ing against it forever.
        if (reason == 'io server disconnect' && identical(_socket, socket)) {
          socket.dispose();
          _socket = null;
        }
      });

      socket.connect();
    } finally {
      _connecting = false;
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
    _socket?.dispose();
    _socket = null;
    _hasConnectedOnce = false;
    _connecting = false;
  }
}

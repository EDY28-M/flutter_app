import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../core/app_navigator.dart';
import '../services/api_session.dart';
import '../services/rider_api.dart';

/// Rider session state, independent from the customer session: the rider
/// console takes over the UI while this one is signed in.
///
/// There is no rider login screen. The shared login on app_backend answers
/// with `user.role`, and [AuthProvider] hands rider sessions to [adopt].
class RiderSessionProvider extends ChangeNotifier {
  RiderSessionProvider() {
    _session.onSessionExpired = _handleExpired;
    unawaited(_restore());
  }

  static const _storage = ApiSession.secureStorage;
  static const _keyUser = 'rider_user';

  ApiSession get _session => ApiSession.rider;

  bool _isChecking = true;
  bool _isSignedIn = false;
  Map<String, dynamic>? _user;

  bool get isChecking => _isChecking;
  bool get isSignedIn => _isSignedIn;

  /// Login payload user (`first_name`, `vehicle_type`, …) for instant
  /// greetings before `/rider/me` loads.
  Map<String, dynamic>? get user => _user;

  @override
  void dispose() {
    if (_session.onSessionExpired == _handleExpired) {
      _session.onSessionExpired = null;
    }
    super.dispose();
  }

  Future<void> _restore() async {
    _isSignedIn = await _session.restore();
    if (_isSignedIn) {
      try {
        final raw = await _storage.read(key: _keyUser);
        final decoded = raw == null ? null : jsonDecode(raw);
        if (decoded is Map) _user = Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    _isChecking = false;
    notifyListeners();
  }

  /// Opens the rider console with a rider-scoped login [response]
  /// (`{access_token, refresh_token, user}`, optionally under `data`).
  Future<void> adopt(Map<String, dynamic> response) async {
    final data = response['data'] is Map
        ? Map<String, dynamic>.from(response['data'] as Map)
        : response;
    final access = data['access_token'] as String?;
    if (access == null || access.isEmpty) {
      throw Exception('Respuesta de inicio de sesión inválida');
    }
    await _session.saveTokens(access, data['refresh_token'] as String?);
    final user = data['user'];
    _user = user is Map ? Map<String, dynamic>.from(user) : null;
    if (_user != null) {
      await _storage.write(key: _keyUser, value: jsonEncode(_user));
    }
    _isSignedIn = true;
    notifyListeners();
  }

  /// Revokes the rider's session and returns to the welcome screen.
  Future<void> signOut() async {
    // A refresh token that dies during logout is not an expiry to announce.
    _isSignedIn = false;
    await RiderApi.logout();
    await _clearLocal();
    notifyListeners();
  }

  Future<void> deleteAccount() async {
    final response = await _session.delete(
      '/api/users/me',
      useAuth: true,
      baseUrl: AppConfig.apiBaseUrl,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        ApiSession.extractErrorMessage(
          response.body,
          'No se pudo eliminar tu cuenta. Intenta de nuevo.',
        ),
      );
    }
    _isSignedIn = false;
    await _clearLocal();
    notifyListeners();
  }

  void _handleExpired() {
    if (!_isSignedIn) return;
    unawaited(_clearLocal());
    notifyListeners();
    appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
    appMessengerKey.currentState?.showSnackBar(
      const SnackBar(
        content: Text('Tu sesión de repartidor terminó. Ingresa nuevamente.'),
      ),
    );
  }

  Future<void> _clearLocal() async {
    _isSignedIn = false;
    _user = null;
    await _session.clear();
    try {
      await _storage.delete(key: _keyUser);
    } catch (_) {}
  }
}

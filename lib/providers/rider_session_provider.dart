import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/app_navigator.dart';
import '../services/api_session.dart';
import '../services/rider_api.dart';

/// Rider sign-in state, independent from the customer [AuthProvider]: a
/// phone can hold both sessions and the rider console takes over the UI
/// while this one is signed in.
class RiderSessionProvider extends ChangeNotifier {
  RiderSessionProvider() {
    _session.onSessionExpired = _handleExpired;
    unawaited(_restore());
  }

  static const _storage = FlutterSecureStorage();
  static const _keyUser = 'rider_user';

  ApiSession get _session => ApiSession.rider;

  bool _isChecking = true;
  bool _isSignedIn = false;
  bool _isLoading = false;
  String? _error;
  Map<String, dynamic>? _user;

  bool get isChecking => _isChecking;
  bool get isSignedIn => _isSignedIn;
  bool get isLoading => _isLoading;
  String? get error => _error;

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

  Future<bool> signIn(String email, String password) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final data = await RiderApi.login(email.trim(), password);
      final access = data['access_token'] as String?;
      if (access == null || access.isEmpty) {
        throw const RiderApiException('Respuesta inválida del servidor');
      }
      await _session.saveTokens(access, data['refresh_token'] as String?);
      final user = data['user'];
      _user = user is Map ? Map<String, dynamic>.from(user) : null;
      if (_user != null) {
        await _storage.write(key: _keyUser, value: jsonEncode(_user));
      }
      _isSignedIn = true;
      return true;
    } catch (error) {
      _error = _friendly(error);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Revokes this device's rider session and returns to the previous app.
  Future<void> signOut() async {
    final refresh = await _session.refreshToken;
    if (refresh != null && refresh.isNotEmpty) {
      await RiderApi.logout(refresh);
    }
    await _clearLocal();
    notifyListeners();
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  void _handleExpired() {
    if (!_isSignedIn) return;
    unawaited(_clearLocal());
    _error = 'Tu sesión de repartidor terminó. Ingresa nuevamente.';
    notifyListeners();
    appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
  }

  Future<void> _clearLocal() async {
    _isSignedIn = false;
    _user = null;
    await _session.clear();
    try {
      await _storage.delete(key: _keyUser);
    } catch (_) {}
  }

  static String _friendly(Object error) {
    if (error is RiderApiException) return error.message;
    final text = '$error';
    if (text.contains('TimeoutException')) {
      return 'FastGo no respondió a tiempo. Revisa tu conexión.';
    }
    if (text.contains('SocketException') ||
        text.contains('ClientException') ||
        text.contains('Connection refused')) {
      return 'No se pudo conectar con FastGo. Intenta de nuevo.';
    }
    return 'No pudimos iniciar sesión. Intenta de nuevo.';
  }
}

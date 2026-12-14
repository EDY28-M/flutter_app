import 'dart:async';

import 'package:flutter/foundation.dart';
import '../core/app_navigator.dart';
import 'rider_session_provider.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/fcm_service.dart';
import '../services/socket_service.dart';
import '../services/store_service.dart';

class AuthProvider extends ChangeNotifier {
  bool _isLoading = false;
  bool _isCheckingAuth = true;
  String? _error;

  bool get isLoading => _isLoading;
  bool get isCheckingAuth => _isCheckingAuth;
  String? get error => _error;

  bool _isLoggedIn = false;
  bool get isLoggedIn => _isLoggedIn;

  bool _isGuest = false;
  bool get isGuest => _isGuest;
  bool get canBrowseCatalog => _isLoggedIn || _isGuest;

  Map<String, dynamic>? _user;
  Map<String, dynamic>? get user => _user;

  AuthProvider({required RiderSessionProvider riderSession})
    : _riderSession = riderSession {
    ApiClient.onSessionExpired = _handleSessionExpired;
    _checkAuth();
  }

  /// Receives rider sessions from the shared login.
  final RiderSessionProvider _riderSession;

  @override
  void dispose() {
    if (ApiClient.onSessionExpired == _handleSessionExpired) {
      ApiClient.onSessionExpired = null;
    }
    super.dispose();
  }

  void _handleSessionExpired() {
    if (!_isLoggedIn) return;
    SocketService.instance.disconnect();
    FCMService.instance.clearLocalToken();
    StoreService.clearCache();
    unawaited(AuthService.clearSession());
    _isLoggedIn = false;
    _user = null;
    _isLoading = false;
    _error = null;
    notifyListeners();
    appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
  }

  Future<void> _checkAuth() async {
    _isLoggedIn = await AuthService.isLoggedIn;
    _user = await AuthService.user;
    if (_isLoggedIn) _isGuest = false;
    _isCheckingAuth = false;
    notifyListeners();

    // Fire-and-forget: covers both session restore on app start and every
    // successful login/register (all auth methods call _checkAuth on success).
    // Never blocks the auth flow if the socket server or push service is unavailable.
    if (_isLoggedIn) {
      unawaited(SocketService.instance.connect());
      unawaited(FCMService.instance.syncTokenWithBackend());
    }
  }

  void enterGuestMode() {
    _isGuest = true;
    _error = null;
    notifyListeners();
  }

  void exitGuestMode() {
    if (!_isGuest) return;
    _isGuest = false;
    _error = null;
    notifyListeners();
  }

  /// One login for every account: app_backend's `user.role` decides whether
  /// the session opens the rider console or the customer app.
  Future<void> _completeSignIn(Map<String, dynamic> response) async {
    if (AuthService.isRiderSession(response)) {
      await _riderSession.adopt(response);
    } else {
      await _checkAuth();
    }
  }

  void _setLoading(bool v) {
    _isLoading = v;
    _error = null;
    notifyListeners();
  }

  void _setError(String e) {
    _error = _userFriendlyError(e);
    _isLoading = false;
    notifyListeners();
  }

  static String _userFriendlyError(String e) {
    if (e.contains('TimeoutException') || e.contains('Connection timeout')) {
      return 'FastGo no respondió a tiempo. Revisa tu conexión e intenta de nuevo.';
    }
    if (e.contains('SocketException') ||
        e.contains('ClientException') ||
        e.contains('Connection refused') ||
        e.contains('Failed host lookup')) {
      return 'No se pudo conectar con el servidor de FastGo. Intenta de nuevo cuando esté disponible.';
    }
    return e.replaceFirst('Exception: ', '');
  }

  Future<bool> signInWithGoogle() async {
    _setLoading(true);
    try {
      await _completeSignIn(await AuthService.signInWithGoogle());
      _setLoading(false);
      return true;
    } catch (e) {
      _setError(e.toString());
      return false;
    }
  }

  Future<bool> signInWithApple() async {
    _setLoading(true);
    try {
      await _completeSignIn(await AuthService.signInWithApple());
      _setLoading(false);
      return true;
    } catch (e) {
      _setError(e.toString());
      return false;
    }
  }

  /// Phone OTP signs in or, for a new number, creates the account.
  /// Returns null on failure; otherwise whether the account is new.
  Future<bool?> loginWithOtp(String phone, String code) async {
    _setLoading(true);
    try {
      final response = await AuthService.loginWithOtp(
        phoneE164: phone,
        otpCode: code,
      );
      await _completeSignIn(response);
      _setLoading(false);
      final data = response['data'] as Map<String, dynamic>? ?? response;
      return data['is_new_user'] == true;
    } catch (e) {
      _setError(e.toString());
      return null;
    }
  }

  Future<bool> saveName(String firstName, String lastName) async {
    _setLoading(true);
    try {
      await AuthService.updateName(firstName: firstName, lastName: lastName);
      await _checkAuth();
      _setLoading(false);
      return true;
    } catch (e) {
      _setError(e.toString());
      return false;
    }
  }

  Future<bool> loginWithEmail(String email, String password) async {
    _setLoading(true);
    try {
      await _completeSignIn(
        await AuthService.loginWithEmail(email: email, password: password),
      );
      _setLoading(false);
      return true;
    } catch (e) {
      _setError(e.toString());
      return false;
    }
  }

  Future<bool> registerWithEmail(
    String email,
    String password,
    String firstName,
    String lastName,
  ) async {
    _setLoading(true);
    try {
      await AuthService.register(
        firstName: firstName,
        lastName: lastName,
        authProvider: 'email',
        email: email,
        password: password,
      );
      await _checkAuth();
      _setLoading(false);
      return true;
    } catch (e) {
      _setError(e.toString());
      return false;
    }
  }

  Future<void> signOut() async {
    _setLoading(false);
    SocketService.instance.disconnect();
    StoreService.clearCache();
    await FCMService.instance.unregisterFromBackend();
    await AuthService.signOut();
    _isLoggedIn = false;
    _isGuest = false;
    _user = null;
    notifyListeners();
  }

  Future<void> deleteAccount() async {
    _setLoading(true);
    try {
      await AuthService.deleteAccount();
      SocketService.instance.disconnect();
      StoreService.clearCache();
      FCMService.instance.clearLocalToken();
      _isLoggedIn = false;
      _isGuest = false;
      _user = null;
      _isLoading = false;
      _error = null;
      notifyListeners();
    } catch (e) {
      _setError(e.toString());
      rethrow;
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}

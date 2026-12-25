import 'dart:convert';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'api_client.dart';
import 'api_session.dart';
import 'store_service.dart';
import '../config/app_config.dart';

class AuthService {
  static const _storage = ApiSession.secureStorage;
  static const _keyUser = 'user';

  static final GoogleSignIn _googleSignIn = GoogleSignIn(
    serverClientId: AppConfig.googleWebClientId,
  );

  static Map<String, dynamic>? _user;

  static Future<String?> get accessToken => ApiSession.customer.accessToken;

  static Future<Map<String, dynamic>?> get user async {
    if (_user != null) return _user;
    try {
      final json = await _storage.read(key: _keyUser);
      if (json == null || json.isEmpty) return null;
      final decoded = jsonDecode(json);
      if (decoded is Map<String, dynamic>) {
        _user = decoded;
        return _user;
      }
    } on FormatException {
      try {
        await _storage.delete(key: _keyUser);
      } catch (_) {}
    } catch (_) {
      // Preserve persisted profile on transient keychain/storage errors.
    }
    return null;
  }

  static Future<bool> get isLoggedIn async {
    final token = await accessToken;
    return token != null && token.isNotEmpty;
  }

  /// Whether a login [response] opens the rider console (`user.role`).
  static bool isRiderSession(Map<String, dynamic> response) {
    final data = response['data'] as Map<String, dynamic>? ?? response;
    final user = data['user'];
    return user is Map && user['role'] == 'rider';
  }

  /// Persists a customer session; rider sessions belong to
  /// `RiderSessionProvider` and are left to the caller.
  static Future<void> _saveCustomerSession(
    Map<String, dynamic> response,
  ) async {
    if (isRiderSession(response)) return;
    await _saveSession(response);
  }

  static Future<void> _saveSession(Map<String, dynamic> response) async {
    final data = response['data'] as Map<String, dynamic>? ?? response;
    final access = data['access_token'] as String?;
    final refresh = data['refresh_token'] as String?;
    final userData = data['user'] as Map<String, dynamic>?;

    if (access != null) {
      await ApiSession.customer.saveTokens(access, refresh);
    }
    if (userData != null) {
      _user = userData;
      await _storage.write(key: _keyUser, value: jsonEncode(userData));
    }
  }

  static Future<void> clearSession() async {
    _user = null;
    await ApiSession.customer.clear();
    StoreService.clearCache();
    try {
      await _storage.delete(key: _keyUser);
    } catch (_) {}
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> signInWithGoogle() async {
    final account = await _googleSignIn.signIn();
    if (account == null) throw Exception('Cancelado por el usuario');

    final auth = await account.authentication;
    final idToken = auth.idToken;
    if (idToken == null) throw Exception('No se obtuvo id_token de Google');

    final response = await ApiClient.post(
      '/api/auth/google',
      body: {'id_token': idToken},
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      await _saveCustomerSession(json);
      return json;
    }
    throw Exception(
      ApiClient.extractErrorMessage(response.body, 'Error en Google Sign-In'),
    );
  }

  static Future<Map<String, dynamic>> signInWithApple() async {
    late final AuthorizationCredentialAppleID credential;
    try {
      credential = await SignInWithApple.getAppleIDCredential(
        scopes: const [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) {
        throw Exception('Cancelado por el usuario');
      }
      throw Exception('No se pudo iniciar sesión con Apple');
    } on SignInWithAppleException {
      throw Exception('Iniciar sesión con Apple no está disponible aquí');
    }

    final identityToken = credential.identityToken;
    if (identityToken == null || identityToken.isEmpty) {
      throw Exception('No se obtuvo el token de Apple');
    }

    final response = await ApiClient.post(
      '/api/auth/apple',
      body: {
        'identity_token': identityToken,
        if ((credential.givenName ?? '').trim().isNotEmpty)
          'first_name': credential.givenName!.trim(),
        if ((credential.familyName ?? '').trim().isNotEmpty)
          'last_name': credential.familyName!.trim(),
      },
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      await _saveCustomerSession(json);
      return json;
    }
    throw Exception(
      ApiClient.extractErrorMessage(response.body, 'Error en Apple Sign-In'),
    );
  }

  static Future<Map<String, dynamic>> sendOtp({
    required String target,
    required String channel,
    required String purpose,
  }) async {
    try {
      final response = await ApiClient.post(
        '/api/auth/otp/send',
        body: {'target': target, 'channel': channel, 'purpose': purpose},
      );

      final json = _parseJson(response.body, 'Error al enviar OTP');
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return json;
      }
      throw Exception(
        ApiClient.extractErrorMessage(response.body, 'Error al enviar OTP'),
      );
    } on FormatException catch (_) {
      throw Exception(
        'El servicio no está disponible en este momento. Intenta de nuevo en unos segundos.',
      );
    } on Exception catch (e) {
      if (e.toString().contains('SocketException') ||
          e.toString().contains('Connection') ||
          e.toString().contains('Timeout')) {
        throw Exception(
          'Sin conexión. Verifica tu acceso a internet e intenta de nuevo.',
        );
      }
      rethrow;
    }
  }

  static Map<String, dynamic> _parseJson(String body, String fallbackError) {
    try {
      return jsonDecode(body) as Map<String, dynamic>;
    } on FormatException {
      if (body.toLowerCase().contains('offline') || body.contains('<')) {
        throw Exception(
          'El servicio no está disponible en este momento. Intenta de nuevo en unos segundos.',
        );
      }
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> loginWithOtp({
    required String phoneE164,
    required String otpCode,
  }) async {
    final response = await ApiClient.post(
      '/api/auth/login',
      body: {'phone_e164': phoneE164, 'otp_code': otpCode},
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      await _saveCustomerSession(json);
      return json;
    }
    throw Exception(
      ApiClient.extractErrorMessage(response.body, 'Credenciales inválidas'),
    );
  }

  static Future<Map<String, dynamic>> register({
    required String firstName,
    required String lastName,
    required String authProvider,
    String? email,
    String? password,
  }) async {
    final body = <String, dynamic>{
      'first_name': firstName,
      'last_name': lastName,
      'auth_provider': authProvider,
    };
    if (email != null) body['email'] = email;
    if (password != null && password.isNotEmpty) body['password'] = password;

    final response = await ApiClient.post('/api/auth/register', body: body);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      await _saveSession(json);
      return json;
    }
    throw Exception(
      ApiClient.extractErrorMessage(response.body, 'Error al registrarse'),
    );
  }

  /// Saves the customer's name (phone sign-ups start without one) and keeps
  /// the stored session user in sync.
  static Future<void> updateName({
    required String firstName,
    required String lastName,
  }) async {
    final response = await ApiClient.patch(
      '/api/users/me',
      useAuth: true,
      body: {'first_name': firstName, 'last_name': lastName},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        ApiClient.extractErrorMessage(
          response.body,
          'No se pudo guardar tu nombre',
        ),
      );
    }
    final current = await user;
    if (current != null) {
      _user = {...current, 'first_name': firstName, 'last_name': lastName};
      await _storage.write(key: _keyUser, value: jsonEncode(_user));
    }
  }

  static Future<Map<String, dynamic>> loginWithEmail({
    required String email,
    required String password,
  }) async {
    final response = await ApiClient.post(
      '/api/auth/login',
      body: {'email': email, 'password': password},
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      await _saveCustomerSession(json);
      return json;
    }
    throw Exception(
      ApiClient.extractErrorMessage(response.body, 'Credenciales inválidas'),
    );
  }

  static Future<void> signOut() async {
    try {
      await ApiClient.post('/api/auth/logout', useAuth: true);
    } catch (_) {}
    await clearSession();
  }

  static Future<void> deleteAccount() async {
    final response = await ApiClient.delete('/api/users/me', useAuth: true);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        ApiClient.extractErrorMessage(
          response.body,
          'No se pudo eliminar tu cuenta. Intenta de nuevo.',
        ),
      );
    }
    await clearSession();
  }
}

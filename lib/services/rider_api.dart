import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/rider_models.dart';
import 'api_session.dart';

/// Error raised by the rider API with a message safe to show on screen.
class RiderApiException implements Exception {
  const RiderApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  /// Another rider took the order, or it moved on, before this request.
  bool get isConflict =>
      statusCode == 400 || statusCode == 404 || statusCode == 409;

  @override
  String toString() => message;
}

/// Thin typed client for BackendAdminweb's rider portal (`/rider/*`),
/// authenticated with [ApiSession.rider]. Riders sign in through the shared
/// app_backend login, which also owns refresh and logout.
class RiderApi {
  RiderApi._();

  static ApiSession get _session => ApiSession.rider;

  static dynamic _decode(http.Response response, String fallback) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw RiderApiException(
        ApiSession.extractErrorMessage(response.body, fallback),
        statusCode: response.statusCode,
      );
    }
    if (response.body.isEmpty) return null;
    return jsonDecode(response.body);
  }

  static List<Map<String, dynamic>> _list(dynamic decoded) => decoded is List
      ? decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(growable: false)
      : const [];

  /// Revokes the rider's sessions on app_backend. Never throws.
  static Future<void> logout() async {
    try {
      await _session.post(
        '/api/auth/logout',
        useAuth: true,
        baseUrl: AppConfig.apiBaseUrl,
      );
    } catch (_) {}
  }

  static Future<RiderProfile> profile() async {
    final response = await _session.get('/rider/me', useAuth: true);
    final decoded = _decode(response, 'No pudimos cargar tu perfil');
    return RiderProfile.fromJson(Map<String, dynamic>.from(decoded as Map));
  }

  static Future<List<RiderOrder>> availableOrders() async {
    final response = await _session.get(
      '/rider/orders/available?limit=30',
      useAuth: true,
    );
    return _list(
      _decode(response, 'No pudimos cargar los pedidos disponibles'),
    ).map(RiderOrder.fromJson).toList(growable: false);
  }

  static Future<List<RiderOrder>> activeOrders() async {
    final response = await _session.get(
      '/rider/orders/active?limit=10',
      useAuth: true,
    );
    return _list(
      _decode(response, 'No pudimos cargar tus entregas'),
    ).map(RiderOrder.fromJson).toList(growable: false);
  }

  static Future<List<RiderTrip>> history() async {
    final response = await _session.get(
      '/rider/orders/history?limit=50',
      useAuth: true,
    );
    return _list(
      _decode(response, 'No pudimos cargar tu historial'),
    ).map(RiderTrip.fromJson).toList(growable: false);
  }

  static Future<void> accept(String orderId) async {
    final response = await _session.post(
      '/rider/orders/$orderId/accept',
      useAuth: true,
    );
    _decode(response, 'No pudimos tomar este pedido');
  }

  static Future<void> release(String orderId) async {
    final response = await _session.post(
      '/rider/orders/$orderId/reject',
      useAuth: true,
    );
    _decode(response, 'No pudimos soltar este pedido');
  }

  static Future<void> updateStatus(String orderId, String status) async {
    final response = await _session.patch(
      '/rider/orders/$orderId/status',
      useAuth: true,
      body: {'status': status},
    );
    _decode(response, 'No pudimos actualizar la entrega');
  }

  static Future<void> setAvailability(String state) async {
    final response = await _session.patch(
      '/rider/availability',
      useAuth: true,
      body: {'state': state},
    );
    _decode(response, 'No pudimos cambiar tu estado');
  }

  static Future<void> sendLocation({
    required double latitude,
    required double longitude,
    double? heading,
    double? accuracyMeters,
    double? speedKph,
  }) async {
    final response = await _session.patch(
      '/rider/location',
      useAuth: true,
      body: {
        'latitude': latitude,
        'longitude': longitude,
        'heading': ?heading,
        'accuracy_meters': ?accuracyMeters,
        'speed_kph': ?speedKph,
      },
    );
    _decode(response, 'No pudimos compartir tu ubicación');
  }
}

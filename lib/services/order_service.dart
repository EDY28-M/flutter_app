import 'dart:convert';
import 'api_client.dart';

class OrderService {
  OrderService._();

  static Future<List<Map<String, dynamic>>> getHistory(String orderId) async {
    final res = await ApiClient.get(
      '/api/orders/$orderId/history',
      useAuth: true,
    );
    if (res.statusCode != 200) {
      throw Exception(
        ApiClient.extractErrorMessage(
          res.body,
          'No se pudo consultar el seguimiento',
        ),
      );
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(decoded['data'] as List);
  }

  static Future<List<Map<String, dynamic>>> getMyOrders({
    String tab = 'active',
  }) async {
    final res = await ApiClient.get('/api/orders?tab=$tab', useAuth: true);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final data = jsonDecode(res.body);
      final list = data is List ? data : (data['data'] as List? ?? []);
      return List<Map<String, dynamic>>.from(list);
    }
    // Surface failures instead of silently returning an empty list, so
    // callers (OrdersProvider) can show an error state instead of a
    // permanently empty "no orders" screen.
    throw Exception(
      ApiClient.extractErrorMessage(
        res.body,
        'No se pudieron cargar tus pedidos',
      ),
    );
  }

  static Future<Map<String, dynamic>?> getOrder(String orderId) async {
    final res = await ApiClient.get('/api/orders/$orderId', useAuth: true);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) return null;
      // Every 2xx response from app_backend is wrapped by the global
      // TransformInterceptor as {success, data, timestamp} — unwrap it.
      // `decoded is Map<String, dynamic>` is true for the wrapper itself,
      // so that check alone can't tell "already unwrapped" from "wrapped".
      final inner = decoded['data'];
      return inner is Map<String, dynamic> ? inner : decoded;
    }
    if (res.statusCode == 404) return null;
    throw Exception(
      ApiClient.extractErrorMessage(res.body, 'No se pudo consultar tu pedido'),
    );
  }

  static Future<Map<String, dynamic>> createOrder({
    required String cartId,
    required String deliveryAddressId,
    String? notes,
    double? expectedTotal,
    int redeemPoints = 0,
  }) async {
    final body = {
      'cart_id': cartId,
      'delivery_address_id': deliveryAddressId,
      'notes': ?notes,
      'expected_total_amount': ?expectedTotal,
      if (redeemPoints > 0) 'redeem_points': redeemPoints,
    };
    final res = await ApiClient.post('/api/orders', body: body, useAuth: true);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final inner = decoded['data'];
      return inner is Map<String, dynamic> ? inner : decoded;
    }
    throw Exception(
      ApiClient.extractErrorMessage(res.body, 'Error al crear pedido'),
    );
  }

  static Future<Map<String, dynamic>> quote({
    required String cartId,
    required String addressId,
    int redeemPoints = 0,
  }) async {
    final res = await ApiClient.post(
      '/api/checkout/quote',
      useAuth: true,
      body: {
        'cart_id': cartId,
        'delivery_address_id': addressId,
        if (redeemPoints > 0) 'redeem_points': redeemPoints,
      },
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
        ApiClient.extractErrorMessage(res.body, 'No se pudo cotizar tu pedido'),
      );
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    return Map<String, dynamic>.from(decoded['data'] as Map);
  }

  static Future<Map<String, dynamic>?> getReview(String orderId) async {
    final res = await ApiClient.get(
      '/api/orders/$orderId/review',
      useAuth: true,
    );
    if (res.statusCode != 200) {
      throw Exception(
        ApiClient.extractErrorMessage(
          res.body,
          'No se pudo consultar tu valoración',
        ),
      );
    }
    final data = (jsonDecode(res.body) as Map)['data'];
    return data is Map ? Map<String, dynamic>.from(data) : null;
  }

  static Future<void> submitReview(
    String orderId,
    int rating,
    String comment,
  ) async {
    final res = await ApiClient.post(
      '/api/orders/$orderId/review',
      useAuth: true,
      body: {
        'rating': rating,
        if (comment.trim().isNotEmpty) 'comment': comment.trim(),
      },
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
        ApiClient.extractErrorMessage(
          res.body,
          'No se pudo guardar tu valoración',
        ),
      );
    }
  }

  /// Cancels an order via `PATCH /api/orders/:id/cancel`. Only succeeds
  /// while the order is still `pending_store_acceptance` on the backend.
  ///
  /// Returns `{'success': true, 'data': <order>}` on success, or
  /// `{'success': false, 'statusCode': <int>, 'message': <String>}` on
  /// failure (400 wrong status, 404 not the caller's order, 409 status
  /// changed concurrently).
  static Future<Map<String, dynamic>> cancelOrder(
    String orderId, {
    String? reason,
  }) async {
    final body = <String, dynamic>{
      if (reason != null && reason.isNotEmpty) 'reason': reason,
    };
    final res = await ApiClient.patch(
      '/api/orders/$orderId/cancel',
      body: body,
      useAuth: true,
    );

    Map<String, dynamic> json;
    try {
      final decoded = jsonDecode(res.body);
      json = decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      json = {};
    }

    if (res.statusCode >= 200 && res.statusCode < 300) {
      final data = json['data'] ?? json;
      return {
        'success': true,
        'data': data is Map<String, dynamic> ? data : <String, dynamic>{},
      };
    }
    return {
      'success': false,
      'statusCode': res.statusCode,
      'message': ApiClient.extractErrorMessage(
        res.body,
        'No se pudo cancelar el pedido',
      ),
    };
  }
}

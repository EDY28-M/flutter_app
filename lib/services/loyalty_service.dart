import 'dart:convert';

import 'api_client.dart';

class LoyaltyService {
  LoyaltyService._();

  static Map<String, dynamic>? _unwrapMap(dynamic decoded) {
    if (decoded is! Map) return null;
    final map = Map<String, dynamic>.from(decoded);
    final inner = map['data'];
    if (inner is Map) return Map<String, dynamic>.from(inner);
    return map;
  }

  static Future<Map<String, dynamic>?> getMyLoyalty() async {
    final res = await ApiClient.get('/api/users/me/loyalty', useAuth: true);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return _unwrapMap(jsonDecode(res.body));
    }
    return null;
  }

  /// Tarifa real del backend. Null si no se pudo cotizar.
  static Future<double?> quoteDeliveryFee(double subtotal) async {
    final res = await ApiClient.get(
      '/api/users/me/loyalty/delivery-fee?subtotal=${subtotal.toStringAsFixed(2)}',
      useAuth: true,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) return null;
    final fee = _unwrapMap(jsonDecode(res.body))?['delivery_fee_amount'];
    if (fee is num) return fee.toDouble();
    return null;
  }

  static Future<List<Map<String, dynamic>>> getRedeemableProducts() async {
    final res = await ApiClient.get(
      '/api/users/me/loyalty/redeemable-products',
      useAuth: true,
    );
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final root = _unwrapMap(jsonDecode(res.body)) ?? <String, dynamic>{};
      final list = root['items'] as List? ?? [];
      return List<Map<String, dynamic>>.from(list);
    }
    return [];
  }
}

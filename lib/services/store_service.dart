import 'dart:convert';
import 'api_client.dart';

class StoreService {
  StoreService._();

  static Future<List<Map<String, dynamic>>> getCategories() async {
    final res = await ApiClient.get('/api/stores/categories');
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final data = jsonDecode(res.body);
      final list = data is List ? data : (data['data'] as List? ?? []);
      return List<Map<String, dynamic>>.from(list);
    }
    return [];
  }

  static Future<List<Map<String, dynamic>>> getPopularStores({
    String? category,
  }) async {
    var path = '/api/stores/popular';
    if (category != null && category.isNotEmpty) {
      path += '?category=$category';
    }
    final res = await ApiClient.get(path);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final data = jsonDecode(res.body);
      final list = data is List ? data : (data['data'] as List? ?? []);
      return List<Map<String, dynamic>>.from(list);
    }
    return [];
  }

  static Future<List<Map<String, dynamic>>> getPopularProducts({
    int limit = 20,
  }) async {
    final res = await ApiClient.get('/api/stores/popular-products?limit=$limit');
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final data = jsonDecode(res.body);
      final list = data is List ? data : (data['data'] as List? ?? []);
      return List<Map<String, dynamic>>.from(list);
    }
    return [];
  }

  static Future<Map<String, dynamic>?> getStoreBySlug(String slug) async {
    final res = await ApiClient.get('/api/stores/by-slug/$slug');
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) return null;
      final inner = decoded['data'];
      return inner is Map<String, dynamic> ? inner : decoded;
    }
    return null;
  }

  static Future<List<Map<String, dynamic>>> getOffers() async {
    final res = await ApiClient.get('/api/stores/offers');
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final data = jsonDecode(res.body);
      final list = data is List ? data : (data['data'] as List? ?? []);
      return List<Map<String, dynamic>>.from(list);
    }
    return [];
  }

  static Future<List<Map<String, dynamic>>> getProductsByCategory(String categoryCode) async {
    final res = await ApiClient.get('/api/stores/products/by-category/$categoryCode');
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final data = jsonDecode(res.body);
      final list = data is List ? data : (data['data'] as List? ?? []);
      return List<Map<String, dynamic>>.from(list);
    }
    return [];
  }

  static Future<List<Map<String, dynamic>>> getCatalogItems(
    String storeId,
    String branchId, {
    String? categoryId,
  }) async {
    final query = StringBuffer(
      '/api/stores/catalog?store_id=$storeId&branch_id=$branchId',
    );
    if (categoryId != null && categoryId.isNotEmpty) {
      query.write('&category_id=$categoryId');
    }
    final res = await ApiClient.get(query.toString());
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final data = jsonDecode(res.body);
      final list = data is List ? data : (data['data'] as List? ?? []);
      return List<Map<String, dynamic>>.from(list);
    }
    return [];
  }

  static Future<List<Map<String, dynamic>>> getStoreProductCategories(String storeId) async {
    final res = await ApiClient.get('/api/stores/$storeId/product-categories');
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final data = jsonDecode(res.body);
      final list = data is List ? data : (data['data'] as List? ?? []);
      return List<Map<String, dynamic>>.from(list);
    }
    return [];
  }
}

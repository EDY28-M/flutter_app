import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'home_feed_cache.dart';
import 'search_index_service.dart';

/// Cached response wrapper: remembers when it was stored so [StoreService]
/// can tell a fresh hit from a stale one without a second timer/stream.
class _CacheEntry<T> {
  _CacheEntry(this.value) : storedAt = DateTime.now();

  final T value;
  final DateTime storedAt;

  bool isFresh([Duration ttl = StoreService._cacheTtl]) =>
      DateTime.now().difference(storedAt) < ttl;
}

class StoreService {
  StoreService._();

  /// How long a cached response is served before a normal (non-forced)
  /// call goes back to the network.
  ///
  /// Screens like the store catalog, a category's store list or "Ofertas"
  /// are pushed routes: Flutter tears them down and rebuilds them from
  /// scratch every time the user leaves and comes back, so without this
  /// cache every single re-entry re-fetched the same catalog and flashed
  /// its loading state again. A cache hit returns synchronously-fast and
  /// silently; [forceRefresh] on any getter below bypasses it (wired to
  /// each screen's pull-to-refresh).
  static const Duration _cacheTtl = Duration(minutes: 10);
  static const Duration _searchCacheTtl = Duration(minutes: 2);
  static const int _maxCacheEntries = 50;

  static final Map<String, _CacheEntry<List<Map<String, dynamic>>>> _listCache =
      {};
  static final Map<String, _CacheEntry<Map<String, dynamic>?>> _mapCache = {};
  static final Map<String, Future<List<Map<String, dynamic>>>> _inFlightList =
      {};
  static final Map<String, Future<Map<String, dynamic>?>> _inFlightMap = {};

  /// Drops every cached response.
  static void clearCache() {
    _listCache.clear();
    _mapCache.clear();
    SearchIndexService.clearCache();
  }

  static void _putBounded<T>(
    Map<String, _CacheEntry<T>> cache,
    String key,
    T value,
  ) {
    cache.remove(key);
    cache[key] = _CacheEntry(value);
    while (cache.length > _maxCacheEntries) {
      cache.remove(cache.keys.first);
    }
  }

  static Future<List<Map<String, dynamic>>> _cachedList(
    String key,
    Future<List<Map<String, dynamic>>> Function() fetch, {
    required bool forceRefresh,
    Duration ttl = _cacheTtl,
  }) {
    if (!forceRefresh) {
      final cached = _listCache[key];
      if (cached != null && cached.isFresh(ttl)) {
        return Future.value(cached.value);
      }
      final existing = _inFlightList[key];
      if (existing != null) return existing;
    }

    late final Future<List<Map<String, dynamic>>> future;
    future = fetch()
        .then((value) {
          _putBounded(_listCache, key, value);
          return value;
        })
        .whenComplete(() {
          if (identical(_inFlightList[key], future)) {
            _inFlightList.remove(key);
          }
        });
    _inFlightList[key] = future;
    return future;
  }

  static Future<Map<String, dynamic>?> _cachedMap(
    String key,
    Future<Map<String, dynamic>?> Function() fetch, {
    required bool forceRefresh,
  }) {
    if (!forceRefresh) {
      final cached = _mapCache[key];
      if (cached != null && cached.isFresh()) {
        return Future.value(cached.value);
      }
      final existing = _inFlightMap[key];
      if (existing != null) return existing;
    }

    late final Future<Map<String, dynamic>?> future;
    future = fetch()
        .then((value) {
          _putBounded(_mapCache, key, value);
          return value;
        })
        .whenComplete(() {
          if (identical(_inFlightMap[key], future)) {
            _inFlightMap.remove(key);
          }
        });
    _inFlightMap[key] = future;
    return future;
  }

  static List<Map<String, dynamic>> _decodeListBody(String body) {
    final data = jsonDecode(body);
    final list = data is List ? data : (data['data'] as List? ?? const []);
    return List<Map<String, dynamic>>.from(list);
  }

  static List<Map<String, dynamic>> _parseListResponse(
    String body,
    int statusCode,
    String fallbackError,
  ) {
    if (statusCode >= 200 && statusCode < 300) {
      return _decodeListBody(body);
    }
    throw Exception(ApiClient.extractErrorMessage(body, fallbackError));
  }

  static const int _isolateParseThresholdBytes = 64 * 1024;

  static Future<List<Map<String, dynamic>>> _parseListResponseInIsolate(
    String body,
    int statusCode,
    String fallbackError,
  ) async {
    if (statusCode >= 200 && statusCode < 300) {
      // Avoid isolate-spawn overhead (and VM safepoint stalls in debug mode)
      // on small payloads that decode in <1ms on the current isolate.
      if (kIsWeb || body.length <= _isolateParseThresholdBytes) {
        return _decodeListBody(body);
      }
      return Isolate.run(() => _decodeListBody(body));
    }
    throw Exception(ApiClient.extractErrorMessage(body, fallbackError));
  }

  static Future<List<Map<String, dynamic>>> getCategories({
    bool forceRefresh = false,
  }) {
    return _cachedList('categories', forceRefresh: forceRefresh, () async {
      final res = await ApiClient.get('/api/stores/categories');
      return _parseListResponse(
        res.body,
        res.statusCode,
        'No se pudieron cargar las categorías',
      );
    });
  }

  static Future<List<Map<String, dynamic>>> getPopularStores({
    String? category,
    bool forceRefresh = false,
  }) {
    return _cachedList(
      'popular_stores:${category ?? ''}',
      forceRefresh: forceRefresh,
      () async {
        var path = '/api/stores/popular';
        if (category != null && category.isNotEmpty) {
          path += '?category=${Uri.encodeQueryComponent(category)}';
        }
        final res = await ApiClient.get(path);
        return _parseListResponseInIsolate(
          res.body,
          res.statusCode,
          'No se pudieron cargar las tiendas',
        );
      },
    );
  }

  static Future<List<Map<String, dynamic>>> getPopularProducts({
    int limit = 20,
    int? perStore,
    bool forceRefresh = false,
  }) {
    final perStoreQuery = perStore == null ? '' : '&per_store=$perStore';
    return _cachedList(
      'popular_products:$limit$perStoreQuery',
      forceRefresh: forceRefresh,
      () async {
        final res = await ApiClient.get(
          '/api/stores/popular-products?limit=$limit$perStoreQuery',
        );
        return _parseListResponseInIsolate(
          res.body,
          res.statusCode,
          'No se pudieron cargar los productos',
        );
      },
    );
  }

  static Future<Map<String, dynamic>?> getStoreBySlug(
    String slug, {
    bool forceRefresh = false,
  }) {
    return _cachedMap(
      'store_by_slug:$slug',
      forceRefresh: forceRefresh,
      () async {
        final res = await ApiClient.get(
          '/api/stores/by-slug/${Uri.encodeComponent(slug)}',
        );
        if (res.statusCode == 404) return null;
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final decoded = jsonDecode(res.body);
          if (decoded is Map<String, dynamic>) {
            final inner = decoded['data'];
            if (inner is Map<String, dynamic>) return inner;
            return decoded;
          }
          return null;
        }
        throw Exception(
          ApiClient.extractErrorMessage(
            res.body,
            'No se pudo cargar la tienda',
          ),
        );
      },
    );
  }

  static Future<List<Map<String, dynamic>>> getOffers({
    bool forceRefresh = false,
  }) {
    return _cachedList('offers', forceRefresh: forceRefresh, () async {
      final res = await ApiClient.get('/api/stores/offers');
      return _parseListResponseInIsolate(
        res.body,
        res.statusCode,
        'No se pudieron cargar las ofertas',
      );
    });
  }

  /// Real offer totals per store (`store_id`, `store_name`, `offer_count`,
  /// `max_discount`), deepest discount first.
  static Future<List<Map<String, dynamic>>> getOffersSummary({
    bool forceRefresh = false,
  }) {
    return _cachedList('offers_summary', forceRefresh: forceRefresh, () async {
      final res = await ApiClient.get('/api/stores/offers/summary');
      return _parseListResponse(
        res.body,
        res.statusCode,
        'No se pudieron cargar las ofertas',
      );
    });
  }

  /// Everything the home screen shows, stored on disk for the next launch.
  static Future<HomeFeed> getHomeFeed({bool forceRefresh = false}) async {
    var complete = true;
    // Posters are extra: an offers failure must not hide the catalog.
    List<Map<String, dynamic>> withoutOffers(Object _) {
      complete = false;
      return [];
    }

    final feed = await Future.wait([
      getCategories(forceRefresh: forceRefresh),
      getPopularProducts(perStore: 15, forceRefresh: forceRefresh),
      getPopularStores(forceRefresh: forceRefresh),
      getOffers(forceRefresh: forceRefresh).catchError(withoutOffers),
      getOffersSummary(forceRefresh: forceRefresh).catchError(withoutOffers),
    ]);
    if (complete) unawaited(HomeFeedCache.save(feed));
    return feed;
  }

  static List<Map<String, dynamic>>? peekSearchCache(
    String query, {
    int limit = 30,
  }) {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) return const [];
    final key = 'search:$normalizedQuery:$limit';
    final cached = _listCache[key];
    if (cached != null && cached.isFresh(_searchCacheTtl)) {
      return cached.value;
    }
    return null;
  }

  static Future<List<Map<String, dynamic>>> searchProducts(
    String query, {
    int limit = 30,
  }) async {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) return [];

    final cachedStores = _listCache['popular_stores:']?.value;
    final isDirectoryOnly =
        cachedStores != null &&
        cachedStores.isNotEmpty &&
        cachedStores.every((s) => s['directory_only'] == true);
    if (isDirectoryOnly) {
      String normalize(String text) => text
          .toLowerCase()
          .replaceAll('á', 'a')
          .replaceAll('é', 'e')
          .replaceAll('í', 'i')
          .replaceAll('ó', 'o')
          .replaceAll('ú', 'u');
      final term = normalize(normalizedQuery);
      return [
        for (final store in cachedStores)
          for (final p
              in (store['preview_products'] as List? ?? const [])
                  .whereType<Map<String, dynamic>>())
            if (normalize(
              '${p['name']} ${store['name']} ${p['category_name']}',
            ).contains(term))
              {...p, 'store_name': store['name'], 'directory_store': store},
      ].take(limit).toList();
    }

    return _cachedList(
      'search:$normalizedQuery:$limit',
      forceRefresh: false,
      ttl: _searchCacheTtl,
      () async {
        final res = await ApiClient.get(
          '/api/products/search?q=${Uri.encodeQueryComponent(normalizedQuery)}&limit=$limit',
        );
        return _parseListResponseInIsolate(
          res.body,
          res.statusCode,
          'No se pudo realizar la búsqueda de productos',
        );
      },
    );
  }

  static Future<List<Map<String, dynamic>>> getProductsByCategory(
    String categoryCode, {
    bool forceRefresh = false,
  }) {
    return _cachedList(
      'products_by_category:$categoryCode',
      forceRefresh: forceRefresh,
      () async {
        final res = await ApiClient.get(
          '/api/stores/products/by-category/${Uri.encodeComponent(categoryCode)}',
        );
        return _parseListResponse(
          res.body,
          res.statusCode,
          'No se pudieron cargar los productos',
        );
      },
    );
  }

  static Future<List<Map<String, dynamic>>> getCatalogItems(
    String storeId,
    String branchId, {
    String? categoryId,
    bool forceRefresh = false,
  }) {
    return _cachedList(
      'catalog:$storeId:$branchId:${categoryId ?? ''}',
      forceRefresh: forceRefresh,
      () async {
        final query = StringBuffer(
          '/api/stores/catalog?store_id=${Uri.encodeQueryComponent(storeId)}'
          '&branch_id=${Uri.encodeQueryComponent(branchId)}',
        );
        if (categoryId != null && categoryId.isNotEmpty) {
          query.write('&category_id=${Uri.encodeQueryComponent(categoryId)}');
        }
        final res = await ApiClient.get(query.toString());
        return _parseListResponseInIsolate(
          res.body,
          res.statusCode,
          'No se pudo cargar el menú',
        );
      },
    );
  }

  static Future<List<Map<String, dynamic>>> getStoreProductCategories(
    String storeId, {
    bool forceRefresh = false,
  }) {
    return _cachedList(
      'product_categories:$storeId',
      forceRefresh: forceRefresh,
      () async {
        final res = await ApiClient.get(
          '/api/stores/${Uri.encodeComponent(storeId)}/product-categories',
        );
        return _parseListResponse(
          res.body,
          res.statusCode,
          'No se pudieron cargar las categorías de la tienda',
        );
      },
    );
  }

  static Future<List<Map<String, dynamic>>> getBranches(
    String storeId, {
    bool forceRefresh = false,
  }) {
    return _cachedList(
      'branches:$storeId',
      forceRefresh: forceRefresh,
      () async {
        final res = await ApiClient.get(
          '/api/stores/${Uri.encodeComponent(storeId)}/branches',
        );
        return _parseListResponse(
          res.body,
          res.statusCode,
          'No se pudieron cargar las sucursales de la tienda',
        );
      },
    );
  }
}

import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../models/search_product_item.dart';
import 'api_client.dart';

class _ParsedSearchIndex {
  final bool complete;
  final List<SearchProductItem> items;

  const _ParsedSearchIndex({required this.complete, required this.items});
}

class _ScoredItem {
  final SearchProductItem item;
  final int score;

  const _ScoredItem(this.item, this.score);
}

_ParsedSearchIndex _decodeSearchIndexBody(String body) {
  final decoded = jsonDecode(body);
  Map<String, dynamic>? payload;
  if (decoded is Map<String, dynamic>) {
    final inner = decoded['data'];
    payload = inner is Map<String, dynamic> ? inner : decoded;
  }
  if (payload == null) {
    return const _ParsedSearchIndex(complete: false, items: []);
  }
  final complete = payload['complete'] == true;
  final rawList = payload['items'];
  if (rawList is! List) {
    return _ParsedSearchIndex(complete: complete, items: const []);
  }
  final items = <SearchProductItem>[];
  for (final entry in rawList) {
    if (entry is Map<String, dynamic>) {
      items.add(SearchProductItem.fromJson(entry));
    } else if (entry is Map) {
      items.add(SearchProductItem.fromJson(Map<String, dynamic>.from(entry)));
    }
  }
  return _ParsedSearchIndex(
    complete: complete,
    items: List<SearchProductItem>.unmodifiable(items),
  );
}

/// Manages an in-memory catalog index for zero-latency local product search.
class SearchIndexService {
  SearchIndexService._();

  static const Duration _ttl = Duration(minutes: 10);
  static const int _isolateParseThresholdBytes = 64 * 1024;

  static List<SearchProductItem>? _items;
  static bool _complete = false;
  static DateTime? _loadedAt;
  static Future<void>? _inFlight;
  static int _generation = 0;

  /// Whether a local index is currently loaded in memory.
  static bool get hasIndex => _items != null;

  /// Whether the loaded index covers the entire active catalog on the server.
  static bool get isComplete => _items != null && _complete;

  /// Whether the currently loaded index is still within its freshness TTL.
  static bool get isFresh {
    final loadedAt = _loadedAt;
    return _items != null &&
        loadedAt != null &&
        DateTime.now().difference(loadedAt) < _ttl;
  }

  /// Downloads and builds the local search index if absent or stale.
  ///
  /// Concurrent calls coalesce onto a single in-flight request. Errors are
  /// handled quietly so fire-and-forget warmup never throws uncaught exceptions.
  static Future<void> warmUp({bool forceRefresh = false}) {
    if (!forceRefresh && isFresh) {
      return Future.value();
    }
    if (!forceRefresh && _inFlight != null) {
      return _inFlight!;
    }

    final generation = _generation;
    late final Future<void> future;
    future = _fetchIndex(generation).whenComplete(() {
      if (identical(_inFlight, future)) {
        _inFlight = null;
      }
    });
    _inFlight = future;
    return future;
  }

  static Future<void> _fetchIndex(int generation) async {
    try {
      final res = await ApiClient.get('/api/products/search-index');
      if (res.statusCode < 200 || res.statusCode >= 300) return;

      final body = res.body;
      final parsed = (!kIsWeb && body.length > _isolateParseThresholdBytes)
          ? await Isolate.run(() => _decodeSearchIndexBody(body))
          : _decodeSearchIndexBody(body);

      if (generation != _generation) return;

      _items = parsed.items;
      _complete = parsed.complete;
      _loadedAt = DateTime.now();
    } catch (_) {
      // Non-fatal: remote search remains available as fallback.
    }
  }

  /// Synchronously filters and ranks matching products from the local index.
  static List<SearchProductItem> searchLocal(String query, {int limit = 30}) {
    final items = _items;
    if (items == null || items.isEmpty || limit <= 0) return const [];

    final normalizedQuery = SearchText.normalize(query);
    if (normalizedQuery.isEmpty) return const [];

    final tokens = normalizedQuery.split(' ');
    final paddedQuery = ' $normalizedQuery';
    final scored = <_ScoredItem>[];

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      var matchesAll = true;
      for (var t = 0; t < tokens.length; t++) {
        if (!item.normAll.contains(tokens[t])) {
          matchesAll = false;
          break;
        }
      }
      if (!matchesAll) continue;

      final int score;
      if (item.normName.startsWith(normalizedQuery)) {
        score = 0;
      } else if (' ${item.normName}'.contains(paddedQuery)) {
        score = 1;
      } else {
        var allInName = true;
        for (var t = 0; t < tokens.length; t++) {
          if (!item.normName.contains(tokens[t])) {
            allInName = false;
            break;
          }
        }
        score = allInName ? 2 : 3;
      }

      scored.add(_ScoredItem(item, score));
    }

    scored.sort((a, b) {
      final scoreCmp = a.score.compareTo(b.score);
      if (scoreCmp != 0) return scoreCmp;
      return a.item.normName.compareTo(b.item.normName);
    });

    final count = scored.length < limit ? scored.length : limit;
    return List<SearchProductItem>.generate(
      count,
      (i) => scored[i].item,
      growable: false,
    );
  }

  /// Clears the cached index and invalidates any in-flight warmup response.
  static void clearCache() {
    _generation++;
    _items = null;
    _complete = false;
    _loadedAt = null;
    _inFlight = null;
  }

  /// Seeds the in-memory index directly for deterministic unit and widget tests.
  @visibleForTesting
  static void seedForTest(
    List<SearchProductItem> items, {
    bool complete = true,
  }) {
    _generation++;
    _items = List<SearchProductItem>.unmodifiable(items);
    _complete = complete;
    _loadedAt = DateTime.now();
    _inFlight = null;
  }
}

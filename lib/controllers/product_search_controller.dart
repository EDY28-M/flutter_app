import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/search_product_item.dart';
import '../services/search_index_service.dart';
import '../services/store_service.dart';

typedef RemoteProductSearchLoader =
    Future<List<SearchProductItem>> Function(String query, {int limit});

/// Immutable view state for [ProductSearchController].
class ProductSearchState {
  final String query;
  final List<SearchProductItem> results;
  final bool loading;
  final String? error;

  const ProductSearchState({
    this.query = '',
    this.results = const [],
    this.loading = false,
    this.error,
  });

  static const idle = ProductSearchState();

  bool get isIdle => query.isEmpty;
}

/// Coordinates zero-latency local index search with debounced remote fallback.
class ProductSearchController extends ValueNotifier<ProductSearchState> {
  static const int defaultSearchLimit = 30;
  static const Duration defaultDebounceDuration = Duration(milliseconds: 250);
  static const String _networkErrorMessage =
      'Revisa tu conexión e inténtalo otra vez.';

  final RemoteProductSearchLoader? _remoteLoader;
  final bool _useLocalIndex;
  final int _searchLimit;
  final Duration _debounceDuration;

  Timer? _debounce;
  int _request = 0;
  String _currentRawQuery = '';
  bool _disposed = false;

  ProductSearchController({
    RemoteProductSearchLoader? remoteLoader,
    bool useLocalIndex = true,
    int searchLimit = defaultSearchLimit,
    Duration debounceDuration = defaultDebounceDuration,
  }) : _remoteLoader = remoteLoader,
       _useLocalIndex = useLocalIndex,
       _searchLimit = searchLimit,
       _debounceDuration = debounceDuration,
       super(ProductSearchState.idle);

  /// Triggers background warmup of the local index when absent or stale.
  ///
  /// If warmup completes while a query is active without complete results,
  /// refreshes results locally without disrupting the user.
  void initialize() {
    if (_disposed || !_useLocalIndex) return;
    if (SearchIndexService.hasIndex && SearchIndexService.isFresh) return;

    final hadCompleteIndex = SearchIndexService.isComplete;
    unawaited(
      SearchIndexService.warmUp().then((_) {
        if (_disposed || !SearchIndexService.hasIndex) return;
        final activeQuery = _currentRawQuery.trim();
        if (activeQuery.isEmpty) return;

        final needsLocalRefresh =
            !hadCompleteIndex &&
            (value.loading ||
                value.error != null ||
                value.results.isEmpty ||
                value.query != activeQuery);
        if (needsLocalRefresh) {
          _applyLocalQuery(
            activeQuery,
            scheduleRemoteRefinement:
                !SearchIndexService.isComplete && activeQuery.length >= 2,
          );
        }
      }),
    );
  }

  /// Handles live text changes from the search field.
  void onQueryChanged(String raw) {
    if (_disposed) return;
    _currentRawQuery = raw;
    _debounce?.cancel();
    final q = raw.trim();
    ++_request;

    if (q.isEmpty) {
      if (!value.isIdle) {
        value = ProductSearchState.idle;
      }
      return;
    }

    if (_useLocalIndex && SearchIndexService.hasIndex) {
      _applyLocalQuery(
        q,
        scheduleRemoteRefinement:
            !SearchIndexService.isComplete && q.length >= 2,
      );
      return;
    }

    // Without a warm local index, avoid noisy 1-char remote catalog scans.
    if (q.length < 2) {
      if (value.loading) {
        value = ProductSearchState(
          query: value.query,
          results: value.results,
          loading: false,
          error: null,
        );
      }
      return;
    }

    if (_remoteLoader == null) {
      final cached = StoreService.peekSearchCache(q, limit: _searchLimit);
      if (cached != null) {
        value = ProductSearchState(
          query: q,
          results: _mapRawItems(cached),
          loading: false,
          error: null,
        );
        return;
      }
    }

    _debounce = Timer(_debounceDuration, () {
      if (!_disposed) {
        unawaited(_runRemoteSearch(q));
      }
    });
  }

  /// Executes an immediate search (e.g. keyboard submit, suggestion tap, retry).
  Future<void> submitQuery(String raw) async {
    if (_disposed) return;
    _currentRawQuery = raw;
    _debounce?.cancel();
    final q = raw.trim();

    if (q.isEmpty) {
      ++_request;
      value = ProductSearchState.idle;
      return;
    }

    if (_useLocalIndex &&
        SearchIndexService.hasIndex &&
        SearchIndexService.isComplete) {
      _applyLocalQuery(q, scheduleRemoteRefinement: false);
      return;
    }

    if (_useLocalIndex && SearchIndexService.hasIndex) {
      final localResults = SearchIndexService.searchLocal(
        q,
        limit: _searchLimit,
      );
      value = ProductSearchState(
        query: q,
        results: localResults,
        loading: false,
        error: null,
      );
    }

    await _runRemoteSearch(q);
  }

  /// Clears the active query and immediately returns to the idle state.
  void clear() {
    if (_disposed) return;
    _debounce?.cancel();
    _currentRawQuery = '';
    ++_request;
    if (!value.isIdle) {
      value = ProductSearchState.idle;
    }
  }

  void _applyLocalQuery(String q, {required bool scheduleRemoteRefinement}) {
    _debounce?.cancel();
    final request = ++_request;
    final localResults = SearchIndexService.searchLocal(q, limit: _searchLimit);
    value = ProductSearchState(
      query: q,
      results: localResults,
      loading: false,
      error: null,
    );

    if (scheduleRemoteRefinement) {
      _debounce = Timer(_debounceDuration, () {
        if (!_disposed && request == _request) {
          unawaited(_runQuietRemoteRefinement(q, request, localResults));
        }
      });
    }
  }

  Future<void> _runQuietRemoteRefinement(
    String q,
    int request,
    List<SearchProductItem> localResults,
  ) async {
    try {
      final remote = await _fetchRemote(q);
      if (_disposed || request != _request) return;
      final merged = _mergeResults(localResults, remote, _searchLimit);
      value = ProductSearchState(
        query: q,
        results: merged,
        loading: false,
        error: null,
      );
    } catch (_) {
      // Quiet refinement: keep already-rendered local results intact.
    }
  }

  Future<void> _runRemoteSearch(String q) async {
    _debounce?.cancel();
    final request = ++_request;
    final previousResults = value.results;
    value = ProductSearchState(
      query: q,
      results: previousResults,
      loading: true,
      error: null,
    );

    try {
      final data = await _fetchRemote(q);
      if (_disposed || request != _request) return;
      value = ProductSearchState(
        query: q,
        results: data,
        loading: false,
        error: null,
      );
    } catch (_) {
      if (_disposed || request != _request) return;
      value = ProductSearchState(
        query: q,
        results: const [],
        loading: false,
        error: _networkErrorMessage,
      );
    }
  }

  Future<List<SearchProductItem>> _fetchRemote(String q) async {
    final custom = _remoteLoader;
    if (custom != null) {
      return custom(q, limit: _searchLimit);
    }
    final raw = await StoreService.searchProducts(q, limit: _searchLimit);
    return _mapRawItems(raw);
  }

  static List<SearchProductItem> _mapRawItems(List<Map<String, dynamic>> raw) {
    return List<SearchProductItem>.generate(
      raw.length,
      (i) => SearchProductItem.fromJson(raw[i]),
      growable: false,
    );
  }

  static List<SearchProductItem> _mergeResults(
    List<SearchProductItem> local,
    List<SearchProductItem> remote,
    int limit,
  ) {
    if (local.isEmpty) {
      return remote.length <= limit ? remote : remote.sublist(0, limit);
    }
    final seen = <String>{for (final item in local) item.uniqueKey};
    final merged = <SearchProductItem>[...local];
    for (final item in remote) {
      if (merged.length >= limit) break;
      if (seen.add(item.uniqueKey)) {
        merged.add(item);
      }
    }
    return List<SearchProductItem>.unmodifiable(merged);
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    super.dispose();
  }
}

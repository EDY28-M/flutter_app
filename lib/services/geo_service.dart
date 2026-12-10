import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre/maplibre.dart';
import '../config/app_config.dart';
import 'api_client.dart';
import 'api_session.dart';

class _CachedRoute {
  const _CachedRoute({required this.data, required this.storedAt});

  final Map<String, dynamic> data;
  final DateTime storedAt;
}

class GeoService {
  static const style = String.fromEnvironment(
    'MAP_STYLE_URL',
    defaultValue: 'https://tiles.openfreemap.org/styles/bright',
  );

  static const riderStyle = String.fromEnvironment(
    'RIDER_MAP_STYLE_URL',
    defaultValue: 'https://tiles.openfreemap.org/styles/positron',
  );

  static const int _routeCacheMaxEntries = 24;
  static const Duration _routeCacheTtl = Duration(minutes: 2);
  static final Map<String, _CachedRoute> _routeCache = <String, _CachedRoute>{};
  static final Map<String, Future<Map<String, dynamic>>> _inFlightRoutes =
      <String, Future<Map<String, dynamic>>>{};

  @visibleForTesting
  static Future<Map<String, dynamic>> Function(Geographic from, Geographic to)?
  debugRouteFetcher;

  @visibleForTesting
  static DateTime Function()? debugClock;

  @visibleForTesting
  static void clearRouteCache() {
    _routeCache.clear();
    _inFlightRoutes.clear();
  }

  static DateTime _now() => debugClock?.call() ?? DateTime.now();

  static String _routeCacheKey(Geographic from, Geographic to) =>
      '${from.lat.toStringAsFixed(4)},${from.lon.toStringAsFixed(4)}'
      '->${to.lat.toStringAsFixed(4)},${to.lon.toStringAsFixed(4)}';

  /// Synchronously returns a non-expired cached route when available, updating
  /// its LRU recency.
  static Map<String, dynamic>? peekCachedRoute(Geographic from, Geographic to) {
    final key = _routeCacheKey(from, to);
    final cached = _routeCache[key];
    if (cached == null) return null;
    if (_now().difference(cached.storedAt) >= _routeCacheTtl) {
      _routeCache.remove(key);
      return null;
    }
    _routeCache.remove(key);
    _routeCache[key] = cached;
    return cached.data;
  }

  static void _putRouteCache(String key, Map<String, dynamic> data) {
    _routeCache.remove(key);
    _routeCache[key] = _CachedRoute(data: data, storedAt: _now());
    while (_routeCache.length > _routeCacheMaxEntries) {
      _routeCache.remove(_routeCache.keys.first);
    }
  }

  static Geographic? point(dynamic value) {
    if (value is! Map) return null;
    final lat = double.tryParse('${value['lat'] ?? value['latitude']}');
    final lng = double.tryParse('${value['lng'] ?? value['longitude']}');
    if (lat == null ||
        lng == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180) {
      return null;
    }
    return Geographic(lon: lng, lat: lat);
  }

  static Future<Geographic> currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('Activa la ubicación del dispositivo');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw StateError('Permiso de ubicación no concedido');
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
    return Geographic(lon: position.longitude, lat: position.latitude);
  }

  static Future<List<Map<String, dynamic>>> search(String query) async {
    final response = await ApiClient.get(
      '/api/geo/autocomplete?q=${Uri.encodeQueryComponent(query)}',
      useAuth: true,
    );
    if (response.statusCode != 200) throw StateError('Búsqueda no disponible');
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    return List<Map<String, dynamic>>.from(decoded['data'] as List);
  }

  static Future<Map<String, dynamic>> route(Geographic from, Geographic to) {
    final cached = peekCachedRoute(from, to);
    if (cached != null) {
      return Future<Map<String, dynamic>>.value(cached);
    }

    final key = _routeCacheKey(from, to);
    final inFlight = _inFlightRoutes[key];
    if (inFlight != null) return inFlight;

    late final Future<Map<String, dynamic>> request;
    request = _fetchRoute(from, to)
        .then((data) {
          _putRouteCache(key, data);
          return data;
        })
        .whenComplete(() {
          if (identical(_inFlightRoutes[key], request)) {
            _inFlightRoutes.remove(key);
          }
        });

    _inFlightRoutes[key] = request;
    return request;
  }

  static Future<Map<String, dynamic>> _fetchRoute(
    Geographic from,
    Geographic to,
  ) async {
    final fetcher = debugRouteFetcher;
    if (fetcher != null) {
      return fetcher(from, to);
    }
    // Street routing lives on app_backend, which accepts both the customer
    // and the rider token, so it runs as whichever identity is in use.
    final response = await ApiSession.active.post(
      '/api/geo/routes',
      baseUrl: AppConfig.apiBaseUrl,
      useAuth: true,
      body: {
        'origin': {'lat': from.lat, 'lng': from.lon},
        'destination': {'lat': to.lat, 'lng': to.lon},
      },
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Ruta no disponible');
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    return Map<String, dynamic>.from(decoded['data'] as Map);
  }
}

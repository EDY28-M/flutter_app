import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre/maplibre.dart';

import 'package:flutter_application/core/app_theme.dart';
import 'package:flutter_application/services/delivery_eta_calculator.dart';
import 'package:flutter_application/services/geo_service.dart';
import 'package:flutter_application/widgets/live_route_preview.dart';

void main() {
  tearDown(() {
    GeoService.debugRouteFetcher = null;
    GeoService.debugClock = null;
    GeoService.clearRouteCache();
  });

  group('GeoService.route LRU cache and coalescing', () {
    test('coalesces concurrent in-flight calls and serves cache hits', () async {
      var fetchCount = 0;
      final completer = Completer<Map<String, dynamic>>();
      GeoService.debugRouteFetcher = (from, to) {
        fetchCount++;
        return completer.future;
      };

      const origin = Geographic(lon: -75.9980, lat: -9.2950);
      const destination = Geographic(lon: -75.9910, lat: -9.2890);

      final first = GeoService.route(origin, destination);
      final second = GeoService.route(origin, destination);

      expect(fetchCount, 1);

      completer.complete({
        'coordinates': [
          {'lat': -9.2950, 'lng': -75.9980},
          {'lat': -9.2890, 'lng': -75.9910},
        ],
        'distance_meters': 1020.0,
        'duration_seconds': 180.0,
      });

      final results = await Future.wait([first, second]);
      expect(results[0]['distance_meters'], 1020.0);
      expect(results[1]['distance_meters'], 1020.0);

      // Subsequent call within TTL hits the LRU cache with zero extra fetches.
      final third = await GeoService.route(origin, destination);
      expect(third['distance_meters'], 1020.0);
      expect(fetchCount, 1);
    });

    test(
      'evicts least-recently-used entry past 24 entries and expires TTL',
      () async {
        var now = DateTime(2026, 12, 9, 12, 0, 0);
        GeoService.debugClock = () => now;
        var fetchCount = 0;
        GeoService.debugRouteFetcher = (from, to) async {
          fetchCount++;
          return {
            'coordinates': [
              {'lat': from.lat, 'lng': from.lon},
              {'lat': to.lat, 'lng': to.lon},
            ],
            'distance_meters': 500.0,
            'duration_seconds': 90.0,
          };
        };

        Geographic pointFor(int i) =>
            Geographic(lon: -75.9900 + i * 0.001, lat: -9.2900);
        const dest = Geographic(lon: -75.9500, lat: -9.2800);

        for (var i = 0; i < 24; i++) {
          await GeoService.route(pointFor(i), dest);
        }
        expect(fetchCount, 24);

        // Touch entry 0 so entry 1 becomes least recently used.
        await GeoService.route(pointFor(0), dest);
        expect(fetchCount, 24);

        // Adding a 25th distinct route evicts entry 1, keeping entry 0.
        await GeoService.route(pointFor(24), dest);
        expect(fetchCount, 25);
        expect(GeoService.peekCachedRoute(pointFor(0), dest), isNotNull);
        expect(GeoService.peekCachedRoute(pointFor(1), dest), isNull);

        // Advancing past 2-minute TTL expires cached routes.
        now = now.add(const Duration(minutes: 2, seconds: 1));
        expect(GeoService.peekCachedRoute(pointFor(0), dest), isNull);
      },
    );
  });

  group('LiveRoutePreview', () {
    testWidgets(
      'renders pure-Flutter route preview without MapLibreMap and emits live telemetry',
      (tester) async {
        GeoService.debugRouteFetcher = (from, to) async => {
          'coordinates': [
            {'lat': -9.2950, 'lng': -75.9980},
            {'lat': -9.2932, 'lng': -75.9962},
            {'lat': -9.2910, 'lng': -75.9935},
            {'lat': -9.2890, 'lng': -75.9910},
          ],
          'distance_meters': 1420.0,
          'duration_seconds': 240.0,
        };

        DeliveryTelemetry? reportedTelemetry;
        final order = <String, dynamic>{
          'id': 'ord-42',
          'status': 'on_the_way',
          'store_location': {'lat': -9.2950, 'lng': -75.9980},
          'delivery_location': {'lat': -9.2890, 'lng': -75.9910},
          'rider_location': {
            'lat': -9.2932,
            'lng': -75.9962,
            'speed_kph': 26.0,
            'heading': 45.0,
            'recorded_at': DateTime.now().toUtc().toIso8601String(),
          },
        };

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: SizedBox(
                width: 360,
                height: 185,
                child: LiveRoutePreview(
                  order: order,
                  onTelemetryChanged: (t) => reportedTelemetry = t,
                ),
              ),
            ),
          ),
        );

        // Allow async cached route fetch and post-frame telemetry callback.
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));

        expect(tester.takeException(), isNull);
        expect(find.byType(MapLibreMap), findsNothing);
        expect(find.byType(CustomPaint), findsWidgets);
        expect(find.text('EN VIVO'), findsOneWidget);
        expect(find.text('Tu casa'), findsOneWidget);
        expect(find.byIcon(Icons.storefront_rounded), findsOneWidget);
        expect(find.byIcon(Icons.home_rounded), findsOneWidget);
        expect(find.byIcon(Icons.two_wheeler_rounded), findsOneWidget);
        expect(find.byIcon(Icons.open_in_full_rounded), findsOneWidget);

        expect(reportedTelemetry, isNotNull);
        expect(reportedTelemetry!.isLiveGps, isTrue);
        expect(reportedTelemetry!.phaseLabel, 'En camino hacia ti');
        expect(reportedTelemetry!.formattedSpeed, '26 km/h');
        expect(find.textContaining('26 km/h'), findsOneWidget);
        expect(find.textContaining('En camino hacia ti'), findsOneWidget);
      },
    );

    testWidgets('hides HUD and expand badge when disabled', (tester) async {
      GeoService.debugRouteFetcher = (from, to) async => {
        'coordinates': [
          {'lat': -9.2950, 'lng': -75.9980},
          {'lat': -9.2890, 'lng': -75.9910},
        ],
        'distance_meters': 980.0,
        'duration_seconds': 180.0,
      };

      final order = <String, dynamic>{
        'id': 'ord-99',
        'status': 'on_the_way',
        'store_location': {'lat': -9.2950, 'lng': -75.9980},
        'delivery_location': {'lat': -9.2890, 'lng': -75.9910},
        'rider_location': {
          'lat': -9.2920,
          'lng': -75.9945,
          'speed_kph': 0.0,
          'recorded_at': DateTime.now().toUtc().toIso8601String(),
        },
      };

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 400,
              child: LiveRoutePreview(
                order: order,
                showExpandBadge: false,
                showHud: false,
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.takeException(), isNull);
      expect(find.byType(MapLibreMap), findsNothing);
      expect(find.text('EN VIVO'), findsNothing);
      expect(find.byIcon(Icons.open_in_full_rounded), findsNothing);
      expect(find.text('Tu casa'), findsOneWidget);
    });

    testWidgets('renders graceful fallback when order has no coordinates', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: SizedBox(
              width: 360,
              height: 185,
              child: LiveRoutePreview(
                order: {'id': 'ord-empty', 'status': 'preparing'},
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(MapLibreMap), findsNothing);
      expect(find.text('Ubicación no disponible'), findsOneWidget);
    });
  });
}

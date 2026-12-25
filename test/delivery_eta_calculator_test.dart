import 'package:flutter_application/services/delivery_eta_calculator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre/maplibre.dart' show Geographic;

void main() {
  group('DeliveryEtaCalculator', () {
    test(
      'haversineMeters matches known distance (~1.11 km per 0.01 deg lat)',
      () {
        final meters = DeliveryEtaCalculator.haversineMeters(
          -12.0500,
          -77.0400,
          -12.0400,
          -77.0400,
        );
        expect(meters, closeTo(1111.9, 15.0));
      },
    );

    test('remainingRouteMeters snaps rider onto polyline and sums tail', () {
      const start = Geographic(lon: -77.0400, lat: -12.0600);
      const mid = Geographic(lon: -77.0400, lat: -12.0500);
      const end = Geographic(lon: -77.0400, lat: -12.0400);
      // Rider is halfway between mid and end -> ~556m remaining.
      const rider = Geographic(lon: -77.0400, lat: -12.0450);

      final remaining = DeliveryEtaCalculator.remainingRouteMeters(
        rider,
        const [start, mid, end],
        end,
      );
      expect(remaining, closeTo(556.0, 20.0));
    });

    test('faster rider yields shorter ETA than slower rider', () {
      const origin = Geographic(lon: -77.0400, lat: -12.0600);
      const destination = Geographic(lon: -77.0400, lat: -12.0400); // ~2.22 km
      const route = [origin, destination];
      final now = DateTime.utc(2026, 12, 9, 18, 0, 0);

      final fastCalc = DeliveryEtaCalculator()
        ..updateSample(
          RiderLocationSample(
            lat: origin.lat,
            lng: origin.lon,
            recordedAt: now,
            speedKph: 48.0,
          ),
        );
      final fastTelemetry = fastCalc.compute(
        orderStatus: 'on_the_way',
        origin: origin,
        destination: destination,
        route: route,
        isLiveGps: true,
        now: now,
      );

      final slowCalc = DeliveryEtaCalculator()
        ..updateSample(
          RiderLocationSample(
            lat: origin.lat,
            lng: origin.lon,
            recordedAt: now,
            speedKph: 12.0,
          ),
        );
      final slowTelemetry = slowCalc.compute(
        orderStatus: 'on_the_way',
        origin: origin,
        destination: destination,
        route: route,
        isLiveGps: true,
        now: now,
      );

      expect(fastTelemetry.isMoving, isTrue);
      expect(slowTelemetry.isMoving, isTrue);
      expect(fastTelemetry.etaMinutes, lessThan(slowTelemetry.etaMinutes));
      expect(fastTelemetry.phaseLabel, 'En camino hacia ti');
    });

    test('derives speed from consecutive samples when speedKph is null', () {
      final t0 = DateTime.utc(2026, 12, 9, 18, 0, 0);
      final t1 = t0.add(const Duration(seconds: 10));
      final calc = DeliveryEtaCalculator()
        ..updateSample(
          RiderLocationSample(lat: -12.0500, lng: -77.0400, recordedAt: t0),
        )
        ..updateSample(
          // ~111m north in 10s -> ~40 km/h
          RiderLocationSample(lat: -12.0490, lng: -77.0400, recordedAt: t1),
        );

      expect(calc.smoothedSpeedKph, isNotNull);
      expect(calc.smoothedSpeedKph!, closeTo(40.0, 2.0));
    });

    test(
      'stopped rider uses baseline speed + stop buffer instead of infinite ETA',
      () {
        const origin = Geographic(lon: -77.0400, lat: -12.0500);
        const destination = Geographic(
          lon: -77.0400,
          lat: -12.0400,
        ); // ~1.11 km
        final now = DateTime.utc(2026, 12, 9, 18, 0, 0);

        final calc = DeliveryEtaCalculator()
          ..updateSample(
            RiderLocationSample(
              lat: origin.lat,
              lng: origin.lon,
              recordedAt: now,
              speedKph: 0.5,
            ),
          );

        final telemetry = calc.compute(
          orderStatus: 'rider_assigned',
          origin: origin,
          destination: destination,
          route: const [origin, destination],
          isLiveGps: true,
          routeDistanceMeters: 1112.0,
          routeDurationSeconds: 180.0,
          now: now,
        );

        expect(telemetry.isMoving, isFalse);
        expect(telemetry.formattedSpeed, 'Detenido');
        expect(telemetry.phaseLabel, 'Rumbo a la tienda');
        expect(telemetry.etaMinutes, inInclusiveRange(3, 6));
      },
    );

    test(
      'splitRouteAtRider splits polyline cleanly into completed and remaining paths',
      () {
        const start = Geographic(lon: -75.9980, lat: -9.2950);
        const mid = Geographic(lon: -75.9980, lat: -9.2970);
        const end = Geographic(lon: -75.9960, lat: -9.2970);
        // Rider slightly north of the midpoint of segment (mid -> end)
        const rider = Geographic(lon: -75.9970, lat: -9.2968);

        final split = DeliveryEtaCalculator.splitRouteAtRider(rider, const [
          start,
          mid,
          end,
        ]);

        expect(split.completed.length, 3);
        expect(split.completed.first, start);
        expect(split.completed[1], mid);
        expect(split.completed.last.lat, closeTo(-9.2970, 1e-4));
        expect(split.completed.last.lon, closeTo(-75.9970, 1e-4));

        expect(split.remaining.length, 2);
        expect(split.remaining.first.lat, closeTo(-9.2970, 1e-4));
        expect(split.remaining.first.lon, closeTo(-75.9970, 1e-4));
        expect(split.remaining.last, end);

        // Route with fewer than 2 points returns empty completed and original remaining.
        final shortSplit = DeliveryEtaCalculator.splitRouteAtRider(
          rider,
          const [start],
        );
        expect(shortSplit.completed, isEmpty);
        expect(shortSplit.remaining, const [start]);
      },
    );
  });
}

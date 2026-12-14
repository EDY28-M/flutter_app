import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'package:flutter_application/models/rider_models.dart';
import 'package:flutter_application/services/rider_location_tracker.dart';
import 'package:flutter_application/utils/rider_flow.dart';

Position _position(double lat, double lng, {double speed = 5}) => Position(
  latitude: lat,
  longitude: lng,
  timestamp: DateTime(2026, 12, 9),
  accuracy: 6,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 90,
  headingAccuracy: 0,
  speed: speed,
  speedAccuracy: 0,
);

Map<String, dynamic> _activeJson({String status = 'rider_assigned'}) => {
  'id': 'order-1',
  'order_code': 'FG-ABC123',
  'status': status,
  'total_amount': '42.50',
  'delivery_fee_amount': '5',
  'tip_amount': '1.5',
  'notes': 'Sin cebolla',
  'customer_name_snapshot': 'Ana Paredes',
  'customer_phone_snapshot': '+51999888777',
  'ready_for_pickup_at': '2026-12-09T18:00:00.000Z',
  'stores': {'id': 's1', 'name': 'Tinto Madero', 'logo_url': null},
  'store_branches': {
    'name': 'Sede Centro',
    'phone_e164': '+51611111',
    'addresses': {
      'latitude': '-9.2946',
      'longitude': '-75.9963',
      'address_line1': 'Av. Raimondi 200',
      'district': 'Rupa-Rupa',
      'reference': null,
    },
  },
  'addresses': {
    'latitude': '-9.2990',
    'longitude': '-75.9990',
    'address_line1': 'Jr. Callao 123',
    'district': 'Rupa-Rupa',
    'city': 'Tingo María',
    'reference': 'Puerta verde',
  },
  'deliveries': {'distance_km': '1.4', 'estimated_minutes': 9},
  'payments': [
    {
      'status': 'pending',
      'amount': '42.50',
      'payment_methods': {'code': 'cash', 'name': 'Efectivo'},
    },
  ],
  'order_items': [
    {'item_name_snapshot': 'Lomo saltado', 'qty': 2, 'notes': null},
    {'item_name_snapshot': 'Chicha', 'variant_name_snapshot': '1 L', 'qty': 1},
  ],
};

void main() {
  group('riderActionsFor', () {
    test('mirrors the backend rider transitions with one primary move', () {
      final expected = {
        'rider_assigned': ['picked_up', null],
        'picked_up': ['on_the_way'],
        'on_the_way': ['delivered', 'failed_delivery', 'returned_to_store'],
        'failed_delivery': ['on_the_way', 'returned_to_store'],
      };
      expected.forEach((status, targets) {
        final actions = riderActionsFor(status);
        expect(
          actions.map((a) => a.toStatus).toList(),
          targets,
          reason: status,
        );
        expect(actions.where((a) => a.primary), hasLength(1), reason: status);
        expect(actions.first.primary, isTrue, reason: status);
      });
    });

    test(
      'releases through the reject endpoint and confirms disruptive moves',
      () {
        final release = riderActionsFor('rider_assigned').last;
        expect(release.kind, RiderActionKind.release);
        expect(release.needsConfirmation, isTrue);
        for (final status in ['on_the_way', 'failed_delivery']) {
          for (final action in riderActionsFor(
            status,
          ).where((a) => !a.primary)) {
            expect(action.needsConfirmation, isTrue, reason: action.label);
          }
        }
      },
    );

    test('offers nothing on terminal or pool statuses', () {
      for (final status in [
        'ready_for_pickup',
        'delivered',
        'returned_to_store',
        'cancelled',
      ]) {
        expect(riderActionsFor(status), isEmpty, reason: status);
      }
    });

    test('maps stages and availability', () {
      expect(riderStageIndex('rider_assigned'), 0);
      expect(riderStageIndex('picked_up'), 1);
      expect(riderStageIndex('failed_delivery'), 2);
      expect(riderStageIndex('delivered'), 3);
      expect(
        riderAvailabilityState(online: false, hasActiveDeliveries: true),
        'offline',
      );
      expect(
        riderAvailabilityState(online: true, hasActiveDeliveries: true),
        'busy',
      );
      expect(
        riderAvailabilityState(online: true, hasActiveDeliveries: false),
        'available',
      );
    });
  });

  group('RiderOrder', () {
    test('parses an active delivery with stops, cash and items', () {
      final order = RiderOrder.fromJson(_activeJson());
      expect(order.storeName, 'Tinto Madero');
      expect(order.pickupPoint!.lat, closeTo(-9.2946, 1e-9));
      expect(order.dropPoint!.lng, closeTo(-75.9990, 1e-9));
      expect(order.customerPhone, '+51999888777');
      expect(order.tripEarnings, 6.5);
      expect(order.collectsCash, isTrue);
      expect(order.itemsCount, 3);
      expect(order.items[1].variant, '1 L');
      expect(order.dropArea, 'Rupa-Rupa, Tingo María');
      expect(order.headsToStore, isTrue);
      expect(order.currentTarget, same(order.pickupPoint));
    });

    test('pool offers carry no customer identity or exact drop-off', () {
      final order = RiderOrder.fromJson({
        'id': 'pool-1',
        'order_code': 'FG-POOL',
        'status': 'ready_for_pickup',
        'total_amount': '20',
        'delivery_fee_amount': '5',
        'tip_amount': '0',
        'stores': {'name': 'Pizza Norte'},
        'store_branches': {'name': 'Centro'},
        'addresses': {'district': 'Castillo Grande', 'city': 'Tingo María'},
        'payments': <dynamic>[],
        '_count': {'order_items': 4},
      });
      expect(order.customerName, isNull);
      expect(order.customerPhone, isNull);
      expect(order.dropPoint, isNull);
      expect(order.itemsCount, 4);
      expect(order.collectsCash, isFalse);
    });

    test('a paid cash order is not collected again', () {
      final json = _activeJson();
      (json['payments'] as List).first['status'] = 'paid';
      expect(RiderOrder.fromJson(json).collectsCash, isFalse);
    });

    test('feeds LiveOrderMap with the current target leg', () {
      final order = RiderOrder.fromJson(_activeJson(status: 'on_the_way'));
      final map = order.toLiveMapOrder(riderLocation: {'lat': 1, 'lng': 2});
      expect(map['status'], 'on_the_way');
      expect(map['store_location'], {'lat': -9.2946, 'lng': -75.9963});
      expect(map['delivery_location'], {'lat': -9.299, 'lng': -75.999});
      expect(map['rider_location'], {'lat': 1, 'lng': 2});
      expect(order.currentTarget, same(order.dropPoint));
    });

    test('history pays only delivered trips', () {
      final delivered = RiderTrip.fromJson({
        'status': 'delivered',
        'delivery_fee_amount': '5',
        'tip_amount': '2',
        'stores': {'name': 'A'},
        'delivered_at': '2026-12-09T18:00:00Z',
      });
      final returned = RiderTrip.fromJson({
        'status': 'returned_to_store',
        'delivery_fee_amount': '5',
        'tip_amount': '0',
        'stores': {'name': 'B'},
        'updated_at': '2026-12-09T18:00:00Z',
      });
      expect(delivered.earnings, 7);
      expect(returned.earnings, 0);
      expect(returned.finishedAt, isNotNull);
    });
  });

  group('RiderProfile', () {
    test('parses today totals and vehicle label', () {
      final profile = RiderProfile.fromJson({
        'user_id': 'u1',
        'first_name': 'Jose',
        'last_name': 'Tello',
        'vehicle_type': 'moto',
        'vehicle_plate': 'TM-4821',
        'rating_avg': 4.8,
        'total_deliveries': 90,
        'is_online': true,
        'is_available': false,
        'today': {
          'deliveries': 3,
          'delivery_fees_amount': 15,
          'tips_amount': 2.5,
        },
      });
      expect(profile.fullName, 'Jose Tello');
      expect(profile.vehicleLabel, 'Moto');
      expect(profile.todayEarnings, 17.5);
      expect(profile.copyWith(isOnline: false).isOnline, isFalse);
    });
  });

  group('RiderLocationTracker', () {
    testWidgets(
      'throttles uploads, keeps the latest fix and beats while still',
      (tester) async {
        var elapsed = Duration.zero;
        Future<void> elapse(Duration d) async {
          elapsed += d;
          await tester.pump(d);
        }

        {
          final positions = StreamController<Position>();
          final uploads = <RiderFix>[];
          final tracker = RiderLocationTracker(
            upload: (fix) async => uploads.add(fix),
            positionStream: () => positions.stream,
            ensurePermission: () async => RiderGpsState.live,
            minUploadInterval: const Duration(seconds: 5),
            heartbeatInterval: const Duration(seconds: 25),
            clock: () => DateTime(2026).add(elapsed),
          );

          await tracker.start();
          positions.add(_position(-9.29, -75.99));
          await tester.pump();
          expect(tracker.state.value, RiderGpsState.live);
          expect(uploads, isEmpty, reason: 'not sharing yet');

          tracker.sharing = true;
          await tester.pump();
          expect(uploads, hasLength(1));
          expect(uploads.single.speedKph, closeTo(18, 1e-9));

          // Burst inside the throttle window: only the newest one is sent.
          positions
            ..add(_position(-9.291, -75.99))
            ..add(_position(-9.292, -75.99));
          await tester.pump();
          expect(uploads, hasLength(1));
          await elapse(const Duration(seconds: 5));
          expect(uploads, hasLength(2));
          expect(uploads.last.lat, -9.292);

          // Standing still: the heartbeat re-sends the last fix at speed 0.
          await elapse(const Duration(seconds: 25));
          expect(uploads, hasLength(3));
          expect(uploads.last.speedKph, 0);

          tracker.sharing = false;
          positions.add(_position(-9.3, -75.99));
          await elapse(const Duration(minutes: 1));
          expect(uploads, hasLength(3));

          tracker.dispose();
          unawaited(positions.close());
        }
      },
    );

    test('reports a denied permission without subscribing', () async {
      var subscribed = false;
      final tracker = RiderLocationTracker(
        upload: (_) async {},
        positionStream: () {
          subscribed = true;
          return const Stream.empty();
        },
        ensurePermission: () async => RiderGpsState.denied,
      );
      await tracker.start();
      expect(tracker.state.value, RiderGpsState.denied);
      expect(subscribed, isFalse);
      expect(tracker.isRunning, isFalse);
      tracker.dispose();
    });

    testWidgets('a failed upload never stops later ones', (tester) async {
      var elapsed = Duration.zero;
      {
        final positions = StreamController<Position>();
        var calls = 0;
        final tracker = RiderLocationTracker(
          upload: (_) async {
            calls++;
            if (calls == 1) throw StateError('429');
          },
          positionStream: () => positions.stream,
          ensurePermission: () async => RiderGpsState.live,
          clock: () => DateTime(2026).add(elapsed),
        )..sharing = true;

        await tracker.start();
        positions.add(_position(-9.29, -75.99));
        await tester.pump();
        positions.add(_position(-9.30, -75.99));
        await tester.pump();
        elapsed += const Duration(seconds: 6);
        await tester.pump(const Duration(seconds: 6));
        expect(calls, 2);

        tracker.dispose();
        unawaited(positions.close());
      }
    });

    testWidgets(
      'detects OS GPS disable and automatically resumes when re-enabled',
      (tester) async {
        final serviceStatus = StreamController<ServiceStatus>.broadcast();
        var streamCreations = 0;
        var positions = StreamController<Position>();
        final tracker = RiderLocationTracker(
          upload: (_) async {},
          positionStream: () {
            streamCreations++;
            positions = StreamController<Position>();
            return positions.stream;
          },
          serviceStatusStream: () => serviceStatus.stream,
          ensurePermission: () async => RiderGpsState.live,
        );

        await tracker.start();
        positions.add(_position(-9.29, -75.99));
        await tester.pump();
        expect(tracker.state.value, RiderGpsState.live);
        expect(tracker.isRunning, isTrue);

        // User turns off OS Location Services -> tracker drops stream & notifies UI.
        serviceStatus.add(ServiceStatus.disabled);
        await tester.pump();
        expect(tracker.state.value, RiderGpsState.serviceDisabled);
        expect(tracker.isRunning, isFalse);

        // User turns OS Location Services back on -> tracker auto-recovers.
        serviceStatus.add(ServiceStatus.enabled);
        await tester.pump();
        positions.add(_position(-9.30, -75.99));
        await tester.pump();
        expect(tracker.state.value, RiderGpsState.live);
        expect(tracker.isRunning, isTrue);
        expect(streamCreations, 2);

        tracker.dispose();
        unawaited(positions.close());
        unawaited(serviceStatus.close());
      },
    );
  });
}

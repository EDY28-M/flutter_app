import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application/providers/orders_provider.dart';

void main() {
  group('OrdersProvider.load', () {
    test('success populates active/history and sets hasLoaded', () async {
      final active = [
        {'id': 'o1', 'status': 'accepted_by_store'},
      ];
      final history = [
        {'id': 'o2', 'status': 'delivered'},
      ];

      final provider = OrdersProvider(
        listenToSocket: false,
        fetchOrders: ({String tab = 'active'}) async {
          return tab == 'active' ? active : history;
        },
      );

      expect(provider.hasLoaded, isFalse);

      await provider.load();

      expect(provider.active, active);
      expect(provider.history, history);
      expect(provider.hasLoaded, isTrue);
      expect(provider.lastError, isNull);
      expect(provider.isLoading, isFalse);
    });

    test('fetch throwing sets lastError and keeps previous lists', () async {
      final active = [
        {'id': 'o1', 'status': 'accepted_by_store'},
      ];
      final history = [
        {'id': 'o2', 'status': 'delivered'},
      ];

      var shouldFail = false;
      final provider = OrdersProvider(
        listenToSocket: false,
        fetchOrders: ({String tab = 'active'}) async {
          if (shouldFail) {
            throw Exception('No se pudieron cargar tus pedidos');
          }
          return tab == 'active' ? active : history;
        },
      );

      // First a successful load so the provider has something to preserve.
      await provider.load();
      expect(provider.active, active);
      expect(provider.history, history);

      shouldFail = true;
      await provider.load(silent: true);

      expect(provider.lastError, 'No se pudieron cargar tus pedidos');
      // Previous data must survive a failed reload.
      expect(provider.active, active);
      expect(provider.history, history);
    });

    test('clear() resets active, history, hasLoaded and lastError', () async {
      final provider = OrdersProvider(
        listenToSocket: false,
        fetchOrders: ({String tab = 'active'}) async => [
          {'id': 'o1'},
        ],
      );

      await provider.load();
      expect(provider.hasLoaded, isTrue);
      expect(provider.active, isNotEmpty);

      provider.clear();

      expect(provider.active, isEmpty);
      expect(provider.history, isEmpty);
      expect(provider.hasLoaded, isFalse);
      expect(provider.lastError, isNull);
      expect(provider.isLoading, isFalse);
    });

    test(
      'applyRiderLocationUpdate updates matching active order in place without reloading',
      () async {
        var fetchCount = 0;
        final provider = OrdersProvider(
          listenToSocket: false,
          fetchOrders: ({String tab = 'active'}) async {
            fetchCount++;
            if (tab == 'active') {
              return [
                {'id': 'order-1', 'status': 'on_the_way'},
              ];
            }
            return [];
          },
        );

        await provider.load();
        expect(fetchCount, 2);

        var notified = 0;
        provider.addListener(() => notified++);

        provider.applyRiderLocationUpdate({
          'order_id': 'order-1',
          'lat': -9.297,
          'lng': -75.999,
          'heading': 90.0,
          'speed_kph': 28.0,
          'accuracy_meters': 5.0,
          'recorded_at': '2026-12-09T19:00:00Z',
        });

        expect(fetchCount, 2);
        expect(notified, 1);
        expect(provider.active.single['rider_location'], {
          'lat': -9.297,
          'lng': -75.999,
          'heading': 90.0,
          'speed_kph': 28.0,
          'accuracy_meters': 5.0,
          'recorded_at': '2026-12-09T19:00:00Z',
        });

        // Non-matching order_id does not notify listeners.
        provider.applyRiderLocationUpdate({
          'order_id': 'other-order',
          'lat': -9.3,
          'lng': -76.0,
        });
        expect(notified, 1);
      },
    );
  });
}

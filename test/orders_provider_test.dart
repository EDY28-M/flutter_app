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
  });
}

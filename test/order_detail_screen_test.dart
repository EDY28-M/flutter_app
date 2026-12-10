import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:ticketcher/ticketcher.dart';

import 'package:flutter_application/core/app_theme.dart';
import 'package:flutter_application/screens/orders_screen.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: child,
    );
  }

  group('OrderDetailScreen Live Dispatch Pass layout', () {
    testWidgets(
      'renders active order card with Lottie route journey, courier strip, collapsible ExpansionTile receipt, and sticky bar',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final order = <String, dynamic>{
          'id': 'ord-101',
          'order_code': 'FG-101',
          'status': 'on_the_way',
          'payment_status': 'pending',
          'eta_minutes': 4,
          'store_name': 'Restaurante Tinto Madero',
          'branch_name': 'Centro',
          'delivery_address': 'Casa · Jr. Callao 123',
          'subtotal': 48.0,
          'total': 53.0,
          'items': [
            {
              'name': 'Lomo Saltado Clásico',
              'variant': 'Término medio',
              'qty': 2,
              'line_total': 48.0,
            },
          ],
          'rider': {
            'name': 'Jose Tello',
            'vehicle_plate': 'TM-4821',
            'rating': 4.8,
          },
        };

        await tester.pumpWidget(
          wrap(OrderDetailScreen(orderId: 'ord-101', initialOrder: order)),
        );
        await tester.pump(const Duration(milliseconds: 350));

        // Active order uses a rounded card with Lottie route journey (no Ticketcher).
        expect(find.byType(Ticketcher), findsNothing);
        expect(find.byType(Lottie), findsOneWidget);

        // Live stage narrative, ETA, telemetry fallback, and route labels.
        expect(find.text('Jose va en camino hacia tu casa'), findsOneWidget);
        expect(find.textContaining('4 min'), findsOneWidget);
        expect(find.text('Tiempo estimado'), findsNothing);
        expect(find.text('Seguimiento en vivo'), findsOneWidget);
        expect(find.text('Restaurante Tinto Madero'), findsOneWidget);
        expect(find.text('Casa'), findsOneWidget);

        // Courier identity strip.
        expect(find.text('Jose Tello'), findsOneWidget);
        expect(find.text('Tu repartidor · TM-4821 · ★ 4.8'), findsOneWidget);
        expect(find.text('puntuación'), findsNothing);

        // Drag sheet up to snap open and expand the collapsible receipt tile.
        final scrollable = find.byType(Scrollable).first;
        await tester.drag(scrollable, const Offset(0, -400));
        await tester.pump(const Duration(milliseconds: 500));

        final receiptTile = find.byType(ExpansionTile);
        expect(receiptTile, findsOneWidget);
        expect(find.text('Tu pedido'), findsOneWidget);
        expect(find.text('2 artículos · S/ 53.00'), findsOneWidget);
        // Collapsed by default: itemized lines stay hidden until expanded.
        expect(find.text('Lomo Saltado Clásico'), findsNothing);

        await tester.ensureVisible(find.text('Tu pedido'));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.text('Tu pedido'));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.drag(scrollable, const Offset(0, -320));
        await tester.pump(const Duration(milliseconds: 300));

        // Expanded itemized receipt with quantity badge and breakdown.
        expect(find.text('FG-101'), findsOneWidget);
        expect(find.text('2×'), findsOneWidget);
        expect(find.text('Lomo Saltado Clásico'), findsOneWidget);
        expect(find.text('Término medio'), findsOneWidget);
        expect(find.text('Subtotal'), findsOneWidget);
        expect(find.text('Envío'), findsOneWidget);
        expect(find.text('S/ 5.00'), findsOneWidget);
        expect(find.text('Total'), findsOneWidget);
        expect(find.text('S/ 53.00'), findsWidgets);

        // Refined sticky bottom bar.
        expect(find.text('Pago contra entrega'), findsOneWidget);
        expect(find.text('Ver historial'), findsOneWidget);
        expect(find.text('Ver seguimiento'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders active paid order on narrow 320px viewport with zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final order = <String, dynamic>{
          'id': 'ord-102',
          'order_code': 'FG-102',
          'status': 'rider_assigned',
          'payment_status': 'paid',
          'eta_minutes': 12,
          'store_name': 'Pollería y Parrillas Don Ernesto Tingo María',
          'delivery_address':
              'Oficina · Av. Alameda Perú 456 Piso 3 Referencia Plaza de Armas',
          'subtotal': 35.0,
          'total': 35.0,
          'items': [
            {
              'name': 'Cuarto de Pollo a la Brasa con Papas y Ensalada',
              'qty': 1,
              'line_total': 35.0,
            },
          ],
          'rider': {
            'name': 'Alejandro Ramírez Valdivia',
            'vehicle_plate': 'ABC-9988',
            'rating': 4.9,
          },
        };

        await tester.pumpWidget(
          wrap(OrderDetailScreen(orderId: 'ord-102', initialOrder: order)),
        );
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.byType(Ticketcher), findsNothing);
        expect(find.byType(Lottie), findsOneWidget);
        expect(find.text('Alejandro va camino a la tienda'), findsOneWidget);
        expect(find.textContaining('12 min'), findsOneWidget);
        expect(find.text('Repartidor en ruta al local'), findsOneWidget);
        expect(find.byType(ExpansionTile), findsOneWidget);
        expect(find.text('Pago confirmado'), findsOneWidget);
        expect(find.text('Ver historial'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders terminal delivered and cancelled orders in cohesive Ticketcher pass with rubber-ink stamps',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final deliveredOrder = <String, dynamic>{
          'id': 'ord-201',
          'order_code': 'FG-201',
          'status': 'delivered',
          'payment_status': 'paid',
          'store_name': 'Café Selva Alta',
          'store_id': 'store-1',
          'branch_id': 'branch-1',
          'can_reorder': true,
          'delivery_address': 'Casa · Jr. Lima 88',
          'subtotal': 22.0,
          'total': 26.0,
          'items': [
            {'name': 'Cold Brew', 'qty': 2, 'line_total': 22.0},
          ],
        };

        await tester.pumpWidget(
          wrap(
            OrderDetailScreen(
              key: const ValueKey('ord-201'),
              orderId: 'ord-201',
              initialOrder: deliveredOrder,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 350));

        final deliveredTicket = tester.widget<Ticketcher>(
          find.byType(Ticketcher),
        );
        expect(deliveredTicket.decoration.stamp?.text, 'ENTREGADO');
        expect(find.text('Entregado'), findsOneWidget);
        expect(find.text('Café Selva Alta'), findsWidgets);
        expect(find.text('Tu pedido'), findsOneWidget);
        expect(find.text('ORDEN · FG-201'), findsOneWidget);
        expect(find.text('Volver a pedir'), findsOneWidget);
        expect(find.text('Pago confirmado'), findsOneWidget);
        expect(tester.takeException(), isNull);

        final cancelledOrder = <String, dynamic>{
          'id': 'ord-202',
          'order_code': 'FG-202',
          'status': 'cancelled',
          'payment_status': 'pending',
          'cancellation_reason': 'Sin stock disponible',
          'store_name': 'Café Selva Alta',
          'delivery_address': 'Casa · Jr. Lima 88',
          'total': 18.0,
          'items': [
            {'name': 'Capuccino', 'qty': 1, 'line_total': 18.0},
          ],
        };

        await tester.pumpWidget(
          wrap(
            OrderDetailScreen(
              key: const ValueKey('ord-202'),
              orderId: 'ord-202',
              initialOrder: cancelledOrder,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 350));

        final cancelledTicket = tester.widget<Ticketcher>(
          find.byType(Ticketcher),
        );
        expect(cancelledTicket.decoration.stamp?.text, 'CANCELADO');
        expect(find.text('Cancelado'), findsOneWidget);
        expect(find.text('Sin stock disponible'), findsOneWidget);
        expect(find.text('Tu pedido'), findsOneWidget);
        expect(find.text('ORDEN · FG-202'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

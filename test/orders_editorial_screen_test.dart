import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:provider/provider.dart';
import 'package:flutter_application/core/app_theme.dart';
import 'package:flutter_application/providers/orders_provider.dart';
import 'package:flutter_application/screens/orders_screen.dart';
import 'package:flutter_application/services/geo_service.dart';
import 'package:flutter_application/widgets/live_route_preview.dart';

void main() {
  Map<String, dynamic> order(String status, {bool coordinates = true}) => {
    'id': 'editorial-test',
    'status': status,
    'store_name': 'Pizza Norte',
    'item_count': 1,
    'total': 51.90,
    'delivery_address': 'Casa · Jr. Callao 123',
    if (coordinates) ...{
      'store_location': {'lat': -9.295, 'lng': -75.998},
      'delivery_location': {'lat': -9.289, 'lng': -75.991},
    },
  };

  setUp(() {
    GeoService.debugRouteFetcher = (from, to) async => {
      'coordinates': [
        {'lat': from.lat, 'lng': from.lon},
        {'lat': to.lat, 'lng': to.lon},
      ],
      'distance_meters': 1000.0,
      'duration_seconds': 180.0,
    };
  });
  tearDown(() {
    GeoService.debugRouteFetcher = null;
    GeoService.clearRouteCache();
  });

  Future<OrdersProvider> render(
    WidgetTester tester,
    Map<String, dynamic> data,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final provider = OrdersProvider(
      listenToSocket: false,
      fetchOrders: ({String tab = 'active'}) async =>
          tab == 'active' ? [Map<String, dynamic>.of(data)] : [],
    );
    addTearDown(provider.dispose);
    await provider.load();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(theme: AppTheme.light(), home: const OrdersScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    return provider;
  }

  testWidgets(
    'confirmed order uses editorial title, original bike and smaller map',
    (tester) async {
      await render(tester, order('accepted_by_store'));
      final heading = find.text('Tu pedido está en marcha.');
      final map = find.byKey(const ValueKey('editorial-order-map'));
      expect(heading, findsOneWidget);
      expect(find.text('Pedido confirmado'), findsOneWidget);
      expect(find.text('Pizza Norte confirmó tu pedido.'), findsOneWidget);
      expect(tester.getSize(map).height, 150);
      expect(
        tester.getTopLeft(heading).dy,
        lessThan(tester.getTopLeft(map).dy),
      );
      expect(
        tester.widget<LiveRoutePreview>(find.byType(LiveRoutePreview)).showHud,
        isFalse,
      );
      expect(find.byType(Lottie), findsOneWidget);
      expect(find.text('S/ 51.90'), findsOneWidget);
      expect(find.text('Tiempo estimado'), findsNothing);
      final button = tester.widget<Container>(
        find.byKey(const ValueKey('editorial-track-button')),
      );
      expect(
        (button.decoration as BoxDecoration).color,
        const Color(0xFF241B17),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'map-first layout follows backend status and does not invent GPS or ETA',
    (tester) async {
      final data = order('accepted_by_store');
      final provider = await render(tester, data);
      data['status'] = 'on_the_way';
      await provider.load(silent: true);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      final map = find.byKey(const ValueKey('editorial-order-map'));
      expect(tester.getSize(map).height, 210);
      expect(find.text('Esperando señal GPS'), findsOneWidget);
      expect(find.text('Tiempo estimado'), findsNothing);
      expect(
        tester.getTopLeft(map).dy,
        lessThan(tester.getTopLeft(find.text('Tu pedido va en camino.')).dy),
      );
      expect(find.byType(Lottie), findsOneWidget);
      expect(find.text('Abrir seguimiento'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'missing coordinates keeps the order readable without a fabricated map',
    (tester) async {
      await render(tester, order('preparing', coordinates: false));
      expect(find.text('Preparando tu pedido'), findsOneWidget);
      expect(find.byType(LiveRoutePreview), findsNothing);
      expect(find.byType(Lottie), findsOneWidget);
      expect(find.text('Seguir pedido'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

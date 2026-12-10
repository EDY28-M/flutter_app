import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:flutter_application/core/app_theme.dart';
import 'package:flutter_application/models/rider_models.dart';
import 'package:flutter_application/providers/rider_dispatch_provider.dart';
import 'package:flutter_application/providers/rider_session_provider.dart';
import 'package:flutter_application/screens/rider/rider_home_screen.dart';
import 'package:flutter_application/screens/rider/rider_history_screen.dart';
import 'package:flutter_application/widgets/rider/slide_to_confirm.dart';

class _FakeDispatch extends RiderDispatchProvider {
  _FakeDispatch({
    this.fakeProfile,
    this.fakePool = const [],
    this.fakeActive = const [],
    this.fakeHistory = const [],
  });

  final RiderProfile? fakeProfile;
  final List<RiderOrder> fakePool;
  final List<RiderOrder> fakeActive;
  final List<RiderTrip> fakeHistory;
  final List<bool> shiftRequests = [];

  @override
  RiderProfile? get profile => fakeProfile;
  @override
  bool get isOnline => fakeProfile?.isOnline ?? false;
  @override
  bool get isLoading => false;
  @override
  List<RiderOrder> get pool => fakePool;
  @override
  List<RiderOrder> get activeOrders => fakeActive;
  @override
  bool get hasActiveDeliveries => fakeActive.isNotEmpty;
  @override
  List<RiderTrip> get history => fakeHistory;
  @override
  Future<void> loadHistory() async {}
  @override
  Future<void> refresh() async {}
  @override
  Future<bool> setOnline(bool online) async {
    shiftRequests.add(online);
    return true;
  }
}

RiderProfile _profile({required bool online}) => RiderProfile.fromJson({
  'user_id': 'u1',
  'first_name': 'Jose',
  'last_name': 'Tello',
  'vehicle_type': 'moto',
  'vehicle_plate': 'TM-4821',
  'rating_avg': 4.8,
  'total_deliveries': 90,
  'is_online': online,
  'is_available': online,
  'today': {'deliveries': 3, 'delivery_fees_amount': 15, 'tips_amount': 2.5},
});

RiderOrder _offer() => RiderOrder.fromJson({
  'id': 'pool-1',
  'order_code': 'FG-POOL',
  'status': 'ready_for_pickup',
  'total_amount': '42.5',
  'delivery_fee_amount': '5',
  'tip_amount': '1.5',
  'stores': {'name': 'Restaurante Tinto Madero con nombre muy largo'},
  'store_branches': {
    'name': 'Sede Centro',
    'addresses': {
      'latitude': -9.29,
      'longitude': -75.99,
      'address_line1': 'Av. Raimondi 200',
    },
  },
  'addresses': {'district': 'Castillo Grande', 'city': 'Tingo María'},
  'payments': [
    {
      'status': 'pending',
      'payment_methods': {'code': 'cash', 'name': 'Efectivo'},
    },
  ],
  '_count': {'order_items': 3},
});

RiderOrder _active() => RiderOrder.fromJson({
  'id': 'active-1',
  'order_code': 'FG-ACTIVE',
  'status': 'on_the_way',
  'total_amount': '20',
  'delivery_fee_amount': '5',
  'tip_amount': '0',
  'customer_name_snapshot': 'Ana Paredes',
  'stores': {'name': 'Pizza Norte'},
  'store_branches': {'name': 'Centro'},
  'addresses': {
    'address_line1': 'Jr. Callao 123',
    'district': 'Rupa-Rupa',
    'city': 'Tingo María',
  },
  'order_items': [
    {'item_name_snapshot': 'Pizza', 'qty': 1},
  ],
});

Future<void> _pumpHome(
  WidgetTester tester,
  _FakeDispatch dispatch, {
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => RiderSessionProvider()),
        ChangeNotifierProvider<RiderDispatchProvider>.value(value: dispatch),
      ],
      child: MaterialApp(
        theme: AppTheme.rider(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const RiderHomeScreen(showMap: false),
      ),
    ),
  );
  // Second pump lets the entrance and the earnings count-up settle.
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('SlideToConfirm', () {
    Future<void> pumpSlider(WidgetTester tester, VoidCallback onDone) {
      return tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: SlideToConfirm(
                  label: 'Pedido entregado',
                  onConfirmed: () async => onDone(),
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('a short drag springs back without confirming', (tester) async {
      var confirmed = 0;
      await pumpSlider(tester, () => confirmed++);
      await tester.drag(
        find.byIcon(LucideIcons.chevronRight),
        const Offset(80, 0),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(confirmed, 0);
    });

    testWidgets('dragging past the threshold confirms once', (tester) async {
      var confirmed = 0;
      await pumpSlider(tester, () => confirmed++);
      await tester.drag(
        find.byIcon(LucideIcons.chevronRight),
        const Offset(320, 0),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(confirmed, 1);
    });

    testWidgets('screen readers confirm with a tap action', (tester) async {
      final handle = tester.ensureSemantics();
      var confirmed = 0;
      await pumpSlider(tester, () => confirmed++);
      tester.semantics.tap(find.semantics.byLabel('Pedido entregado'));
      // First frame starts the thumb animation, the second runs it out.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(confirmed, 1);
      // Let the thumb spring back before the tree goes away.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      handle.dispose();
    });
  });

  group('RiderHomeScreen', () {
    testWidgets('on shift shows active delivery and offers at 320px', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await _pumpHome(
        tester,
        _FakeDispatch(
          fakeProfile: _profile(online: true),
          fakePool: [_offer()],
          fakeActive: [_active()],
        ),
      );

      expect(find.text('Estás en línea'), findsOneWidget);
      expect(find.text('Tienes 1 entrega en curso'), findsOneWidget);
      expect(find.text('S/ 17.50'), findsOneWidget);
      expect(find.text('ENTREGA EN CURSO'), findsOneWidget);
      expect(find.text('Llévalo al cliente'), findsOneWidget);
      expect(find.text('Ana Paredes'), findsOneWidget);
      expect(find.text('PEDIDOS DISPONIBLES'), findsOneWidget);
      expect(find.text('S/ 6.50'), findsOneWidget);
      expect(find.text('Incluye propina S/ 1.50'), findsOneWidget);
      expect(
        find.text('Entrega en Castillo Grande, Tingo María'),
        findsOneWidget,
      );
      expect(find.text('Efectivo S/ 42.50'), findsOneWidget);
      expect(find.text('Aceptar pedido'), findsOneWidget);
      expect(find.text('Buscando pedidos…'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('on shift with an empty pool shows the search state', (
      tester,
    ) async {
      await _pumpHome(
        tester,
        _FakeDispatch(fakeProfile: _profile(online: true)),
      );

      expect(find.text('Buscando pedidos cerca de ti'), findsOneWidget);
      expect(find.text('Buscando pedidos…'), findsOneWidget);
      expect(find.text('PEDIDOS DISPONIBLES'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('off shift shows the go button and starts the shift', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final dispatch = _FakeDispatch(fakeProfile: _profile(online: false));
      await _pumpHome(tester, dispatch);

      expect(find.text('Estás desconectado'), findsOneWidget);
      expect(find.text('Hola, Jose'), findsOneWidget);
      expect(find.text('Moto · TM-4821'), findsOneWidget);
      expect(find.text('Propinas hoy'), findsOneWidget);
      expect(find.text('PEDIDOS DISPONIBLES'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Conectarse'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(dispatch.shiftRequests, [true]);
    });

    testWidgets('off shift panel fits a small phone with large text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await _pumpHome(
        tester,
        _FakeDispatch(fakeProfile: _profile(online: false)),
        textScale: 1.5,
      );

      expect(find.text('Estás desconectado'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('history chart groups real delivered earnings by date', (
    tester,
  ) async {
    RiderTrip trip(String id, String status, double amount, DateTime day) =>
        RiderTrip(
          id: id,
          code: id,
          status: status,
          storeName: 'Tienda',
          earnings: amount,
          finishedAt: day,
        );
    final dispatch = _FakeDispatch(
      fakeHistory: [
        trip('1', 'delivered', 6, DateTime(2026, 12, 7)),
        trip('2', 'delivered', 8, DateTime(2026, 12, 7)),
        trip('3', 'delivered', 5, DateTime(2026, 12, 9)),
        trip('4', 'returned_to_store', 99, DateTime(2026, 12, 8)),
      ],
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<RiderDispatchProvider>.value(
        value: dispatch,
        child: MaterialApp(
          theme: AppTheme.rider(),
          home: const RiderHistoryScreen(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Ganancias por día registrado'), findsOneWidget);
    expect(find.text('S/ 19.00'), findsOneWidget);
    expect(find.text('7/12'), findsOneWidget);
    expect(find.text('9/12'), findsOneWidget);
    expect(find.text('8/12'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application/core/app_theme.dart';
import 'package:flutter_application/screens/stores_list_screen.dart';
import 'package:flutter_application/widgets/store_visuals.dart';

Map<String, dynamic> pharmacy(String name) => {
  'name': name,
  'category': {'name': 'Farmacia'},
  'directory_only': true,
  'district': 'Rupa-Rupa',
  'preview_products': [
    {'name': 'Cepillo dental'},
  ],
};

void main() {
  testWidgets('directory searches and filters real store rows at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: StoresListScreen(
          categoryName: 'Todas las tiendas',
          loadStores: ({required category, required forceRefresh}) async => [
            pharmacy('Botica Amazonas'),
            {
              'name': 'Café Central',
              'category_name': 'Café',
              'directory_only': true,
            },
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 tiendas'), findsOneWidget);
    expect(find.text('Botica Amazonas'), findsOneWidget);
    expect(find.text('Café Central'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'cafe');
    await tester.pumpAndSettle();
    expect(find.text('1 tienda'), findsOneWidget);
    expect(find.text('Botica Amazonas'), findsNothing);
    expect(find.text('Café Central'), findsOneWidget);
    await tester.tap(find.byTooltip('Limpiar búsqueda'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Farmacia').first);
    await tester.pumpAndSettle();
    expect(find.text('Botica Amazonas'), findsOneWidget);
    expect(find.text('Café Central'), findsNothing);
    await tester.enterText(find.byType(TextField), 'sin coincidencias');
    await tester.pumpAndSettle();
    expect(find.text('No encontramos tiendas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('the first pharmacies have different illustrative photos', () {
    final covers = [
      'Botica Amazonas',
      'Botica Lídia',
      'Farma Ahorro',
    ].map((name) => localStoreCover(pharmacy(name), 'Farmacia')).toSet();
    expect(covers.length, 3);
  });

  testWidgets('compact card fits home and full card opens its catalog', (
    tester,
  ) async {
    final store = pharmacy('Botica Amazonas');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              SizedBox(
                width: 256,
                height: 196,
                child: StoreCard(
                  store: store,
                  categoryHint: 'Farmacia',
                  compact: true,
                ),
              ),
              SizedBox(
                width: 345,
                child: StoreCard(store: store, categoryHint: 'Farmacia'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Ver tienda'), findsOneWidget);
    await tester.tap(find.text('Ver tienda'));
    await tester.pumpAndSettle();
    expect(find.text('Catálogo referencial'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

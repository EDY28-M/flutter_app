import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_application/controllers/product_search_controller.dart';
import 'package:flutter_application/core/app_theme.dart';
import 'package:flutter_application/core/fastgo_type.dart';
import 'package:flutter_application/models/search_product_item.dart';
import 'package:flutter_application/providers/cart_provider.dart';
import 'package:flutter_application/screens/product_search_screen.dart';
import 'package:flutter_application/services/search_index_service.dart';
import 'package:flutter_application/services/store_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

SearchProductItem _makeItem({
  required String id,
  required String name,
  String? storeName,
  String? categoryName,
  String? catalogCategoryName,
  String? brand,
  double price = 25.0,
  bool isOnOffer = false,
  double? offerPrice,
}) {
  return SearchProductItem.fromJson({
    'id': id,
    'branch_catalog_item_id': 'bci-$id',
    'branch_id': 'branch-1',
    'store_id': 'store-1',
    'name': name,
    'store_name': storeName,
    'category_name': categoryName,
    'catalog_category_name': catalogCategoryName,
    'brand': brand,
    'price': price,
    'is_on_offer': isOnOffer,
    'offer_price_amount': offerPrice,
  });
}

void main() {
  group('FastGoType caching', () {
    tearDown(() {
      FastGoType.displayLoaderOverride = null;
      FastGoType.textLoaderOverride = null;
      FastGoType.clearCacheForTest();
    });

    test('caches base styles by (FontWeight, FontStyle) and reuses family', () {
      var textLoads = 0;
      var displayLoads = 0;

      FastGoType.textLoaderOverride = (weight, style) {
        textLoads++;
        return TextStyle(
          fontFamily: 'Onest_${weight.value}_${style.name}',
          fontFamilyFallback: const ['Onest'],
          fontWeight: weight,
          fontStyle: style,
        );
      };
      FastGoType.displayLoaderOverride = (weight, style) {
        displayLoads++;
        return TextStyle(
          fontFamily: 'Bricolage_${weight.value}_${style.name}',
          fontFamilyFallback: const ['Bricolage'],
          fontWeight: weight,
          fontStyle: style,
        );
      };

      final t1 = FastGoType.text(
        14,
        weight: FontWeight.w600,
        color: Colors.red,
      );
      final t2 = FastGoType.text(
        18,
        weight: FontWeight.w600,
        color: Colors.blue,
        tabular: true,
      );
      final tItalic = FastGoType.text(
        14,
        weight: FontWeight.w600,
        fontStyle: FontStyle.italic,
      );

      expect(textLoads, 2);
      expect(t1.fontFamily, 'Onest_600_normal');
      expect(t2.fontFamily, 'Onest_600_normal');
      expect(t2.fontFamilyFallback, const ['Onest']);
      expect(t2.fontSize, 18);
      expect(t2.color, Colors.blue);
      expect(tItalic.fontFamily, 'Onest_600_italic');

      final d1 = FastGoType.display(24, weight: FontWeight.w700);
      final d2 = FastGoType.display(32, weight: FontWeight.w700);
      final dLight = FastGoType.display(20, weight: FontWeight.w500);

      expect(displayLoads, 2);
      expect(d1.fontFamily, 'Bricolage_700_normal');
      expect(d2.fontFamily, 'Bricolage_700_normal');
      expect(d2.fontFamilyFallback, const ['Bricolage']);
      expect(dLight.fontFamily, 'Bricolage_500_normal');
    });
  });

  group('SearchText.normalize', () {
    test('folds Spanish accents, ñ, uppercase, and collapses whitespace', () {
      expect(
        SearchText.normalize('  Café   con   Leche  Ñandú  '),
        'cafe con leche nandu',
      );
      expect(
        SearchText.normalize('ÁÀÄÂ ÉÈËÊ ÍÌÏÎ ÓÒÖÔ ÚÙÜÛ Ñ'),
        'aaaa eeee iiii oooo uuuu n',
      );
      expect(
        SearchText.normalize('áàäâ éèëê íìïî óòöô úùüû ñ'),
        'aaaa eeee iiii oooo uuuu n',
      );
      expect(
        SearchText.normalize('\t\n  Pollo\u00A0a  la\nBrasa  '),
        'pollo a la brasa',
      );
      // NFD decomposed accents (e.g. from iOS keyboards).
      expect(SearchText.normalize('Cafe\u0301'), 'cafe');
      expect(SearchText.normalize('   '), '');
      expect(SearchText.normalize(''), '');
    });
  });

  group('SearchIndexService.searchLocal', () {
    tearDown(() {
      SearchIndexService.clearCache();
    });

    test('matches multi-word, accents, 1-char, and ranks by relevance', () {
      SearchIndexService.seedForTest([
        _makeItem(
          id: '1',
          name: 'Combo Familiar',
          storeName: 'Pollería Pardos',
          categoryName: 'Comida',
          brand: 'Pardos',
        ),
        _makeItem(
          id: '2',
          name: 'Arroz con Pollo',
          storeName: 'La Sazón',
          categoryName: 'Criollo',
        ),
        _makeItem(
          id: '3',
          name: 'Pollo a la Brasa',
          storeName: 'El Pollón',
          categoryName: 'Brasas',
        ),
        _makeItem(
          id: '4',
          name: 'Arroz Chaufa Especial',
          storeName: 'Chifa Dragón',
          categoryName: 'Chifa',
        ),
        _makeItem(
          id: '5',
          name: 'Café Americano',
          storeName: 'Tostaduría Selva',
          catalogCategoryName: 'Cafetería',
        ),
        _makeItem(
          id: '6',
          name: 'Super Pollo Broaster a la Brasa',
          storeName: 'Rápido',
          categoryName: 'Fast Food',
        ),
      ], complete: true);

      // Prefix (score 0) > word prefix (score 1) > mid-word in name (score 2) > store match (score 3).
      final poll = SearchIndexService.searchLocal('poll');
      expect(poll.map((e) => e.id).toList(), ['3', '2', '6', '1']);

      // Exact word match across name prefix (0) and word prefix (1).
      final pollo = SearchIndexService.searchLocal('pollo');
      expect(pollo.map((e) => e.id).toList(), ['3', '2', '6']);

      // Multi-word queries match non-contiguous tokens in name.
      final multiWord = SearchIndexService.searchLocal('pollo brasa');
      expect(multiWord.map((e) => e.id).toList(), ['3', '6']);

      final chaufa = SearchIndexService.searchLocal('arroz chaufa');
      expect(chaufa.map((e) => e.id).toList(), ['4']);

      // Cross-field query (name + store).
      final crossField = SearchIndexService.searchLocal('combo pardos');
      expect(crossField.map((e) => e.id).toList(), ['1']);

      // Accent-insensitive matching both ways.
      expect(SearchIndexService.searchLocal('cafe').map((e) => e.id), ['5']);
      expect(SearchIndexService.searchLocal('café').map((e) => e.id), ['5']);
      expect(SearchIndexService.searchLocal('pollon').map((e) => e.id), ['3']);

      // Single-character queries work immediately.
      final singleChar = SearchIndexService.searchLocal('c');
      expect(singleChar, isNotEmpty);
      expect(singleChar.first.id, '5'); // 'cafe americano' starts with 'c'

      // Limit is respected.
      expect(SearchIndexService.searchLocal('a', limit: 2).length, 2);

      // StoreService.clearCache clears SearchIndexService too.
      StoreService.clearCache();
      expect(SearchIndexService.hasIndex, isFalse);
      expect(SearchIndexService.searchLocal('pollo'), isEmpty);
    });
  });

  group('ProductSearchController', () {
    tearDown(() {
      SearchIndexService.clearCache();
    });

    test('performs 0ms local search with zero remote calls when complete', () {
      var remoteCalls = 0;
      SearchIndexService.seedForTest([
        _makeItem(id: '1', name: 'Pollo a la Brasa', storeName: 'Pardos'),
        _makeItem(id: '2', name: 'Pizza Margarita', storeName: 'Nonna'),
      ], complete: true);

      final controller = ProductSearchController(
        remoteLoader: (q, {int limit = 30}) async {
          remoteCalls++;
          return const [];
        },
      );
      addTearDown(controller.dispose);

      // 1-char typing produces results synchronously.
      controller.onQueryChanged('p');
      expect(controller.value.loading, isFalse);
      expect(controller.value.results.map((e) => e.id), ['2', '1']);

      // Narrow down, then backspace back to 1 char — always instant.
      controller.onQueryChanged('pol');
      expect(controller.value.results.map((e) => e.id), ['1']);
      controller.onQueryChanged('p');
      expect(controller.value.results.map((e) => e.id), ['2', '1']);

      // Submit also stays local with zero remote calls.
      controller.submitQuery('Pollo');
      expect(controller.value.results.map((e) => e.id), ['1']);
      expect(remoteCalls, 0);

      // Clear returns to idle immediately.
      controller.clear();
      expect(controller.value.isIdle, isTrue);
      expect(controller.value.results, isEmpty);
    });

    test(
      'keeps local results and quietly refines remotely when index is incomplete',
      () async {
        var remoteCalls = 0;
        SearchIndexService.seedForTest([
          _makeItem(id: '1', name: 'Pollo a la Brasa', storeName: 'Pardos'),
        ], complete: false);

        final controller = ProductSearchController(
          debounceDuration: const Duration(milliseconds: 20),
          remoteLoader: (q, {int limit = 30}) async {
            remoteCalls++;
            return [
              _makeItem(id: '1', name: 'Pollo a la Brasa', storeName: 'Pardos'),
              _makeItem(id: '99', name: 'Pollo Saltado', storeName: 'Wok'),
            ];
          },
        );
        addTearDown(controller.dispose);

        controller.onQueryChanged('pollo');
        expect(controller.value.loading, isFalse);
        expect(controller.value.results.map((e) => e.id), ['1']);
        expect(remoteCalls, 0);

        // Wait for quiet 20ms remote refinement.
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(remoteCalls, 1);
        expect(controller.value.results.map((e) => e.id), ['1', '99']);
      },
    );
  });

  group('ProductSearchScreen', () {
    tearDown(() {
      SearchIndexService.clearCache();
    });

    testWidgets(
      'renders instant 0ms local results on first char and backspace with zero remote calls',
      (tester) async {
        var remoteCalls = 0;
        SearchIndexService.seedForTest([
          _makeItem(
            id: 'item-1',
            name: 'Pollo a la brasa',
            storeName: 'Pardos',
            catalogCategoryName: 'Brasas',
            price: 35.0,
          ),
          _makeItem(
            id: 'item-2',
            name: 'Café pasado',
            storeName: 'Selva Café',
            catalogCategoryName: 'Bebidas',
            price: 8.5,
          ),
        ], complete: true);

        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => CartProvider(),
            child: MaterialApp(
              theme: AppTheme.light(),
              home: ProductSearchScreen(
                searchLoader: (q, {int limit = 30}) async {
                  remoteCalls++;
                  return const [];
                },
              ),
            ),
          ),
        );
        await tester.pump();

        // Single character yields immediate results with zero debounce/spinner.
        await tester.enterText(find.byType(TextField), 'P');
        await tester.pump();
        expect(find.text('Pollo a la brasa'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsNothing);

        // Accent-insensitive query matches immediately.
        await tester.enterText(find.byType(TextField), 'cafe');
        await tester.pump();
        expect(find.text('Café pasado'), findsOneWidget);
        expect(find.text('1 resultado'), findsOneWidget);

        // Backspacing to empty returns immediately to suggestions.
        await tester.enterText(find.byType(TextField), '');
        await tester.pump();
        expect(find.text('Prueba con'), findsOneWidget);

        // Even after waiting past debounce window, zero remote calls occurred.
        await tester.pump(const Duration(milliseconds: 400));
        expect(remoteCalls, 0);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'keeps existing results visible while typing and shows non-blocking progress in remote fallback',
      (tester) async {
        final firstCompleter = Completer<List<Map<String, dynamic>>>();
        final secondCompleter = Completer<List<Map<String, dynamic>>>();
        final queries = <String>[];
        var callCount = 0;

        Future<List<Map<String, dynamic>>> fakeSearch(
          String query, {
          int limit = 30,
        }) {
          expect(limit, 30);
          queries.add(query);
          callCount++;
          return callCount == 1
              ? firstCompleter.future
              : secondCompleter.future;
        }

        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => CartProvider(),
            child: MaterialApp(
              theme: AppTheme.light(),
              home: ProductSearchScreen(searchLoader: fakeSearch),
            ),
          ),
        );
        await tester.pump();

        // Starts in idle suggestions state.
        expect(find.text('Prueba con'), findsOneWidget);

        // Single-char typing does not fire noisy full-catalog searches.
        await tester.enterText(find.byType(TextField), 'P');
        await tester.pump(const Duration(milliseconds: 350));
        expect(queries, isEmpty);

        // Type first query; during debounce no spinner flashes.
        await tester.enterText(find.byType(TextField), 'Pol');
        await tester.pump(const Duration(milliseconds: 100));
        expect(queries, isEmpty);
        expect(find.text('Borrar'), findsOneWidget);

        // After 250ms debounce, initial search fires with centered loader.
        await tester.pump(const Duration(milliseconds: 220));
        expect(queries, ['Pol']);
        expect(find.byType(LinearProgressIndicator), findsNothing);

        // Complete first search with one item.
        firstCompleter.complete([
          {
            'id': 'item-1',
            'branch_catalog_item_id': 'bci-1',
            'name': 'Pollo a la brasa',
            'store_name': 'Pardos',
            'price': 35.0,
            'is_on_offer': false,
          },
        ]);
        await tester.pump();
        expect(find.text('Pollo a la brasa'), findsOneWidget);
        expect(find.text('1 resultado'), findsOneWidget);

        // Continue typing; existing results stay mounted during debounce.
        await tester.enterText(find.byType(TextField), 'Pollo');
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Pollo a la brasa'), findsOneWidget);

        // Once debounce fires, existing results stay visible with top progress bar.
        await tester.pump(const Duration(milliseconds: 220));
        expect(queries, ['Pol', 'Pollo']);
        expect(find.text('Pollo a la brasa'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);

        // Complete second search.
        secondCompleter.complete([
          {
            'id': 'item-1',
            'branch_catalog_item_id': 'bci-1',
            'name': 'Pollo a la brasa',
            'store_name': 'Pardos',
            'price': 35.0,
            'is_on_offer': false,
          },
          {
            'id': 'item-2',
            'branch_catalog_item_id': 'bci-2',
            'name': 'Pollo broaster',
            'store_name': 'El Pollón',
            'price': 22.0,
            'is_on_offer': false,
          },
        ]);
        await tester.pump();
        expect(find.byType(LinearProgressIndicator), findsNothing);
        expect(find.text('2 resultados'), findsOneWidget);
        expect(find.text('Pollo broaster'), findsOneWidget);

        // Clearing immediately returns to suggestions without waiting on debounce.
        await tester.tap(find.text('Borrar'));
        await tester.pump();
        expect(find.text('Prueba con'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

import 'package:flutter_application/screens/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('counts only valid real offers and keeps the deepest discount', () {
    final summary = HomeOffersSummary.fromProducts([
      {'price': 10, 'is_on_offer': true, 'offer_price_amount': 8},
      {'price': 50, 'is_on_offer': 'true', 'offer_price_amount': 4},
      {'price': 20, 'is_on_offer': false, 'offer_price_amount': 5},
      {'price': 20, 'is_on_offer': true, 'offer_price_amount': 25},
      {'price': 12},
    ]);

    expect(summary.count, 2);
    expect(summary.maxDiscount, 92);
  });

  test('reports no offers when the catalog has none', () {
    final summary = HomeOffersSummary.fromProducts([
      {'price': 10},
      {'price': 15, 'is_on_offer': true},
    ]);

    expect(summary.count, 0);
    expect(summary.maxDiscount, 0);
  });

  test('store offers prefer server totals and fall back to the sample', () {
    final fromServer = HomeStoreOffers.resolve(
      summary: [
        {
          'store_id': 's1',
          'store_name': 'A',
          'offer_count': 45,
          'max_discount': 46,
        },
        {
          'store_id': 's2',
          'store_name': 'B',
          'offer_count': 0,
          'max_discount': 0,
        },
      ],
      offers: [
        {
          'store_id': 's9',
          'price': 10,
          'is_on_offer': true,
          'offer_price_amount': 5,
        },
      ],
    );
    expect(fromServer.map((s) => s.storeId), ['s1']);
    final total = HomeOffersSummary.fromStores(fromServer);
    expect((total.count, total.maxDiscount), (45, 46));

    final fallback = HomeStoreOffers.resolve(
      summary: const [],
      offers: [
        {
          'store_id': 's1',
          'price': 10,
          'is_on_offer': true,
          'offer_price_amount': 9,
        },
        {
          'store_id': 's2',
          'price': 10,
          'is_on_offer': true,
          'offer_price_amount': 5,
        },
        {'store_id': 's3', 'price': 10},
      ],
    );
    expect(fallback.map((s) => s.storeId), ['s2', 's1']);
  });
}

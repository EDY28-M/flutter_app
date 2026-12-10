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
}

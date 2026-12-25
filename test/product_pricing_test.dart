import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application/core/product_pricing.dart';

void main() {
  group('ProductPricing.isOfferFlagTruthy', () {
    test('accepts boolean true, int 1, and string "true"/"1"', () {
      expect(ProductPricing.isOfferFlagTruthy(true), isTrue);
      expect(ProductPricing.isOfferFlagTruthy(1), isTrue);
      expect(ProductPricing.isOfferFlagTruthy('true'), isTrue);
      expect(ProductPricing.isOfferFlagTruthy(' TRUE '), isTrue);
      expect(ProductPricing.isOfferFlagTruthy('1'), isTrue);
      expect(ProductPricing.isOfferFlagTruthy(' 1 '), isTrue);
    });

    test('rejects false, 0, null, and arbitrary strings', () {
      expect(ProductPricing.isOfferFlagTruthy(false), isFalse);
      expect(ProductPricing.isOfferFlagTruthy(0), isFalse);
      expect(ProductPricing.isOfferFlagTruthy('false'), isFalse);
      expect(ProductPricing.isOfferFlagTruthy('0'), isFalse);
      expect(ProductPricing.isOfferFlagTruthy(''), isFalse);
      expect(ProductPricing.isOfferFlagTruthy(null), isFalse);
    });
  });

  group('ProductPricing.fromProduct', () {
    test('computes valid offer price, discount percent, and savings', () {
      final pricing = ProductPricing.fromProduct({
        'price': 20.0,
        'is_on_offer': true,
        'offer_price_amount': 15.0,
      });

      expect(pricing.basePrice, 20.0);
      expect(pricing.offerPrice, 15.0);
      expect(pricing.hasOffer, isTrue);
      expect(pricing.effectivePrice, 15.0);
      expect(pricing.discountPercent, 25);
      expect(pricing.savings, 5.0);
    });

    test(
      'falls back to base_price_amount and supports string/int offer flags',
      () {
        final pricing = ProductPricing.fromProduct({
          'base_price_amount': '40.00',
          'is_on_offer': '1',
          'offer_price_amount': '30.00',
        });

        expect(pricing.basePrice, 40.0);
        expect(pricing.offerPrice, 30.0);
        expect(pricing.discountPercent, 25);
      },
    );

    test('ignores offer price when flag is false', () {
      final pricing = ProductPricing.fromProduct({
        'price': 25.0,
        'is_on_offer': false,
        'offer_price_amount': 15.0,
      });

      expect(pricing.hasOffer, isFalse);
      expect(pricing.offerPrice, isNull);
      expect(pricing.effectivePrice, 25.0);
      expect(pricing.discountPercent, 0);
      expect(pricing.savings, 0.0);
    });

    test('rejects invalid offer prices (<= 0 or >= base price)', () {
      for (final invalidOffer in [0, -5, 20.0, 25.0]) {
        final pricing = ProductPricing.fromProduct({
          'price': 20.0,
          'is_on_offer': true,
          'offer_price_amount': invalidOffer,
        });

        expect(pricing.hasOffer, isFalse);
        expect(pricing.offerPrice, isNull);
        expect(pricing.effectivePrice, 20.0);
        expect(pricing.discountPercent, 0);
      }
    });
  });
}

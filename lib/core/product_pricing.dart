import '../widgets/fastgo_ui.dart';

/// Normalized pricing breakdown for a catalog or offer product record.
class ProductPricing {
  final double basePrice;
  final double? offerPrice;
  final int discountPercent;

  const ProductPricing({
    required this.basePrice,
    required this.offerPrice,
    required this.discountPercent,
  });

  bool get hasOffer => offerPrice != null;

  double get effectivePrice => offerPrice ?? basePrice;

  double get savings => offerPrice != null && basePrice > offerPrice!
      ? basePrice - offerPrice!
      : 0.0;

  /// Parses offer flag values that may arrive as booleans, ints, or strings.
  static bool isOfferFlagTruthy(dynamic value) {
    if (value == true || value == 1) return true;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      return normalized == 'true' || normalized == '1';
    }
    return false;
  }

  /// Computes normalized base price, validated offer price (`0 < offer < base`),
  /// and rounded discount percentage from a product map.
  factory ProductPricing.fromProduct(Map<String, dynamic> product) {
    final base = FastGoUi.number(
      product['price'] ?? product['base_price_amount'],
    );
    final isOffer = isOfferFlagTruthy(product['is_on_offer']);
    final rawOffer = product['offer_price_amount'];

    double? validOffer;
    if (isOffer && rawOffer != null) {
      final candidate = FastGoUi.number(rawOffer);
      if (candidate > 0 && candidate < base) {
        validOffer = candidate;
      }
    }

    final percent = validOffer != null && base > 0
        ? (((base - validOffer) / base) * 100).round()
        : 0;

    return ProductPricing(
      basePrice: base,
      offerPrice: validOffer,
      discountPercent: percent,
    );
  }
}

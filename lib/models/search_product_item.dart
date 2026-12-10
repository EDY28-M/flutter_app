import '../core/product_pricing.dart';

/// Fast text normalization utilities for accent-insensitive Spanish search.
class SearchText {
  SearchText._();

  /// Normalizes [input] to lowercase ASCII without Spanish diacritics,
  /// collapsing internal whitespace and trimming leading/trailing spaces.
  ///
  /// Uses a single-pass code-unit loop with zero regular expressions so
  /// indexing thousands of items stays sub-millisecond.
  static String normalize(String input) {
    if (input.isEmpty) return '';

    final buffer = StringBuffer();
    var pendingSpace = false;
    var hasOutput = false;

    final units = input.codeUnits;
    for (var i = 0; i < units.length; i++) {
      final cu = units[i];

      // Collapse ASCII whitespace and non-breaking spaces.
      if (cu <= 0x20 || cu == 0x00A0) {
        if (hasOutput) pendingSpace = true;
        continue;
      }

      // Skip combining diacritical marks (handles NFD-decomposed input from iOS).
      if (cu >= 0x0300 && cu <= 0x036F) {
        continue;
      }

      if (pendingSpace) {
        buffer.writeCharCode(0x20);
        pendingSpace = false;
      }

      if (cu >= 0x41 && cu <= 0x5A) {
        // ASCII A-Z -> a-z
        buffer.writeCharCode(cu + 32);
      } else {
        buffer.writeCharCode(_foldLatinCodeUnit(cu));
      }
      hasOutput = true;
    }

    return buffer.toString();
  }

  static int _foldLatinCodeUnit(int cu) {
    switch (cu) {
      case 0x00E1: // á
      case 0x00E0: // à
      case 0x00E4: // ä
      case 0x00E2: // â
      case 0x00C1: // Á
      case 0x00C0: // À
      case 0x00C4: // Ä
      case 0x00C2: // Â
        return 0x61; // a
      case 0x00E9: // é
      case 0x00E8: // è
      case 0x00EB: // ë
      case 0x00EA: // ê
      case 0x00C9: // É
      case 0x00C8: // È
      case 0x00CB: // Ë
      case 0x00CA: // Ê
        return 0x65; // e
      case 0x00ED: // í
      case 0x00EC: // ì
      case 0x00EF: // ï
      case 0x00EE: // î
      case 0x00CD: // Í
      case 0x00CC: // Ì
      case 0x00CF: // Ï
      case 0x00CE: // Î
        return 0x69; // i
      case 0x00F3: // ó
      case 0x00F2: // ò
      case 0x00F6: // ö
      case 0x00F4: // ô
      case 0x00D3: // Ó
      case 0x00D2: // Ò
      case 0x00D6: // Ö
      case 0x00D4: // Ô
        return 0x6F; // o
      case 0x00FA: // ú
      case 0x00F9: // ù
      case 0x00FC: // ü
      case 0x00FB: // û
      case 0x00DA: // Ú
      case 0x00D9: // Ù
      case 0x00DC: // Ü
      case 0x00DB: // Û
        return 0x75; // u
      case 0x00F1: // ñ
      case 0x00D1: // Ñ
        return 0x6E; // n
      default:
        return cu;
    }
  }
}

/// Immutable catalog item tailored for instant in-memory search and
/// zero-allocation list row rendering.
class SearchProductItem {
  final String id;
  final String name;
  final String? description;
  final String? imageUrl;
  final String? storeId;
  final String? storeName;
  final String? categoryName;
  final String? catalogCategoryName;
  final String? brand;
  final String? branchId;
  final String? branchCatalogItemId;
  final String? variantId;
  final Map<String, dynamic>? variant;
  final ProductPricing pricing;
  final bool directoryOnly;
  final Map<String, dynamic>? directoryStore;
  final Map<String, dynamic> rawMap;

  // Precomputed display and identity fields.
  final String uniqueKey;
  final String meta;

  // Precomputed normalized search fields.
  final String normName;
  final String normStore;
  final String normCategory;
  final String normBrand;
  final String normAll;

  const SearchProductItem._({
    required this.id,
    required this.name,
    required this.description,
    required this.imageUrl,
    required this.storeId,
    required this.storeName,
    required this.categoryName,
    required this.catalogCategoryName,
    required this.brand,
    required this.branchId,
    required this.branchCatalogItemId,
    required this.variantId,
    required this.variant,
    required this.pricing,
    required this.directoryOnly,
    required this.directoryStore,
    required this.rawMap,
    required this.uniqueKey,
    required this.meta,
    required this.normName,
    required this.normStore,
    required this.normCategory,
    required this.normBrand,
    required this.normAll,
  });

  factory SearchProductItem.fromJson(Map<String, dynamic> map) {
    final id = (map['id'] ?? '').toString();
    final rawName = map['name'] as String?;
    final name = (rawName != null && rawName.isNotEmpty) ? rawName : 'Producto';
    final description = map['description'] as String?;
    final imageUrl = map['image_url'] as String?;
    final storeId = map['store_id'] as String?;
    final storeName = map['store_name'] as String?;
    final categoryName = map['category_name'] as String?;
    final catalogCategoryName = map['catalog_category_name'] as String?;
    final brand = map['brand'] as String?;
    final branchId = map['branch_id'] as String?;
    final branchCatalogItemId = map['branch_catalog_item_id'] as String?;
    final variantId = map['variant_id'] as String?;
    final rawVariant = map['variant'];
    final variant = rawVariant is Map<String, dynamic>
        ? rawVariant
        : rawVariant is Map
        ? Map<String, dynamic>.from(rawVariant)
        : null;
    final directoryOnly = map['directory_only'] == true;
    final rawDirectoryStore = map['directory_store'];
    final directoryStore = rawDirectoryStore is Map<String, dynamic>
        ? rawDirectoryStore
        : rawDirectoryStore is Map
        ? Map<String, dynamic>.from(rawDirectoryStore)
        : null;

    final pricing = ProductPricing.fromProduct(map);
    final uniqueKey = '${id}_${branchCatalogItemId ?? ''}';

    final displayCategory = catalogCategoryName ?? categoryName;
    final hasStore = storeName != null && storeName.isNotEmpty;
    final hasCategory = displayCategory != null && displayCategory.isNotEmpty;
    final meta = hasStore && hasCategory
        ? '$storeName  ·  $displayCategory'
        : hasStore
        ? storeName
        : hasCategory
        ? displayCategory
        : '';

    final normName = SearchText.normalize(name);
    final normStore = SearchText.normalize(storeName ?? '');
    final categorySource =
        catalogCategoryName != null &&
            categoryName != null &&
            catalogCategoryName != categoryName
        ? '$catalogCategoryName $categoryName'
        : (catalogCategoryName ?? categoryName ?? '');
    final normCategory = SearchText.normalize(categorySource);
    final normBrand = SearchText.normalize(brand ?? '');
    final normAll = '$normName $normStore $normCategory $normBrand';

    return SearchProductItem._(
      id: id,
      name: name,
      description: description,
      imageUrl: imageUrl,
      storeId: storeId,
      storeName: storeName,
      categoryName: categoryName,
      catalogCategoryName: catalogCategoryName,
      brand: brand,
      branchId: branchId,
      branchCatalogItemId: branchCatalogItemId,
      variantId: variantId,
      variant: variant,
      pricing: pricing,
      directoryOnly: directoryOnly,
      directoryStore: directoryStore,
      rawMap: map,
      uniqueKey: uniqueKey,
      meta: meta,
      normName: normName,
      normStore: normStore,
      normCategory: normCategory,
      normBrand: normBrand,
      normAll: normAll,
    );
  }

  /// Returns a product map ready for [ProductDetailSheet.show], ensuring
  /// `base_price_amount` is always populated.
  Map<String, dynamic> toProductMap() {
    return <String, dynamic>{...rawMap, 'base_price_amount': pricing.basePrice};
  }
}

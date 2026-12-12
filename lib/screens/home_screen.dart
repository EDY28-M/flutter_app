import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../core/fastgo_colors.dart';
import '../core/product_pricing.dart';
import '../providers/auth_provider.dart';
import '../services/address_service.dart';
import '../services/search_index_service.dart';
import '../services/store_service.dart';
import '../widgets/discount_badge.dart';
import '../widgets/fastgo_ui.dart';
import '../widgets/product_detail_sheet.dart';
import 'addresses_screen.dart';
import 'saved_stores_screen.dart';
import 'offers_screen.dart';
import 'product_search_screen.dart';
import 'store_catalog_screen.dart';
import 'store_categories_screen.dart';
import 'stores_list_screen.dart';
import '../core/fastgo_type.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();

  /// Kept as a small compatibility helper for existing tests. Screen colors
  /// come from FastGoColors.
  static Map<String, dynamic> themeForCategory(String categoryName) {
    final code = categoryName.trim().toLowerCase();
    if (code.contains('farmacia') ||
        code.contains('pharmacy') ||
        code.contains('salud')) {
      return {
        'bg': Colors.blue.shade100,
        'border': Colors.blue.shade200,
        'iconColor': Colors.blue.shade600,
        'icon': Icons.local_pharmacy_rounded,
      };
    }
    if (code.contains('tienda') ||
        code.contains('store') ||
        code.contains('market')) {
      return {
        'bg': Colors.green.shade100,
        'border': Colors.green.shade200,
        'iconColor': Colors.green.shade600,
        'icon': Icons.shopping_basket_rounded,
      };
    }
    if (code.contains('comida') ||
        code.contains('restaurant') ||
        code.contains('fast') ||
        code.contains('cafe')) {
      return {
        'bg': Colors.orange.shade100,
        'border': Colors.orange.shade200,
        'iconColor': Colors.orange.shade800,
        'icon': Icons.restaurant_rounded,
      };
    }
    if (code.contains('tech') || code.contains('tecnolog')) {
      return {
        'bg': Colors.teal.shade100,
        'border': Colors.teal.shade200,
        'iconColor': Colors.teal.shade600,
        'icon': Icons.devices_rounded,
      };
    }
    if (code.contains('boutique') || code.contains('moda')) {
      return {
        'bg': Colors.purple.shade100,
        'border': Colors.purple.shade200,
        'iconColor': Colors.purple.shade600,
        'icon': Icons.checkroom_rounded,
      };
    }
    return {
      'bg': Colors.brown.shade100,
      'border': Colors.brown.shade200,
      'iconColor': Colors.brown.shade600,
      'icon': Icons.storefront_rounded,
    };
  }
}

class _HomeScreenState extends State<HomeScreen> {
  final ScrollController _scrollController = ScrollController();
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _popularProducts = [];
  List<Map<String, dynamic>> _stores = [];
  List<_StoreGroup> _cachedStoreGroups = const [];
  HomeOffersSummary _offersSummary = HomeOffersSummary.none;
  Map<String, dynamic>? _address;
  bool _loading = true;
  String? _error;
  int _addressRequest = 0;

  @override
  void initState() {
    super.initState();
    AddressService.changes.addListener(_refreshAddress);
    _load();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    AddressService.changes.removeListener(_refreshAddress);
    super.dispose();
  }

  Future<void> _refreshAddress() async {
    final request = ++_addressRequest;
    try {
      final value = await AddressService.getDefaultAddress();
      if (mounted && request == _addressRequest) {
        setState(() => _address = value);
      }
    } catch (_) {}
  }

  Future<void> _load({bool forceRefresh = false}) async {
    // Cache hit (the common case: coming back to this tab, or reopening
    // the app) resolves instantly, so this spinner only really shows on
    // the very first load or when the connection is slow.
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    // The address is a nice-to-have: failing to load it must never block
    // the catalog.
    _refreshAddress();
    try {
      final result = await Future.wait([
        StoreService.getCategories(forceRefresh: forceRefresh),
        StoreService.getPopularProducts(
          perStore: 15,
          forceRefresh: forceRefresh,
        ),
        StoreService.getPopularStores(forceRefresh: forceRefresh),
      ]);
      if (!mounted) return;
      final allDirectory =
          result[2].isNotEmpty &&
          result[2].every((s) => s['directory_only'] == true);
      final nextPopularProducts = !allDirectory
          ? result[1]
          : [
              for (final store in result[2])
                for (final product
                    in (store['preview_products'] as List? ?? const [])
                        .whereType<Map<String, dynamic>>())
                  {
                    ...product,
                    'store_name': store['name'],
                    'store_id': store['id'],
                    'directory_store': store,
                  },
            ];
      final nextStoreGroups = _buildStoreGroups(nextPopularProducts);
      setState(() {
        _categories = result[0];
        _popularProducts = nextPopularProducts;
        _cachedStoreGroups = nextStoreGroups;
        _offersSummary = allDirectory
            ? HomeOffersSummary.none
            : HomeOffersSummary.fromProducts(nextPopularProducts);
        _stores = result[2];
        _loading = false;
      });
      if (!allDirectory) {
        unawaited(SearchIndexService.warmUp(forceRefresh: forceRefresh));
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'No pudimos cargar el contenido. Revisa tu conexión.';
      });
    }
  }

  /// Groups [products] by store ID (falling back to store name when absent) in
  /// first-seen order, so the home screen can show per-store rails.
  List<_StoreGroup> _buildStoreGroups(List<Map<String, dynamic>> products) {
    final order = <String>[];
    final byKey = <String, List<Map<String, dynamic>>>{};
    final nameByKey = <String, String>{};
    final storeIdByKey = <String, String>{};
    final branchIdByKey = <String, String>{};
    for (final product in products) {
      final name = (product['store_name'] as String?)?.trim();
      if (name == null || name.isEmpty) continue;
      final storeId = (product['store_id'] as String?)?.trim() ?? '';
      final key = storeId.isNotEmpty ? storeId : name;
      final branchId = (product['branch_id'] as String?)?.trim() ?? '';
      if (!byKey.containsKey(key)) {
        order.add(key);
        nameByKey[key] = name;
        storeIdByKey[key] = storeId;
      }
      if ((branchIdByKey[key] ?? '').isEmpty && branchId.isNotEmpty) {
        branchIdByKey[key] = branchId;
      }
      byKey.putIfAbsent(key, () => []).add(product);
    }
    return [
      for (final key in order)
        _StoreGroup(
          storeId: storeIdByKey[key] ?? '',
          branchId: branchIdByKey[key] ?? '',
          name: nameByKey[key]!,
          products: byKey[key]!,
        ),
    ];
  }

  Future<void> _openAddresses() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddressesScreen()),
    );
    if (mounted) await _refreshAddress();
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final firstName = context.select<AuthProvider, String?>(
      (auth) => (auth.user?['first_name'] as String?)?.trim(),
    );
    final isDirectoryOnly =
        _stores.isNotEmpty && _stores.every((s) => s['directory_only'] == true);
    final pad = const EdgeInsets.symmetric(horizontal: 16);
    final textScale = MediaQuery.textScalerOf(
      context,
    ).scale(1).clamp(1.0, 1.35);
    final storeRailHeight = 138.0 + 95.0 * textScale;
    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => _load(forceRefresh: true),
          color: colors.accent,
          backgroundColor: colors.surfaceRaised,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: pad.copyWith(top: 4),
                sliver: SliverToBoxAdapter(
                  child: _HomeHeader(
                    firstName: firstName,
                    address: _address,
                    onChangeAddress: _openAddresses,
                  ),
                ),
              ),
              if (_loading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: FastGoLoading(),
                )
              else if (_error != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: FastGoEmptyState(
                    icon: Icons.wifi_off_rounded,
                    title: 'No hay conexión con FastGo',
                    message: _error!,
                    onRetry: _load,
                  ),
                )
              else ...[
                if (_categories.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _CategoryRail(categories: _categories),
                  ),
                if (_stores.isNotEmpty) ...[
                  SliverPadding(
                    padding: pad.copyWith(top: 25, bottom: 16),
                    sliver: SliverToBoxAdapter(
                      child: _NearbyHeading(
                        title: isDirectoryOnly
                            ? 'Comercios de Tingo María'
                            : 'Cerca de ti',
                        subtitle: 'Descubre comercios de tu ciudad',
                        onAction: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => StoresListScreen(
                              categoryName: isDirectoryOnly
                                  ? 'Comercios locales'
                                  : 'Todas las tiendas',
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: storeRailHeight,
                      child: ListView.separated(
                        padding: pad,
                        scrollDirection: Axis.horizontal,
                        itemCount: _stores.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (_, index) => SizedBox(
                          width: 218,
                          child: StoreCard(
                            store: _stores[index],
                            categoryHint: 'tienda',
                            compact: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                SliverPadding(
                  padding: pad.copyWith(top: 24, bottom: 12),
                  sliver: SliverToBoxAdapter(
                    child: FastGoSectionHeader(
                      commerceScale: true,
                      title: isDirectoryOnly
                          ? 'Productos locales'
                          : 'Antojos para hoy',
                      subtitle: isDirectoryOnly
                          ? 'Precios de referencia en tu zona'
                          : null,
                      actionLabel: 'Ver todas',
                      onAction: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => isDirectoryOnly
                              ? const StoresListScreen(
                                  categoryName: 'Comercios locales',
                                )
                              : const OffersScreen(),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_popularProducts.isEmpty)
                  const SliverToBoxAdapter(
                    child: FastGoEmptyState(
                      icon: Icons.inventory_2_outlined,
                      title: 'Todavía no hay productos destacados',
                      message:
                          'Explora una categoría para ver las tiendas disponibles.',
                    ),
                  )
                else
                  SliverPadding(
                    padding: pad,
                    sliver: SliverList.builder(
                      itemCount: math.min(_popularProducts.length, 20),
                      itemBuilder: (_, index) =>
                          _ProductCard(product: _popularProducts[index]),
                    ),
                  ),
                if (_offersSummary.count > 0)
                  SliverPadding(
                    padding: pad.copyWith(top: 18),
                    sliver: SliverToBoxAdapter(
                      child: FastGoRise(
                        index: 3,
                        child: _PromoCard(
                          summary: _offersSummary,
                          photo: _popularProducts
                              .where(
                                (p) =>
                                    ProductPricing.fromProduct(p).hasOffer &&
                                    (p['image_url']?.toString().isNotEmpty ??
                                        false),
                              )
                              .firstOrNull?['image_url']
                              ?.toString(),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const OffersScreen(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                for (final group in _cachedStoreGroups) ...[
                  SliverPadding(
                    padding: pad.copyWith(top: 24, bottom: 12),
                    sliver: SliverToBoxAdapter(
                      child: FastGoSectionHeader(
                        commerceScale: true,
                        title: group.name,
                        subtitle: group.products.length == 1
                            ? '1 producto destacado'
                            : '${group.products.length} productos destacados',
                        actionLabel:
                            (group.products.first['directory_only'] == true &&
                                    group.products.first['directory_store']
                                        is Map<String, dynamic>) ||
                                (group.storeId.isNotEmpty &&
                                    group.branchId.isNotEmpty)
                            ? 'Ver tienda'
                            : null,
                        onAction:
                            (group.products.first['directory_only'] == true &&
                                    group.products.first['directory_store']
                                        is Map<String, dynamic>) ||
                                (group.storeId.isNotEmpty &&
                                    group.branchId.isNotEmpty)
                            ? () {
                                final first = group.products.first;
                                if (first['directory_only'] == true &&
                                    first['directory_store']
                                        is Map<String, dynamic>) {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => StoreCategoriesScreen(
                                        store:
                                            first['directory_store']
                                                as Map<String, dynamic>,
                                      ),
                                    ),
                                  );
                                  return;
                                }
                                if (group.storeId.isEmpty ||
                                    group.branchId.isEmpty) {
                                  return;
                                }
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => StoreCatalogScreen(
                                      storeId: group.storeId,
                                      branchId: group.branchId,
                                      storeName: group.name,
                                    ),
                                  ),
                                );
                              }
                            : null,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: pad,
                    sliver: SliverList.builder(
                      itemCount: group.products.length,
                      itemBuilder: (_, index) => _ProductCard(
                        product: group.products[index],
                        showStore: false,
                      ),
                    ),
                  ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 132)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One store's identifiers, display name, and popular products.
class _StoreGroup {
  final String storeId;
  final String branchId;
  final String name;
  final List<Map<String, dynamic>> products;

  const _StoreGroup({
    required this.storeId,
    required this.branchId,
    required this.name,
    required this.products,
  });
}

class _HomeHeader extends StatelessWidget {
  final String? firstName;
  final Map<String, dynamic>? address;
  final VoidCallback onChangeAddress;

  const _HomeHeader({
    required this.firstName,
    required this.address,
    required this.onChangeAddress,
  });

  String get _addressLine {
    final a = address;
    if (a == null) return 'Elige una dirección';
    final label = (a['label'] as String?)?.trim();
    final line = (a['address_line1'] as String?)?.trim() ?? '';
    if (label == null || label.isEmpty) return line;
    return line.isEmpty ? label : '$label · $line';
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final name = firstName == null || firstName!.isEmpty ? null : firstName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            FastGoLogo(height: 27, color: colors.accent),
            const SizedBox(width: 12),
            Expanded(
              child: FastGoPressable(
                semanticLabel: 'Cambiar dirección de entrega',
                onTap: onChangeAddress,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Entregar en',
                      style: FastGoType.text(
                        FastGoType.shopMetaSize,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _addressLine,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: FastGoType.text(
                              FastGoType.shopItemSize,
                              weight: FontWeight.w600,
                              color: colors.text,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          LucideIcons.chevronDown,
                          size: 15,
                          color: colors.text,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Tiendas guardadas',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SavedStoresScreen()),
              ),
              icon: Icon(LucideIcons.heart, color: colors.text, size: 22),
              style: IconButton.styleFrom(
                minimumSize: const Size(44, 44),
                side: BorderSide(color: colors.line),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (name != null)
          Text(
            'Hola, $name.',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FastGoType.text(
              FastGoType.shopBodySize,
              color: colors.textSecondary,
            ),
          ),
        const SizedBox(height: 4),
        Text(
          'Tu día sabe mejor.',
          style: FastGoType.shopDisplay(
            FastGoType.shopTitleSize,
            color: colors.text,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'Todo lo que te gusta, más cerca.',
          style: FastGoType.text(
            FastGoType.shopBodySize,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        FastGoPressable(
          semanticLabel: 'Buscar platos, productos o tiendas',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ProductSearchScreen()),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF1EEEA),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.search, color: colors.textSecondary, size: 21),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Busca algo que te guste',
                    style: FastGoType.text(
                      FastGoType.shopBodySize,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _NearbyHeading extends StatelessWidget {
  const _NearbyHeading({
    required this.title,
    required this.subtitle,
    required this.onAction,
  });
  final String title, subtitle;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: FastGoType.shopDisplay(
                  FastGoType.shopSectionSize,
                  color: c.text,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: FastGoType.text(
                  FastGoType.shopSupportingSize,
                  color: c.textSecondary,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Ver todas las tiendas',
          onPressed: onAction,
          icon: Icon(LucideIcons.arrowRight, size: 20, color: c.accentText),
        ),
      ],
    );
  }
}

class _CategoryRail extends StatelessWidget {
  final List<Map<String, dynamic>> categories;

  const _CategoryRail({required this.categories});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final pad = const EdgeInsets.symmetric(horizontal: 16);

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final thumbCacheSize = (68 * dpr).round().clamp(1, 512);

    Widget buildCard(Map<String, dynamic> category, {double? width}) {
      final code = category['code'] as String? ?? '';
      var name = category['name'] as String? ?? 'Categoría';
      if (name.toLowerCase().contains('boutique')) name = 'Boutique';
      if (name.toLowerCase().contains('cafeter')) name = 'Café';
      final lower = '$code $name'.toLowerCase();
      final reference = lower.contains('boutique') || lower.contains('ropa')
          ? 'boutique'
          : lower.contains('cafe') || lower.contains('café')
          ? 'cafe'
          : lower.contains('comida') ||
                lower.contains('restaur') ||
                lower.contains('food')
          ? 'comida'
          : lower.contains('farma') || lower.contains('pharm')
          ? 'farmacia'
          : null;
      final photo = reference == null
          ? FastGoUi.categoryPhoto(code) ?? FastGoUi.categoryPhoto(name)
          : 'assets/photos/category_reference_$reference.webp';
      return FastGoPressable(
        semanticLabel: name,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                StoresListScreen(categoryCode: code, categoryName: name),
          ),
        ),
        child: Container(
          width: width,
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 68,
                  height: 68,
                  color: colors.surface,
                  child: photo == null
                      ? Icon(
                          Icons.storefront_outlined,
                          color: colors.textSecondary,
                        )
                      : Image.asset(
                          photo,
                          cacheWidth: thumbCacheSize,
                          fit: BoxFit.contain,
                        ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: FastGoType.text(
                  FastGoType.shopMetaSize,
                  weight: FontWeight.w500,
                  color: colors.text,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final screenW = MediaQuery.sizeOf(context).width;
    final availableW = screenW - pad.left - pad.right;
    final cardW = (availableW - 3 * 10) / 4;
    final textScale = MediaQuery.textScalerOf(
      context,
    ).scale(1).clamp(1.0, 1.35);

    return Padding(
      padding: pad.copyWith(top: 10),
      child: SizedBox(
        height: 68.0 + 36.0 * textScale,
        child: ClipRect(
          child: ListView.separated(
            padding: EdgeInsets.zero,
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, index) =>
                buildCard(categories[index], width: cardW),
          ),
        ),
      ),
    );
  }
}

/// Live discount figures derived from the products the home screen already
/// loaded, so the promo card never advertises an offer that does not exist.
@immutable
@visibleForTesting
class HomeOffersSummary {
  final int count;
  final int maxDiscount;

  const HomeOffersSummary({required this.count, required this.maxDiscount});

  static const none = HomeOffersSummary(count: 0, maxDiscount: 0);

  factory HomeOffersSummary.fromProducts(List<Map<String, dynamic>> products) {
    var count = 0;
    var maxDiscount = 0;
    for (final product in products) {
      final pricing = ProductPricing.fromProduct(product);
      if (!pricing.hasOffer || pricing.discountPercent <= 0) continue;
      count++;
      maxDiscount = math.max(maxDiscount, pricing.discountPercent);
    }
    return HomeOffersSummary(count: count, maxDiscount: maxDiscount);
  }
}

/// Editorial campaign: product photography instead of a decorative logo.
class _PromoCard extends StatelessWidget {
  const _PromoCard({required this.summary, required this.onTap, this.photo});
  final HomeOffersSummary summary;
  final VoidCallback onTap;
  final String? photo;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF56270F);
    return FastGoPressable(
      onTap: onTap,
      semanticLabel: 'Ver ofertas: ${summary.count} productos con descuento',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: ColoredBox(
          color: const Color(0xFFF3D7BC),
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'OFERTAS DE HOY',
                        style: FastGoType.text(
                          FastGoType.shopNavSize,
                          weight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        'Date un gusto.',
                        style: FastGoType.shopDisplay(
                          24,
                          color: ink,
                          height: 1.12,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Tus favoritos por menos.',
                        style: FastGoType.text(
                          FastGoType.shopMetaSize,
                          color: ink,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Container(
                            width: 25,
                            height: 25,
                            decoration: const BoxDecoration(
                              color: Color(0xFF241B17),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              LucideIcons.arrowUpRight,
                              size: 15,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              'Descubrir ofertas',
                              style: FastGoType.text(
                                FastGoType.shopMetaSize,
                                color: ink,
                                weight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: 126,
                height: 126,
                child: FastGoImage(
                  url: photo,
                  width: 126,
                  height: 126,
                  fallbackAsset: 'assets/photos/burger_4x3.webp',
                  borderRadius: BorderRadius.zero,
                  semanticLabel: 'Imagen ilustrativa de ofertas',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Map<String, dynamic> product;
  final bool showStore;

  const _ProductCard({required this.product, this.showStore = true});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final name = product['name'] as String? ?? 'Producto';
    final store = product['store_name'] as String? ?? 'Tienda';
    final isDirectory = product['directory_only'] == true;
    final pricing = ProductPricing.fromProduct(product);
    void open() {
      if (isDirectory) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => StoreCategoriesScreen(
              store: product['directory_store'] as Map<String, dynamic>,
            ),
          ),
        );
      } else {
        ProductDetailSheet.show(context, product);
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: FastGoPressable(
              onTap: open,
              semanticLabel: '$name de $store',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showStore) ...[
                    Text(
                      store,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FastGoType.text(
                        FastGoType.shopMetaSize,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: FastGoType.text(
                      FastGoType.shopItemSize,
                      weight: FontWeight.w600,
                      color: colors.text,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 8),
                  FastGoPrice(
                    current: pricing.effectivePrice,
                    previous: pricing.hasOffer ? pricing.basePrice : null,
                    size: 17,
                  ),
                  if (isDirectory)
                    Text(
                      'Precio referencial',
                      style: FastGoType.text(
                        FastGoType.shopMetaSize,
                        color: colors.textSecondary,
                      ),
                    )
                  else if (pricing.hasOffer)
                    Text(
                      'Precio especial',
                      style: FastGoType.text(
                        FastGoType.shopMetaSize,
                        color: colors.accentText,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          SizedBox(
            width: 104,
            child: Column(
              children: [
                FastGoPressable(
                  onTap: open,
                  child: Stack(
                    children: [
                      FastGoImage(
                        url: product['image_url'] as String?,
                        width: 104,
                        height: 88,
                        borderRadius: BorderRadius.circular(12),
                        semanticLabel: name,
                      ),
                      if (pricing.discountPercent > 0)
                        Positioned(
                          top: 5,
                          left: 5,
                          child: DiscountBadge(
                            percent: pricing.discountPercent,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                FastGoOutlineButton(
                  label: isDirectory ? 'Ver' : 'Agregar',
                  expand: true,
                  onPressed: open,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

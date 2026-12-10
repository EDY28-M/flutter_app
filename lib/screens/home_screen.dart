import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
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
  final ValueNotifier<bool> _logoVisible = ValueNotifier<bool>(true);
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
    _scrollController.addListener(_onScroll);
    AddressService.changes.addListener(_refreshAddress);
    _load();
  }

  void _onScroll() {
    final visible =
        !_scrollController.hasClients || _scrollController.offset <= 220;
    if (_logoVisible.value != visible) {
      _logoVisible.value = visible;
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _logoVisible.dispose();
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
    final pad = FastGoUi.pagePadding(context);
    final textScale = MediaQuery.textScalerOf(
      context,
    ).scale(1).clamp(1.0, 1.35);
    final topProductRailHeight = 114.0 + 108.0 * textScale;
    final storeProductRailHeight = 114.0 + 92.0 * textScale;
    final storeRailHeight = 100.0 + 96.0 * textScale;
    return Scaffold(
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
                padding: pad.copyWith(top: 12),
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
                if (_offersSummary.count > 0)
                  SliverPadding(
                    padding: pad.copyWith(top: 18),
                    sliver: SliverToBoxAdapter(
                      child: FastGoRise(
                        index: 3,
                        child: _PromoCard(
                          summary: _offersSummary,
                          logoActiveListenable: _logoVisible,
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
                if (_stores.isNotEmpty) ...[
                  SliverPadding(
                    padding: pad.copyWith(top: 22, bottom: 12),
                    sliver: SliverToBoxAdapter(
                      child: FastGoSectionHeader(
                        title: isDirectoryOnly
                            ? 'Comercios de Tingo María'
                            : 'Tiendas cerca de ti',
                        highlight: isDirectoryOnly
                            ? 'Tingo María'
                            : 'cerca de ti',
                        actionLabel: 'Ver todas',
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
                          width: 256,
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
                      title: isDirectoryOnly
                          ? 'Productos locales'
                          : 'Ofertas de hoy',
                      highlight: isDirectoryOnly ? 'locales' : 'hoy',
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
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: topProductRailHeight,
                      child: ListView.separated(
                        padding: pad,
                        scrollDirection: Axis.horizontal,
                        // List is round-robin across stores, so the first
                        // 20 already mix stores; per-store rails show the rest.
                        itemCount: math.min(_popularProducts.length, 20),
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (_, index) =>
                            _ProductCard(product: _popularProducts[index]),
                      ),
                    ),
                  ),
                for (final group in _cachedStoreGroups) ...[
                  SliverPadding(
                    padding: pad.copyWith(top: 24, bottom: 12),
                    sliver: SliverToBoxAdapter(
                      child: FastGoSectionHeader(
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
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: storeProductRailHeight,
                      child: ListView.separated(
                        padding: pad,
                        scrollDirection: Axis.horizontal,
                        itemCount: group.products.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (_, index) => _ProductCard(
                          product: group.products[index],
                          showStore: false,
                        ),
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
    final question = name == null
        ? '¿Qué se te antoja hoy?'
        : '¿Qué se te antoja hoy, $name?';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            FastGoLogo(height: 27, color: colors.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Entregar en',
                    style: FastGoType.text(
                      12,
                      weight: FontWeight.w500,
                      color: colors.textSecondary,
                    ),
                  ),
                  Text(
                    _addressLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FastGoType.text(
                      15,
                      weight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: onChangeAddress,
              style: TextButton.styleFrom(
                foregroundColor: colors.accentText,
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: FastGoType.text(14, weight: FontWeight.w700),
              ),
              child: const Text('Cambiar'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FastGoPageTitle(question, highlight: 'antoja', size: 30),
        const SizedBox(height: 16),
        FastGoPressable(
          semanticLabel: 'Buscar platos, productos o tiendas',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ProductSearchScreen()),
          ),
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: colors.lineStrong),
            ),
            child: Row(
              children: [
                Icon(Icons.search, color: colors.textSecondary, size: 21),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Busca platos, productos o tiendas',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FastGoType.text(14, color: colors.textSecondary),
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

class _CategoryRail extends StatelessWidget {
  final List<Map<String, dynamic>> categories;

  const _CategoryRail({required this.categories});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final pad = FastGoUi.pagePadding(context);

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final thumbCacheSize = (64 * dpr).round().clamp(1, 512);

    Widget buildCard(Map<String, dynamic> category, {double? width}) {
      final code = category['code'] as String? ?? '';
      var name = category['name'] as String? ?? 'Categoría';
      if (name.toLowerCase().contains('boutique')) name = 'Boutique';
      if (name.toLowerCase().contains('cafeter')) name = 'Café';
      final photo =
          FastGoUi.categoryPhoto(code) ?? FastGoUi.categoryPhoto(name);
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
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  width: 64,
                  height: 64,
                  color: colors.surface,
                  child: photo == null
                      ? Icon(
                          Icons.storefront_outlined,
                          color: colors.textSecondary,
                        )
                      : Image.asset(
                          photo,
                          cacheWidth: thumbCacheSize,
                          fit: BoxFit.cover,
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
                  12,
                  weight: FontWeight.w600,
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
      padding: pad.copyWith(top: 18),
      child: SizedBox(
        height: 64.0 + 36.0 * textScale,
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

/// Offers card with the corner cuts of the F logo, fed by [HomeOffersSummary].
class _PromoCard extends StatelessWidget {
  final HomeOffersSummary summary;
  final VoidCallback onTap;
  final ValueListenable<bool> logoActiveListenable;

  const _PromoCard({
    required this.summary,
    required this.onTap,
    required this.logoActiveListenable,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final productsLabel = summary.count == 1
        ? '1 producto con descuento'
        : '${summary.count} productos con descuento';
    return FastGoPressable(
      onTap: onTap,
      semanticLabel:
          'Hasta ${summary.maxDiscount} % de descuento hoy, $productsLabel. '
          'Ver ofertas',
      child: ClipPath(
        clipper: const FastGoCornerCut(22),
        child: Container(
          height: 120,
          color: const Color(0xFF9D310D),
          child: Stack(
            children: [
              Positioned(
                right: -34,
                top: -30,
                child: Container(
                  width: 190,
                  height: 190,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.accent.withValues(alpha: .28),
                  ),
                ),
              ),
              Positioned(
                right: 52,
                bottom: 16,
                child: Container(
                  width: 64,
                  height: 10,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    color: Colors.black.withValues(alpha: 0.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.4),
                        blurRadius: 6,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                right: 54,
                top: 22,
                child: _FloatingLogo(activeListenable: logoActiveListenable),
              ),
              Positioned(
                left: 20,
                // Keeps the copy clear of the floating F mark on the right.
                right: 124,
                top: 0,
                bottom: 0,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ofertas de hoy',
                      style: FastGoType.text(13, color: Colors.white70),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          style: FastGoType.shopDisplay(
                            28,
                            color: Colors.white,
                          ),
                          children: [
                            const TextSpan(text: 'Hasta '),
                            TextSpan(
                              text: '-${summary.maxDiscount}%',
                              style: const TextStyle(
                                color: Color(0xFFFFD735),
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      productsLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FastGoType.text(13, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FloatingLogo extends StatefulWidget {
  const _FloatingLogo({required this.activeListenable});

  final ValueListenable<bool> activeListenable;

  @override
  State<_FloatingLogo> createState() => _FloatingLogoState();
}

class _FloatingLogoState extends State<_FloatingLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOut,
  );
  late final Animation<Offset> _offset = Tween<Offset>(
    begin: Offset.zero,
    end: const Offset(0, -6 / 70),
  ).animate(_curve);

  @override
  void initState() {
    super.initState();
    widget.activeListenable.addListener(_syncAnimation);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _FloatingLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeListenable != widget.activeListenable) {
      oldWidget.activeListenable.removeListener(_syncAnimation);
      widget.activeListenable.addListener(_syncAnimation);
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (!mounted) return;
    final reduce = AppMotion.reduceMotion(context);
    if (reduce) {
      _controller.stop();
      _controller.value = 0;
    } else if (!widget.activeListenable.value) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    widget.activeListenable.removeListener(_syncAnimation);
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const logo = FastGoLogo(height: 70);
    if (AppMotion.reduceMotion(context)) return logo;
    return RepaintBoundary(
      child: ExcludeSemantics(
        child: SlideTransition(position: _offset, child: logo),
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
    final percent = pricing.discountPercent;
    return FastGoPressable(
      semanticLabel: '$name de $store',
      onTap: () {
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
      },
      child: Container(
        width: 164,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: colors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 164,
              height: 114,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FastGoImage(
                    url: product['image_url'] as String?,
                    width: 164,
                    height: 114,
                    borderRadius: BorderRadius.zero,
                    semanticLabel: name,
                  ),
                  if (percent > 0)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: DiscountBadge(percent: percent),
                    ),
                  if (isDirectory)
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xBF221610),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Referencial',
                          style: FastGoType.text(
                            10,
                            weight: FontWeight.w600,
                            color: const Color(0xFFFFFCF9),
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 9, 11, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showStore) ...[
                    Text(
                      store,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FastGoType.text(
                        11.5,
                        weight: FontWeight.w500,
                        color: colors.textSecondary,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FastGoType.text(
                      14.5,
                      weight: FontWeight.w700,
                      color: colors.text,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: FastGoPrice(
                          current: pricing.effectivePrice,
                          previous: pricing.hasOffer ? pricing.basePrice : null,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: colors.accent.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 14,
                          color: colors.accentText,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

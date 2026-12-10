import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../core/product_pricing.dart';
import '../services/store_service.dart';
import '../widgets/cart_feedback.dart';
import '../widgets/cart_summary_bar.dart';
import '../widgets/discount_badge.dart';
import '../widgets/fastgo_ui.dart';
import '../widgets/product_detail_sheet.dart';

/// "Ofertas de hoy": category tabs, the biggest discount as a featured
/// card and the rest in a two-column grid.
class OffersScreen extends StatefulWidget {
  final bool? showBackButton;

  const OffersScreen({super.key, this.showBackButton});

  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  List<Map<String, dynamic>> _offers = [];
  List<String> _filters = ['Todo'];
  int _selected = 0;
  bool _loading = true;
  bool _failed = false;
  bool _directoryMode = false;
  List<Map<String, dynamic>> _visibleOffers = const [];
  Map<String, dynamic>? _featuredOffer;
  List<Map<String, dynamic>> _restOffers = const [];

  void _recomputeDerived() {
    final filter = _filters[_selected];
    final visible = filter == 'Todo'
        ? _offers
        : _offers
              .where(
                (o) => (o['category_name'] as String? ?? 'Varios') == filter,
              )
              .toList(growable: false);
    Map<String, dynamic>? featured;
    int featuredPercent = -1;
    for (final o in visible) {
      final pct = ProductPricing.fromProduct(o).discountPercent;
      if (featured == null || pct > featuredPercent) {
        featured = o;
        featuredPercent = pct;
      }
    }
    _visibleOffers = visible;
    _featuredOffer = featured;
    _restOffers = visible
        .where((o) => !identical(o, featured))
        .toList(growable: false);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() {
      _loading = _offers.isEmpty;
      _failed = false;
    });
    try {
      final results = await Future.wait([
        StoreService.getOffers(forceRefresh: forceRefresh),
        StoreService.getPopularStores(forceRefresh: forceRefresh),
      ]);
      final offers = results[0];
      final stores = results[1];
      final categories =
          offers
              .map((o) => o['category_name'] as String? ?? 'Varios')
              .toSet()
              .toList()
            ..sort();
      if (!mounted) return;
      final current = _filters[_selected];
      final filters = ['Todo', ...categories];
      setState(() {
        _offers = offers;
        _directoryMode =
            stores.isNotEmpty &&
            stores.every((s) => s['directory_only'] == true);
        _filters = filters;
        _selected = filters.contains(current) ? filters.indexOf(current) : 0;
        _loading = false;
        _recomputeDerived();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = _offers.isEmpty;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final padding = FastGoUi.pagePadding(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final cardMainAxisExtent = 296.0 * textScale.clamp(1.0, 1.35);
    final filter = _filters[_selected];
    final visible = _visibleOffers;
    final featured = _featuredOffer;
    final rest = _restOffers;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => _load(forceRefresh: true),
          color: colors.accent,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (widget.showBackButton ?? Navigator.canPop(context))
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      padding.left - 4,
                      4,
                      padding.right,
                      0,
                    ),
                    child: const Align(
                      alignment: Alignment.centerLeft,
                      child: FastGoBackButton(),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    padding.left,
                    2,
                    padding.right,
                    14,
                  ),
                  child: FastGoPageTitle(
                    _directoryMode ? 'Ofertas de prueba' : 'Ofertas de hoy',
                    highlight: _directoryMode ? 'prueba' : 'hoy',
                  ),
                ),
              ),
              if (_filters.length > 1)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      padding.left,
                      0,
                      padding.right,
                      16,
                    ),
                    child: FastGoTabs(
                      labels: _filters,
                      selected: _selected,
                      onChanged: (i) {
                        if (_selected == i) return;
                        setState(() {
                          _selected = i;
                          _recomputeDerived();
                        });
                      },
                    ),
                  ),
                ),
              if (_loading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: FastGoLoading(),
                    ),
                  ),
                )
              else if (_failed)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: FastGoEmptyState(
                    icon: Icons.error_outline,
                    title: 'No cargaron las ofertas',
                    message: 'Revisa tu conexión e inténtalo otra vez.',
                    onRetry: _load,
                  ),
                )
              else if (visible.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: FastGoEmptyState(
                    icon: Icons.local_offer_outlined,
                    title: 'Hoy no hay ofertas aquí',
                    message:
                        'Vuelve más tarde: las tiendas publican descuentos cada día.',
                  ),
                )
              else ...[
                if (featured != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        padding.left,
                        0,
                        padding.right,
                        14,
                      ),
                      child: FastGoRise(
                        key: ValueKey('featured_$filter'),
                        child: _FeaturedOffer(offer: featured),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    padding.left,
                    0,
                    padding.right,
                    132,
                  ),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      mainAxisExtent: cardMainAxisExtent,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, i) => _OfferCard(offer: rest[i]),
                      childCount: rest.length,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: (widget.showBackButton ?? Navigator.canPop(context))
          ? const CartSummaryBar()
          : null,
    );
  }
}

/// Biggest discount of the list: deep espresso editorial spotlight card with
/// FastGo's signature cut corners, bold gold discount lockup, untruncated
/// pricing, and a full-height framed product stage.
class _FeaturedOffer extends StatelessWidget {
  final Map<String, dynamic> offer;

  const _FeaturedOffer({required this.offer});

  @override
  Widget build(BuildContext context) {
    final name = offer['name'] as String? ?? 'Producto';
    final store = offer['store_name'] as String?;
    final pricing = ProductPricing.fromProduct(offer);
    final percent = pricing.discountPercent;
    final base = pricing.basePrice;
    final offerPrice = pricing.offerPrice;
    final price = pricing.effectivePrice;
    final savings = pricing.savings;
    final image = offer['image_url'] as String?;

    const espresso = Color(0xFF221610);
    const espressoMid = Color(0xFF341D13);
    const terracottaDeep = Color(0xFF5A2410);
    const gold = Color(0xFFFFD735);
    const warmWhite = Color(0xFFFFFCF9);
    const warmSand = Color(0xFFD6C3B5);
    const mutedSand = Color(0xFFA99182);

    return FastGoPressable(
      semanticLabel: 'Ver $name',
      onTap: () => ProductDetailSheet.show(context, offer),
      child: PhysicalShape(
        clipper: const FastGoCornerCut(20),
        clipBehavior: Clip.antiAlias,
        color: espresso,
        elevation: 8,
        shadowColor: const Color(0x3D221610),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              stops: [0.0, 0.58, 1.0],
              colors: [espresso, espressoMid, terracottaDeep],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -28,
                top: -36,
                child: IgnorePointer(
                  child: Container(
                    width: 170,
                    height: 170,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFD3420C).withValues(alpha: 0.22),
                    ),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 12, 18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (percent > 0)
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '−$percent%',
                                  style: FastGoType.shopDisplay(
                                    40,
                                    color: gold,
                                    height: 0.92,
                                    tracking: -0.04,
                                  ),
                                ),
                                if (savings > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: gold.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: gold.withValues(alpha: 0.32),
                                      ),
                                    ),
                                    child: Text(
                                      'Ahorras ${FastGoUi.money(savings)}',
                                      style: FastGoType.text(
                                        11,
                                        weight: FontWeight.w600,
                                        tabular: true,
                                        color: gold,
                                        height: 1.0,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          const SizedBox(height: 10),
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: FastGoType.text(
                              16,
                              weight: FontWeight.w700,
                              color: warmWhite,
                              height: 1.2,
                            ),
                          ),
                          if (store != null && store.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              store,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: FastGoType.text(
                                12.5,
                                weight: FontWeight.w500,
                                color: warmSand,
                                height: 1.2,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                FastGoUi.money(price),
                                style: FastGoType.text(
                                  18,
                                  weight: FontWeight.w700,
                                  tabular: true,
                                  color: warmWhite,
                                  height: 1.05,
                                ),
                              ),
                              if (offerPrice != null)
                                Text(
                                  FastGoUi.money(base),
                                  style: FastGoType.text(
                                    13,
                                    tabular: true,
                                    color: mutedSand,
                                    height: 1.05,
                                    decoration: TextDecoration.lineThrough,
                                    decorationColor: mutedSand,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
                    child: SizedBox(
                      width: 126,
                      height: 146,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: const Color(0xFF3B241A),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (image != null && image.trim().isNotEmpty)
                              FastGoImage(
                                url: image,
                                width: 126,
                                height: 146,
                                borderRadius: BorderRadius.zero,
                                semanticLabel: name,
                              )
                            else
                              const Center(
                                child: Opacity(
                                  opacity: 0.6,
                                  child: FastGoLogo(height: 30),
                                ),
                              ),
                            Positioned(
                              right: 8,
                              bottom: 8,
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: const BoxDecoration(
                                  color: gold,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 16,
                                  color: espresso,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfferCard extends StatefulWidget {
  final Map<String, dynamic> offer;

  const _OfferCard({required this.offer});

  @override
  State<_OfferCard> createState() => _OfferCardState();
}

class _OfferCardState extends State<_OfferCard> {
  bool _isAdding = false;

  Future<void> _addToCart() async {
    final o = widget.offer;
    final storeId = o['store_id'] as String?;
    final branchId = o['branch_id'] as String?;
    final id = o['id'] as String?;
    final bciId = o['branch_catalog_item_id'] as String?;

    if (storeId == null || branchId == null || id == null || bciId == null) {
      ProductDetailSheet.show(context, o);
      return;
    }

    setState(() => _isAdding = true);
    try {
      await addProductToCartWithFeedback(
        context,
        storeId: storeId,
        branchId: branchId,
        catalogItemId: id,
        branchCatalogItemId: bciId,
        productName: (o['name'] as String?) ?? 'Producto',
        variantId: (o['variant'] as Map?)?['id'] as String?,
        qty: 1,
      );
    } finally {
      if (mounted) setState(() => _isAdding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final o = widget.offer;
    final name = o['name'] as String? ?? 'Producto';
    final store = o['store_name'] as String?;
    final pricing = ProductPricing.fromProduct(o);
    final percent = pricing.discountPercent;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: colors.lineStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Image absorbs the card's spare height instead of an empty gap.
          Expanded(
            child: FastGoPressable(
              semanticLabel: 'Ver $name',
              onTap: () => ProductDetailSheet.show(context, o),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        FastGoImage(
                          url: o['image_url'] as String?,
                          width: double.infinity,
                          height: double.infinity,
                          borderRadius: BorderRadius.zero,
                          semanticLabel: name,
                        ),
                        if (percent > 0)
                          Positioned(
                            top: 10,
                            left: 10,
                            child: DiscountBadge(percent: percent),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (store != null && store.isNotEmpty)
                          Text(
                            store,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: FastGoType.text(
                              12,
                              weight: FontWeight.w500,
                              color: colors.textSecondary,
                            ),
                          ),
                        const SizedBox(height: 2),
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: FastGoType.text(
                            14,
                            weight: FontWeight.w600,
                            color: colors.text,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 4),
                        FastGoPrice(
                          current: pricing.effectivePrice,
                          previous: pricing.hasOffer ? pricing.basePrice : null,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: FastGoOutlineButton(
              label: 'Agregar',
              expand: true,
              loading: _isAdding,
              onPressed: _addToCart,
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../core/product_pricing.dart';
import '../providers/cart_provider.dart';
import '../providers/favorites_provider.dart';
import '../services/store_service.dart';
import '../widgets/cart_feedback.dart';
import '../widgets/cart_summary_bar.dart';
import '../widgets/fastgo_ui.dart';
import '../widgets/product_detail_sheet.dart';

/// Store page: cover photo, logo and name, info chips, the store's product
/// categories as text tabs and its catalog. The cart bar appears at the
/// bottom as soon as this store has something in the cart.
class StoreCatalogScreen extends StatefulWidget {
  final String storeId;
  final String branchId;
  final String storeName;
  final String? categoryId;
  final String? categoryName;

  /// Full store record (image, logo, rating, category…) when the caller
  /// has it. Only used to dress the header.
  final Map<String, dynamic>? store;

  const StoreCatalogScreen({
    super.key,
    required this.storeId,
    required this.branchId,
    required this.storeName,
    this.categoryId,
    this.categoryName,
    this.store,
  });

  @override
  State<StoreCatalogScreen> createState() => _StoreCatalogScreenState();
}

class _StoreCatalogScreenState extends State<StoreCatalogScreen> {
  final Map<String, List<Map<String, dynamic>>> _itemsByTab = {};
  final Map<String, bool> _addingIds = {};
  List<Map<String, dynamic>> _branches = [];
  late String _branchId;
  List<Map<String, dynamic>> _categories = [];
  String? _categoryId;
  bool _loading = true;
  bool _failed = false;
  int _request = 0;

  String get _tabKey => '${_branchId}_${_categoryId ?? '_all'}';

  @override
  void initState() {
    super.initState();
    _branchId = widget.branchId;
    _categoryId = widget.categoryId;
    if (_branchId.isNotEmpty) {
      context.read<CartProvider>().setStoreBranch(widget.storeId, _branchId);
      _loadItems();
    }
    _loadBranches();
    _loadCategories();
  }

  Future<void> _loadBranches({bool forceRefresh = false}) async {
    try {
      final branches = await StoreService.getBranches(
        widget.storeId,
        forceRefresh: forceRefresh,
      );
      final active = branches
          .where((b) => b['id'] != null && b['accepts_orders'] != false)
          .toList();
      if (!mounted) return;
      if (active.isEmpty) {
        if (_branchId.isEmpty) {
          setState(() => _loading = false);
        }
        return;
      }
      final hasCurrent =
          _branchId.isNotEmpty && active.any((b) => '${b['id']}' == _branchId);
      setState(() {
        _branches = active;
        if (!hasCurrent) {
          _branchId = '${active.first['id']}';
        }
      });
      if (!hasCurrent) {
        final cart = context.read<CartProvider>();
        cart.setStoreBranch(widget.storeId, _branchId);
        unawaited(cart.loadCart());
        _loadItems(force: true);
      }
    } catch (_) {
      // If branches fail and no branchId was supplied, stop loading spinner.
      if (mounted && _branchId.isEmpty) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  void _selectBranch(String branchId) {
    if (branchId == _branchId) return;
    setState(() {
      _branchId = branchId;
      _loading = !_itemsByTab.containsKey(_tabKey);
      _failed = false;
    });
    final cart = context.read<CartProvider>();
    cart.setStoreBranch(widget.storeId, _branchId);
    unawaited(cart.loadCart());
    _loadItems();
  }

  Future<void> _loadCategories({bool forceRefresh = false}) async {
    try {
      final categories = await StoreService.getStoreProductCategories(
        widget.storeId,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _categories = categories
            .where((c) => c['id'] != null && '${c['name'] ?? ''}'.isNotEmpty)
            .toList();
      });
    } catch (_) {
      // Without categories the page still works with "Todo".
    }
  }

  Future<void> _loadItems({bool force = false}) async {
    if (_branchId.isEmpty) return;
    final key = _tabKey;
    final request = ++_request;
    if (!force && _itemsByTab.containsKey(key)) {
      setState(() {
        _loading = false;
        _failed = false;
      });
      return;
    }
    setState(() {
      _loading = !_itemsByTab.containsKey(key);
      _failed = false;
    });
    try {
      final items = await StoreService.getCatalogItems(
        widget.storeId,
        _branchId,
        categoryId: _categoryId,
        forceRefresh: force,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _itemsByTab[key] = items
            .map(
              (item) => {
                ...item,
                'store_id': widget.storeId,
                'branch_id': _branchId,
                'store_name': widget.storeName,
              },
            )
            .toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _failed = !_itemsByTab.containsKey(key);
      });
    }
  }

  Future<void> _refresh() async {
    await Future.wait([
      _loadBranches(forceRefresh: true),
      _loadCategories(forceRefresh: true),
      _loadItems(force: true),
    ]);
  }

  void _selectTab(int index) {
    final id = index == 0 ? null : _categories[index - 1]['id']?.toString();
    if (id == _categoryId) return;
    setState(() => _categoryId = id);
    _loadItems();
  }

  Future<void> _quickAdd(Map<String, dynamic> item) async {
    final id = item['id'] as String?;
    final bciId = item['branch_catalog_item_id'] as String?;
    if (id == null || bciId == null || _addingIds[id] == true) return;

    setState(() => _addingIds[id] = true);
    try {
      await addProductToCartWithFeedback(
        context,
        storeId: widget.storeId,
        branchId: _branchId,
        catalogItemId: id,
        branchCatalogItemId: bciId,
        productName: (item['name'] as String?) ?? 'Producto',
        variantId: (item['variant'] as Map?)?['id'] as String?,
        qty: 1,
      );
    } finally {
      if (mounted) setState(() => _addingIds[id] = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _itemsByTab[_tabKey];
    final tabs = ['Todo', ..._categories.map((c) => '${c['name']}')];
    final selectedTab = _categoryId == null
        ? 0
        : 1 + _categories.indexWhere((c) => '${c['id']}' == _categoryId);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: FastGoColors.of(context).accent,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: _StoreHeader(
                storeId: widget.storeId,
                name: widget.storeName,
                store: widget.store,
                fallbackCategory: widget.categoryName,
              ),
            ),
            if (_branches.length > 1)
              SliverToBoxAdapter(
                child: _BranchSelector(
                  branches: _branches,
                  selectedId: _branchId,
                  onSelected: _selectBranch,
                ),
              ),
            if (tabs.length > 1)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    FastGoUi.pagePadding(context).left,
                    12,
                    FastGoUi.pagePadding(context).right,
                    0,
                  ),
                  child: FastGoTabs(
                    labels: tabs,
                    selected: selectedTab < 0 ? 0 : selectedTab,
                    onChanged: _selectTab,
                  ),
                ),
              ),
            if (_loading && items == null)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: EdgeInsets.only(top: 48),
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
                  title: 'No cargó el menú',
                  message: 'Revisa tu conexión e inténtalo otra vez.',
                  onRetry: () => _loadItems(force: true),
                ),
              )
            else if (items == null || items.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: FastGoEmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: 'Nada por aquí todavía',
                  message: 'Esta sección no tiene productos disponibles ahora.',
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  FastGoUi.pagePadding(context).left,
                  0,
                  FastGoUi.pagePadding(context).right,
                  24,
                ),
                sliver: SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final item = items[i];
                    final id = item['id'] as String?;
                    return _MenuRow(
                      key: ValueKey('${_tabKey}_${id ?? i}'),
                      item: item,
                      adding: id != null && _addingIds[id] == true,
                      onOpen: () => ProductDetailSheet.show(context, item),
                      onAdd: () => _quickAdd(item),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: CartSummaryBar(
        storeId: widget.storeId,
        branchId: _branchId.isEmpty ? null : _branchId,
      ),
    );
  }
}

/// Cover photo with floating back and save controls, then the logo tile
/// overlapping its bottom edge next to the store name, then the info chips.
class _StoreHeader extends StatelessWidget {
  final String storeId;
  final String name;
  final Map<String, dynamic>? store;
  final String? fallbackCategory;

  const _StoreHeader({
    required this.storeId,
    required this.name,
    required this.store,
    required this.fallbackCategory,
  });

  String? _string(String key) {
    final value = store?[key];
    if (value == null) return null;
    final text = '$value'.trim();
    return text.isEmpty ? null : text;
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final padding = FastGoUi.pagePadding(context);
    final top = MediaQuery.paddingOf(context).top;
    final category = store?['category'];
    final categoryName =
        (category is Map ? category['name'] as String? : null) ??
        _string('category_name') ??
        fallbackCategory;
    final categoryCode = category is Map ? category['code'] as String? : null;
    final cover =
        _string('cover_image_url') ??
        _string('banner_url') ??
        _string('cover_url') ??
        _string('image_url');
    final logo = _string('logo_url');
    final coverAsset = FastGoUi.categoryCover(
      categoryCode ?? categoryName ?? name,
    );
    final description = _string('description') ?? categoryName;
    final rating = store?['avg_rating'] is num
        ? (store!['avg_rating'] as num).toDouble()
        : null;
    final prep = (store?['prep_time_min'] as num?)?.toInt();
    final deliveryTime =
        _string('delivery_time') ??
        (prep != null && prep > 0 ? '$prep–${prep + 10}' : null);
    final hasFreeDelivery =
        store?['free_delivery'] == true ||
        (store?['delivery_fee'] is num &&
            (store!['delivery_fee'] as num) == 0);
    final isOpen = store?['is_open'];
    final coverHeight = 190 + top;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            SizedBox(
              height: coverHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Color(0x29000000)),
                  if (cover != null)
                    FastGoImage(
                      url: cover,
                      width: double.infinity,
                      height: coverHeight,
                      borderRadius: BorderRadius.zero,
                      fallbackAsset: coverAsset,
                      semanticLabel: name,
                    )
                  else if (coverAsset != null)
                    Image.asset(
                      coverAsset,
                      cacheWidth:
                          (MediaQuery.sizeOf(context).width *
                                  MediaQuery.devicePixelRatioOf(context))
                              .round()
                              .clamp(1, 1200),
                      fit: BoxFit.cover,
                    )
                  else
                    const CustomPaint(painter: _RingsPainter()),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x59221610),
                          Color(0x00221610),
                          Color(0x00221610),
                          Color(0x8C221610),
                        ],
                        stops: [0, .35, .6, 1],
                      ),
                    ),
                  ),
                  Positioned(
                    top: top + 4,
                    left: padding.left - 4,
                    child: const FastGoBackButton(floating: true),
                  ),
                  Positioned(
                    top: top + 4,
                    right: padding.right - 4,
                    child: Consumer<FavoritesProvider>(
                      builder: (context, favorites, _) {
                        final saved = favorites.isFavorite(storeId);
                        return FastGoGlassButton(
                          label: saved ? 'Guardada' : 'Guardar',
                          active: saved,
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final now = await favorites.toggle(storeId);
                            if (now == saved) {
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'No pudimos guardar la tienda. Intenta de nuevo.',
                                  ),
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                padding.left,
                coverHeight + 12,
                padding.right,
                0,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    clipBehavior: Clip.antiAlias,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.accent,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: colors.surface, width: 3),
                    ),
                    child: logo != null
                        ? FastGoImage(
                            url: logo,
                            width: 58,
                            height: 58,
                            borderRadius: BorderRadius.circular(15),
                            semanticLabel: 'Logo de $name',
                          )
                        : Text(
                            FastGoUi.initials(name),
                            style: FastGoType.shopDisplay(
                              22,
                              color: colors.onAccent,
                            ),
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: FastGoType.shopDisplay(
                              28,
                              color: colors.text,
                              height: 1,
                            ),
                          ),
                          if (description != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: FastGoType.text(
                                13,
                                color: FastGoColors.of(context).textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (isOpen == false ||
            deliveryTime != null ||
            (rating != null && rating > 0) ||
            hasFreeDelivery)
          Padding(
            padding: EdgeInsets.fromLTRB(padding.left, 14, padding.right, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (isOpen == false)
                  const FastGoChip(label: 'Cerrada ahora', highlight: true),
                if (deliveryTime != null)
                  FastGoChip(strong: deliveryTime, label: 'min'),
                if (rating != null && rating > 0)
                  FastGoChip(
                    strong: rating.toStringAsFixed(1),
                    label: 'puntuación',
                  ),
                if (hasFreeDelivery)
                  const FastGoChip(label: 'Envío gratis', highlight: true),
              ],
            ),
          ),
      ],
    );
  }
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.drawCircle(
      center,
      230,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0x14FFFFFF),
    );
    canvas.drawCircle(
      center,
      160,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0x1AFFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// One menu line: text on the left ("Lo más pedido", name, two lines of
/// description, price and "Agregar"), photo on the right when there is
/// one. Tapping anywhere but "Agregar" opens the product sheet.
class _MenuRow extends StatelessWidget {
  final Map<String, dynamic> item;
  final bool adding;
  final VoidCallback onOpen;
  final VoidCallback onAdd;

  const _MenuRow({
    super.key,
    required this.item,
    required this.adding,
    required this.onOpen,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final name = item['name'] as String? ?? 'Producto';
    final description = (item['description'] as String?)?.trim();
    final variantName = (item['variant'] as Map?)?['name'] as String?;
    final imageUrl = item['image_url'] as String?;
    final pricing = ProductPricing.fromProduct(item);
    final hasOffer = pricing.hasOffer;
    final canAdd = item['branch_catalog_item_id'] != null;
    final featured = item['is_featured'] == true || item['is_popular'] == true;
    final hasPhoto = imageUrl != null && imageUrl.trim().isNotEmpty;

    return FastGoPressable(
      onTap: onOpen,
      semanticLabel: 'Ver $name',
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: FastGoColors.of(context).lineStrong),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (featured || hasOffer) ...[
                    Text(
                      hasOffer ? 'En oferta' : 'Lo más pedido',
                      style: FastGoType.text(
                        12,
                        weight: FontWeight.w700,
                        color: colors.accentText,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    name,
                    style: FastGoType.text(
                      16,
                      weight: FontWeight.w600,
                      color: colors.text,
                      height: 1.25,
                    ),
                  ),
                  if (variantName != null && variantName.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      variantName,
                      style: FastGoType.text(13, color: colors.textTertiary),
                    ),
                  ],
                  if (description != null && description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: FastGoType.text(
                        13,
                        height: 1.45,
                        color: FastGoColors.of(context).textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.end,
                          children: [
                            Text(
                              FastGoUi.money(pricing.effectivePrice),
                              style: FastGoType.text(
                                16,
                                weight: FontWeight.w700,
                                tabular: true,
                                color: hasOffer
                                    ? colors.accentText
                                    : colors.text,
                              ),
                            ),
                            if (hasOffer)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 1),
                                child: Text(
                                  FastGoUi.money(pricing.basePrice),
                                  style: FastGoType.text(
                                    12,
                                    tabular: true,
                                    color: FastGoColors.of(
                                      context,
                                    ).textSecondary,
                                    decoration: TextDecoration.lineThrough,
                                    decorationColor: FastGoColors.of(
                                      context,
                                    ).textSecondary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      canAdd
                          ? FastGoOutlineButton(
                              label: 'Agregar',
                              loading: adding,
                              onPressed: onAdd,
                            )
                          : Text(
                              'No disponible',
                              style: FastGoType.text(
                                13,
                                color: colors.textTertiary,
                              ),
                            ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            if (hasPhoto)
              FastGoImage(
                url: imageUrl,
                width: 96,
                height: 96,
                borderRadius: BorderRadius.circular(16),
                fallbackAsset: FastGoUi.categoryCover(name),
                semanticLabel: name,
              )
            else if (FastGoUi.categoryCover(name) != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  width: 96,
                  height: 96,
                  child: Image.asset(
                    FastGoUi.categoryCover(name)!,
                    cacheHeight: (96 * MediaQuery.devicePixelRatioOf(context))
                        .round()
                        .clamp(1, 512),
                    fit: BoxFit.cover,
                  ),
                ),
              )
            else
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: const Color(0x38000000),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Center(
                  child: Opacity(opacity: 0.5, child: FastGoLogo(height: 28)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BranchSelector extends StatelessWidget {
  final List<Map<String, dynamic>> branches;
  final String selectedId;
  final ValueChanged<String> onSelected;

  const _BranchSelector({
    required this.branches,
    required this.selectedId,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final pad = FastGoUi.pagePadding(context);
    final current = branches.firstWhere(
      (b) => '${b['id']}' == selectedId,
      orElse: () => branches.first,
    );
    final addr = current['addresses'];
    final addressLine = addr is Map
        ? [
            (addr['address_line1'] as String?)?.trim(),
            (addr['district'] as String?)?.trim(),
          ].where((s) => s != null && s.isNotEmpty).join(' · ')
        : '';

    return Padding(
      padding: EdgeInsets.fromLTRB(pad.left, 14, pad.right, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.store_mall_directory_rounded, size: 16, color: colors.accentText),
              const SizedBox(width: 6),
              Text(
                'Sucursales (${branches.length})',
                style: FastGoType.text(
                  13,
                  weight: FontWeight.w700,
                  color: colors.text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < branches.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Builder(
                    builder: (context) {
                      final branch = branches[i];
                      final id = '${branch['id']}';
                      final name = (branch['name'] as String?)?.trim() ?? 'Sucursal';
                      final active = id == selectedId;
                      return FastGoPressable(
                        semanticLabel: 'Sucursal $name',
                        onTap: () => onSelected(id),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: active ? colors.accent : colors.surface,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: Border.all(
                              color: active ? colors.accent : colors.lineStrong,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.location_on_rounded,
                                size: 15,
                                color: active ? colors.onAccent : colors.accentText,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                name,
                                style: FastGoType.text(
                                  13,
                                  weight: FontWeight.w600,
                                  color: active ? colors.onAccent : colors.text,
                                  height: 1.0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          if (addressLine.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              addressLine,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: FastGoType.text(
                12,
                color: colors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../services/store_service.dart';
import '../widgets/fastgo_ui.dart';
import '../widgets/store_visuals.dart';
import 'store_categories_screen.dart';

/// Stores of one category ("Restaurantes", "Farmacias"…) as photo cards.
class StoresListScreen extends StatefulWidget {
  final String? categoryCode;
  final String categoryName;

  const StoresListScreen({
    super.key,
    this.categoryCode,
    required this.categoryName,
  });

  @override
  State<StoresListScreen> createState() => _StoresListScreenState();
}

class _StoresListScreenState extends State<StoresListScreen> {
  static const List<String> _preferredFilters = [
    'Cuidado',
    'Vitaminas',
    'Dolor',
  ];

  List<Map<String, dynamic>> _stores = [];
  bool _loading = true;
  bool _failed = false;
  String _filter = 'Todo';
  Map<String, List<String>> _productGroups = {};
  List<String> _filters = const ['Todo'];
  List<Map<String, dynamic>> _visibleStores = const [];

  String _category(Map<String, dynamic> store) {
    final category = store['category'];
    return (category is Map ? category['name'] : store['category_name'])
            ?.toString() ??
        'Otros';
  }

  List<String> _groups(Map<String, dynamic> store) =>
      _productGroups['${store['id']}'] ??
      (store['preview_products'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((p) => p['category_name']?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .toSet()
          .toList();

  void _recomputeDerived() {
    final categoryView = widget.categoryCode != null;
    final storeGroups = <Map<String, dynamic>, List<String>>{};
    final availableFilters = <String>{};

    for (final store in _stores) {
      if (categoryView) {
        final groups = _groups(store);
        storeGroups[store] = groups;
        availableFilters.addAll(groups);
      } else {
        availableFilters.add(_category(store));
      }
    }

    _filters = [
      'Todo',
      if (categoryView) ..._preferredFilters.where(availableFilters.remove),
      ...availableFilters,
    ];

    if (_filter == 'Todo') {
      _visibleStores = _stores;
    } else {
      _visibleStores = _stores
          .where(
            (s) => categoryView
                ? (storeGroups[s]?.contains(_filter) ?? false)
                : _category(s) == _filter,
          )
          .toList(growable: false);
    }
  }

  String _groupLabel(String name) {
    if (!widget.categoryName.toLowerCase().contains('farma')) return name;
    final key = name.toLowerCase();
    if (key.contains('cuidado') ||
        key.contains('higiene') ||
        key.contains('dermo')) {
      return 'Cuidado';
    }
    if (key.contains('vitamina')) return 'Vitaminas';
    if (key.contains('analg')) return 'Dolor';
    return name;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() {
      _loading = _stores.isEmpty;
      _failed = false;
    });
    try {
      final stores = await StoreService.getPopularStores(
        category: widget.categoryCode,
        forceRefresh: forceRefresh,
      );
      final groups = <String, List<String>>{};
      if (widget.categoryCode != null) {
        final fallbackStores = <Map<String, dynamic>>[];
        for (final store in stores) {
          if (store['directory_only'] == true || store['id'] == null) continue;
          final id = '${store['id']}';
          final embedded = store['product_categories'];
          if (embedded is List) {
            groups[id] = embedded
                .map((c) => (c is Map ? c['name'] : c)?.toString() ?? '')
                .where((name) => name.isNotEmpty)
                .map(_groupLabel)
                .toSet()
                .toList();
          } else {
            fallbackStores.add(store);
          }
        }
        if (fallbackStores.isNotEmpty) {
          await Future.wait(
            fallbackStores.map((store) async {
              final id = '${store['id']}';
              try {
                final categories =
                    await StoreService.getStoreProductCategories(
                      id,
                      forceRefresh: forceRefresh,
                    );
                groups[id] = categories
                    .map((c) => c['name']?.toString() ?? '')
                    .where((name) => name.isNotEmpty)
                    .map(_groupLabel)
                    .toSet()
                    .toList();
              } catch (_) {
                // A catalog category failure must not hide an available store.
              }
            }),
          );
        }
      }
      if (!mounted) return;
      setState(() {
        _stores = stores;
        _productGroups = groups;
        _filter = 'Todo';
        _loading = false;
        _recomputeDerived();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = _stores.isEmpty;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final padding = FastGoUi.pagePadding(context);
    final filters = _filters;
    final visible = _visibleStores;
    final count = visible.length;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => _load(forceRefresh: true),
          color: colors.accent,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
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
                    4,
                    padding.right,
                    18,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.categoryName,
                                  style: FastGoType.shopDisplay(
                                    30,
                                    color: colors.text,
                                    height: 1.08,
                                  ),
                                ),
                                if (!_loading && !_failed) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    count == 1 ? '1 tienda' : '$count tiendas',
                                    style: FastGoType.text(
                                      14,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          _CategoryEmblem(
                            icon: _categoryIcon(widget.categoryName),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (!_loading && !_failed && filters.length > 1)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(horizontal: padding.left),
                      child: Row(
                        children: [
                          for (final filter in filters)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                showCheckmark: false,
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 4,
                                ),
                                avatar: filter == 'Todo'
                                    ? null
                                    : Icon(
                                        _categoryIcon(filter),
                                        size: 17,
                                        color: _filter == filter
                                            ? colors.accentText
                                            : colors.text,
                                      ),
                                label: Text(filter),
                                selected: _filter == filter,
                                selectedColor: const Color(0xFFFFDDC3),
                                backgroundColor: colors.background,
                                side: BorderSide(
                                  color: _filter == filter
                                      ? Colors.transparent
                                      : colors.line,
                                ),
                                labelStyle: FastGoType.text(
                                  13,
                                  weight: FontWeight.w600,
                                  color: _filter == filter
                                      ? colors.accentText
                                      : colors.text,
                                ),
                                shape: const StadiumBorder(),
                                onSelected: (_) {
                                  if (_filter == filter) return;
                                  setState(() {
                                    _filter = filter;
                                    _recomputeDerived();
                                  });
                                },
                              ),
                            ),
                        ],
                      ),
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
                    title: 'No cargaron las tiendas',
                    message: 'Revisa tu conexión e inténtalo otra vez.',
                    onRetry: _load,
                  ),
                )
              else if (visible.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: FastGoEmptyState(
                    icon: Icons.storefront_outlined,
                    title: 'Aún no hay tiendas aquí',
                    message: 'Pronto sumaremos locales en esta categoría.',
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    padding.left,
                    0,
                    padding.right,
                    32 + MediaQuery.paddingOf(context).bottom,
                  ),
                  sliver: SliverList.separated(
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 16),
                    itemBuilder: (context, i) => StoreCard(
                      store: visible[i],
                      categoryHint:
                          widget.categoryCode ?? widget.categoryName,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

IconData _categoryIcon(String name) {
  final key = name.toLowerCase();
  if (key == 'cuidado') return Icons.healing_outlined;
  if (key == 'vitaminas') return Icons.medication_liquid_outlined;
  if (key == 'dolor') return Icons.medication_outlined;
  if (key.contains('farma') ||
      key.contains('botica') ||
      key.contains('higiene')) {
    return Icons.medical_services_outlined;
  }
  if (key.contains('café') || key.contains('cafe') || key.contains('panader')) {
    return Icons.coffee_outlined;
  }
  if (key.contains('restaur') ||
      key.contains('comida') ||
      key.contains('food') ||
      key.contains('pollo')) {
    return Icons.restaurant_rounded;
  }
  if (key.contains('ferret') || key.contains('herramienta')) {
    return Icons.handyman_outlined;
  }
  if (key.contains('tienda') || key.contains('abarrote')) {
    return Icons.storefront_outlined;
  }
  return Icons.shopping_bag_outlined;
}

class _CategoryEmblem extends StatelessWidget {
  const _CategoryEmblem({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return SizedBox(
      width: 76,
      height: 76,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 0,
            top: 8,
            child: Container(
              width: 72,
              height: 64,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(40),
                  topRight: Radius.circular(46),
                  bottomRight: Radius.circular(30),
                  bottomLeft: Radius.circular(24),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [
                    const Color(0xFFFFDEC7),
                    colors.background.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Icon(icon, color: colors.accentText, size: 36),
          for (final ray in [
            (55.0, 0.0, .18),
            (66.0, 7.0, .8),
            (70.0, 20.0, 1.4),
          ])
            Positioned(
              left: ray.$1,
              top: ray.$2,
              child: Transform.rotate(
                angle: ray.$3,
                child: Container(
                  width: 2,
                  height: 9,
                  decoration: BoxDecoration(
                    color: colors.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class StoreCard extends StatelessWidget {
  final Map<String, dynamic> store;
  final String categoryHint;
  final bool compact;

  const StoreCard({
    super.key,
    required this.store,
    required this.categoryHint,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final name = store['name'] as String? ?? 'Tienda';
    final category = store['category'];
    final categoryName =
        (category is Map ? category['name'] as String? : null) ??
        store['category_name'] as String?;
    final image =
        (store['cover_image_url'] ??
                store['banner_url'] ??
                store['image_url'] ??
                store['logo_url'])
            as String?;
    final rating = store['avg_rating'] is num
        ? (store['avg_rating'] as num).toDouble()
        : null;
    final rawDeliveryTime = (store['delivery_time'] as String?)?.trim();
    final prep = (store['prep_time_min'] as num?)?.toInt();
    final deliveryTime = (rawDeliveryTime != null && rawDeliveryTime.isNotEmpty)
        ? rawDeliveryTime
        : (prep != null && prep > 0 ? '$prep–${prep + 10} min' : null);
    final closed = store['is_open'] == false;
    final directory = store['directory_only'] == true;
    final fallback = localStoreCover(store, categoryHint);
    final products = (store['preview_products'] as List? ?? const []).length;
    final district = store['district'] as String?;
    final photoHeight = compact ? 108.0 : 112.0;
    final meta = [
      if (directory)
        (district == null || district == 'Rupa-Rupa' ? 'Tingo María' : district)
      else
        ?deliveryTime,
      if (rating != null && rating > 0) '★ ${rating.toStringAsFixed(1)}',
    ].join('  ·  ');

    final card = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(compact ? 20 : 15),
        border: Border.all(color: colors.line),
        boxShadow: [
          BoxShadow(
            color: const Color(
              0xFF7A4322,
            ).withValues(alpha: compact ? .045 : .11),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: photoHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (image != null && image.trim().isNotEmpty)
                  FastGoImage(
                    url: image,
                    width: double.infinity,
                    height: photoHeight,
                    borderRadius: BorderRadius.zero,
                    fallbackAsset: fallback,
                    semanticLabel: name,
                  )
                else if (fallback != null)
                  Image.asset(
                    fallback,
                    cacheWidth:
                        ((compact
                                    ? 256.0
                                    : MediaQuery.sizeOf(context).width) *
                                MediaQuery.devicePixelRatioOf(context))
                            .round()
                            .clamp(1, 1200),
                    fit: BoxFit.cover,
                  )
                else
                  ColoredBox(
                    color: colors.surfaceRaised,
                    child: Icon(
                      Icons.storefront_outlined,
                      size: 42,
                      color: colors.textSecondary,
                    ),
                  ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00221610), Color(0x7A221610)],
                      stops: [.45, 1],
                    ),
                  ),
                ),
                if (closed)
                  const Positioned(
                    top: 10,
                    left: 10,
                    child: FastGoChip(
                      label: 'Cerrada ahora',
                      highlight: true,
                    ),
                  )
                else if (categoryName != null && categoryName.isNotEmpty)
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xBF221610),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _categoryIcon(categoryName),
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            categoryName,
                            style: FastGoType.text(
                              11,
                              weight: FontWeight.w600,
                              color: const Color(0xFFFFFCF9),
                              height: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FastGoType.shopDisplay(
                    compact ? 16 : 18,
                    color: colors.text,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (meta.isNotEmpty)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 14,
                                  color: colors.textSecondary,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    meta,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: FastGoType.text(
                                      12.5,
                                      color: colors.textSecondary,
                                      height: 1.1,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (!compact && directory) ...[
                              const SizedBox(height: 4),
                              Text(
                                products > 0
                                    ? '$products productos · Demo'
                                    : 'Catálogo pendiente',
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
                      )
                    else
                      const Spacer(),
                    const SizedBox(width: 8),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 8 : 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: compact || !directory
                            ? colors.accent
                            : const Color(0xFFFFDDC3),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            compact ? 'Ver' : 'Ver tienda',
                            style: FastGoType.text(
                              12.5,
                              weight: FontWeight.w700,
                              color: compact || !directory
                                  ? Colors.white
                                  : colors.accentText,
                              height: 1.1,
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: compact || !directory
                                ? Colors.white
                                : colors.accentText,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return FastGoPressable(
      semanticLabel: 'Abrir $name',
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => StoreCategoriesScreen(store: store)),
      ),
      child: closed ? Opacity(opacity: .62, child: card) : card,
    );
  }
}

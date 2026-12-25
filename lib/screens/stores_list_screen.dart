import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../providers/favorites_provider.dart';

import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../services/store_service.dart';
import '../widgets/fastgo_ui.dart';
import '../widgets/store_visuals.dart';
import '../widgets/auth_gate.dart';
import 'store_categories_screen.dart';

/// Browse stores using the same catalog and category filters as the home page.
class StoresListScreen extends StatefulWidget {
  final String? categoryCode;
  final String categoryName;
  final Future<List<Map<String, dynamic>>> Function({
    required String? category,
    required bool forceRefresh,
  })?
  loadStores;

  const StoresListScreen({
    super.key,
    this.categoryCode,
    required this.categoryName,
    this.loadStores,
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
  final _searchController = TextEditingController();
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
    final query = _searchKey(_searchController.text.trim());
    if (query.isNotEmpty) {
      _visibleStores = _visibleStores
          .where((store) {
            return _searchKey(
              [
                store['name'],
                _category(store),
                store['district'],
                ..._groups(store),
              ].whereType<String>().join(' '),
            ).contains(query);
          })
          .toList(growable: false);
    }
  }

  String _searchKey(String value) {
    var key = value.toLowerCase();
    const accents = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
    };
    for (final entry in accents.entries) {
      key = key.replaceAll(entry.key, entry.value);
    }
    return key;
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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() {
      _loading = _stores.isEmpty;
      _failed = false;
    });
    try {
      final stores = await (widget.loadStores ?? StoreService.getPopularStores)(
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
                final categories = await StoreService.getStoreProductCategories(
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
      backgroundColor: colors.surface,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => _load(forceRefresh: true),
          color: colors.accent,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    padding.left,
                    4,
                    padding.right,
                    16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const FastGoBackButton(),
                          const Spacer(),
                          FastGoLogo(height: 23, color: colors.accent),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        widget.categoryName,
                        style: FastGoType.shopDisplay(
                          29,
                          color: colors.text,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Encuentra tu próximo pedido.',
                        style: FastGoType.text(14, color: colors.textSecondary),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: _searchController,
                        textInputAction: TextInputAction.search,
                        onChanged: (_) => setState(_recomputeDerived),
                        style: FastGoType.text(14, color: colors.text),
                        decoration: InputDecoration(
                          hintText: 'Buscar tiendas',
                          hintStyle: FastGoType.text(
                            14,
                            color: colors.textSecondary,
                          ),
                          prefixIcon: Icon(
                            LucideIcons.search,
                            size: 21,
                            color: colors.textSecondary,
                          ),
                          suffixIcon: _searchController.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Limpiar búsqueda',
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(_recomputeDerived);
                                  },
                                  icon: const Icon(LucideIcons.x, size: 19),
                                ),
                          filled: true,
                          fillColor: colors.background,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 14,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: colors.accentText),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!_loading && !_failed && filters.length > 1)
                SliverToBoxAdapter(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: colors.line)),
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(horizontal: padding.left),
                      child: Row(
                        children: [
                          for (final filter in filters)
                            Padding(
                              padding: const EdgeInsets.only(right: 22),
                              child: Semantics(
                                selected: _filter == filter,
                                button: true,
                                child: InkWell(
                                  onTap: () {
                                    if (_filter == filter) return;
                                    setState(() {
                                      _filter = filter;
                                      _recomputeDerived();
                                    });
                                  },
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minHeight: 44,
                                    ),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(
                                          width: 2,
                                          color: _filter == filter
                                              ? colors.accent
                                              : Colors.transparent,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      filter,
                                      style: FastGoType.text(
                                        14,
                                        weight: _filter == filter
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: _filter == filter
                                            ? colors.accentText
                                            : colors.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (!_loading && !_failed)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      padding.left,
                      20,
                      padding.right,
                      2,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _filter == 'Todo' ? 'Comercios' : _filter,
                            style: FastGoType.shopDisplay(
                              18,
                              color: colors.text,
                            ),
                          ),
                        ),
                        Text(
                          count == 1 ? '1 tienda' : '$count tiendas',
                          style: FastGoType.text(
                            12,
                            color: colors.textSecondary,
                            tabular: true,
                          ),
                        ),
                      ],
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
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: FastGoEmptyState(
                    icon: LucideIcons.search,
                    title: _searchController.text.trim().isEmpty
                        ? 'Aún no hay tiendas aquí'
                        : 'No encontramos tiendas',
                    message: _searchController.text.trim().isEmpty
                        ? 'Pronto sumaremos locales en esta categoría.'
                        : 'Prueba con otro nombre o categoría.',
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
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: colors.line),
                    itemBuilder: (context, i) => StoreCard(
                      directoryRow: true,
                      store: visible[i],
                      categoryHint: widget.categoryCode ?? widget.categoryName,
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

class StoreCard extends StatelessWidget {
  final Map<String, dynamic> store;
  final String categoryHint;
  final bool compact;
  final bool directoryRow;

  const StoreCard({
    super.key,
    required this.store,
    required this.categoryHint,
    this.compact = false,
    this.directoryRow = false,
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
    final deliveryTime = rawDeliveryTime != null && rawDeliveryTime.isNotEmpty
        ? rawDeliveryTime
        : null;
    final closed = store['is_open'] == false;
    final directory = store['directory_only'] == true;
    final fallback = localStoreCover(store, categoryHint);
    final products = (store['preview_products'] as List? ?? const []).length;
    final district = store['district'] as String?;
    final photoHeight = compact ? 132.0 : 168.0;
    final meta = [
      if (categoryName != null && categoryName.isNotEmpty) categoryName,
      if (directory)
        (district == null || district == 'Rupa-Rupa' ? 'Tingo María' : district)
      else if (deliveryTime != null)
        deliveryTime
      else if (district != null && district.isNotEmpty)
        district == 'Rupa-Rupa' ? 'Tingo María' : district,
      if (rating != null && rating > 0) '★ ${rating.toStringAsFixed(1)}',
    ].join(' · ');
    final id = store['id']?.toString();
    void open() => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => StoreCategoriesScreen(store: store)),
    );
    if (directoryRow) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: FastGoPressable(
                onTap: open,
                semanticLabel: 'Abrir $name',
                child: Row(
                  children: [
                    FastGoImage(
                      url: image,
                      width: 116,
                      height: 108,
                      borderRadius: BorderRadius.circular(12),
                      fallbackAsset: fallback,
                      semanticLabel: name,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (categoryName != null && categoryName.isNotEmpty)
                            Text(
                              categoryName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: FastGoType.text(
                                12,
                                color: colors.textSecondary,
                              ),
                            ),
                          const SizedBox(height: 3),
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: FastGoType.shopDisplay(
                              17,
                              color: colors.text,
                              height: 1.18,
                            ),
                          ),
                          if (rating != null && rating > 0) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Icon(
                                  LucideIcons.star,
                                  size: 14,
                                  color: colors.accentText,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    rating.toStringAsFixed(1),
                                    style: FastGoType.text(
                                      12,
                                      weight: FontWeight.w600,
                                      color: colors.text,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (deliveryTime != null && !directory) ...[
                            const SizedBox(height: 5),
                            Text(
                              deliveryTime,
                              style: FastGoType.text(
                                12,
                                color: colors.textSecondary,
                              ),
                            ),
                          ] else if (district != null &&
                              district.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(
                              district == 'Rupa-Rupa'
                                  ? 'Tingo María'
                                  : district,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: FastGoType.text(
                                12,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                          if (closed || directory) ...[
                            const SizedBox(height: 5),
                            Text(
                              closed ? 'Cerrada ahora' : 'Catálogo referencial',
                              style: FastGoType.text(
                                11,
                                color: closed
                                    ? colors.cancelled
                                    : colors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            if (!directory && id != null)
              Consumer<FavoritesProvider>(
                builder: (context, favorites, _) {
                  final saved = favorites.isFavorite(id);
                  return IconButton(
                    tooltip: saved ? 'Quitar de guardados' : 'Guardar tienda',
                    onPressed: () async {
                      if (!requireCustomerAuth(
                        context,
                        reason:
                            'Inicia sesión para guardar tus tiendas favoritas.',
                      )) {
                        return;
                      }
                      await favorites.toggle(id);
                    },
                    icon: Icon(
                      LucideIcons.heart,
                      size: 21,
                      color: saved ? colors.accentText : colors.textSecondary,
                    ),
                    selectedIcon: Icon(
                      LucideIcons.heart,
                      size: 21,
                      color: colors.accentText,
                    ),
                    isSelected: saved,
                  );
                },
              )
            else
              IconButton(
                tooltip: 'Ver tienda',
                onPressed: open,
                icon: Icon(
                  LucideIcons.chevronRight,
                  size: 20,
                  color: colors.textSecondary,
                ),
              ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          children: [
            FastGoPressable(
              onTap: open,
              semanticLabel: 'Abrir $name',
              child: FastGoImage(
                url: image,
                width: double.infinity,
                height: photoHeight,
                borderRadius: BorderRadius.circular(14),
                fallbackAsset: fallback,
                semanticLabel: name,
              ),
            ),
            if (closed)
              const Positioned(
                top: 8,
                left: 8,
                child: FastGoChip(label: 'Cerrada ahora', highlight: true),
              ),
            if (!compact && !directory && id != null)
              Positioned(
                top: 6,
                right: 6,
                child: Consumer<FavoritesProvider>(
                  builder: (context, favorites, _) => Material(
                    shape: const CircleBorder(),
                    color: colors.surfaceRaised,
                    child: IconButton(
                      tooltip: favorites.isFavorite(id)
                          ? 'Quitar de guardados'
                          : 'Guardar tienda',
                      onPressed: () async {
                        if (!requireCustomerAuth(
                          context,
                          reason:
                              'Inicia sesión para guardar tus tiendas favoritas.',
                        )) {
                          return;
                        }
                        await favorites.toggle(id);
                      },
                      icon: Icon(
                        LucideIcons.heart,
                        size: 19,
                        color: favorites.isFavorite(id)
                            ? colors.accent
                            : colors.text,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 9),
        FastGoPressable(
          onTap: open,
          semanticLabel: 'Ver $name',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FastGoType.shopDisplay(
                        FastGoType.shopItemSize,
                        color: colors.text,
                        height: 1.2,
                      ),
                    ),
                  ),
                  Icon(
                    LucideIcons.arrowUpRight,
                    color: colors.textSecondary,
                    size: 14,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (meta.isNotEmpty)
                Text(
                  meta,
                  maxLines: compact ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: FastGoType.text(
                    compact ? FastGoType.shopMetaSize : 12,
                    color: colors.textSecondary,
                    height: 1.25,
                  ),
                ),
              if (!compact && directory) ...[
                const SizedBox(height: 5),
                Text(
                  products > 0
                      ? '$products productos · Demo'
                      : 'Catálogo pendiente',
                  style: FastGoType.text(12, color: colors.textSecondary),
                ),
                const SizedBox(height: 6),
                Text(
                  'Ver tienda',
                  style: FastGoType.text(
                    13,
                    weight: FontWeight.w600,
                    color: colors.accentText,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (compact && !directory && id != null)
          Consumer<FavoritesProvider>(
            builder: (context, favorites, _) {
              final saved = favorites.isFavorite(id);
              return Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () async {
                    if (!requireCustomerAuth(
                      context,
                      reason:
                          'Inicia sesión para guardar tus tiendas favoritas.',
                    )) {
                      return;
                    }
                    await favorites.toggle(id);
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: saved
                        ? colors.accentText
                        : colors.textSecondary,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(64, 44),
                    alignment: Alignment.centerLeft,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.heart, size: 14),
                      const SizedBox(width: 5),
                      Text(
                        saved ? 'Guardado' : 'Guardar',
                        style: FastGoType.text(FastGoType.shopMetaSize),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

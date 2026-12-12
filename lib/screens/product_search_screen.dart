import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../controllers/product_search_controller.dart';
import '../core/app_theme.dart';
import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../models/search_product_item.dart';
import '../widgets/cart_summary_bar.dart';
import '../widgets/fastgo_ui.dart';
import '../widgets/product_detail_sheet.dart';
import 'store_categories_screen.dart';

typedef ProductSearchLoader =
    Future<List<Map<String, dynamic>>> Function(String query, {int limit});

/// Searches the available catalog through the local index and API fallback,
/// with starter queries.
class ProductSearchScreen extends StatefulWidget {
  final ProductSearchLoader? searchLoader;

  const ProductSearchScreen({super.key, this.searchLoader});

  @override
  State<ProductSearchScreen> createState() => _ProductSearchScreenState();
}

class _ProductSearchScreenState extends State<ProductSearchScreen> {
  static const _suggestions = ['Tacacho', 'Pollo', 'Café', 'Arroz'];

  final TextEditingController _textController = TextEditingController();
  final FocusNode _focus = FocusNode();
  late final ProductSearchController _searchController;

  @override
  void initState() {
    super.initState();
    final customLoader = widget.searchLoader;
    _searchController = ProductSearchController(
      remoteLoader: customLoader == null
          ? null
          : (
              String query, {
              int limit = ProductSearchController.defaultSearchLimit,
            }) async {
              final raw = await customLoader(query, limit: limit);
              return raw
                  .map(SearchProductItem.fromJson)
                  .toList(growable: false);
            },
      useLocalIndex: true,
    );
    if (customLoader == null) {
      _searchController.initialize();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _textController.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _useSuggestion(String value) {
    _textController.text = value;
    _textController.selection = TextSelection.collapsed(offset: value.length);
    _searchController.submitQuery(value);
  }

  void _onClear() {
    _textController.clear();
    _searchController.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final padding = FastGoUi.pagePadding(context);

    return Scaffold(
      backgroundColor: FastGoColors.of(context).surface,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RepaintBoundary(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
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
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      padding.left,
                      2,
                      padding.right,
                      14,
                    ),
                    child: const FastGoPageTitle('¿Qué buscas hoy?', size: 26),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      padding.left,
                      0,
                      padding.right,
                      18,
                    ),
                    child: _SearchField(
                      controller: _textController,
                      focusNode: _focus,
                      onChanged: _searchController.onQueryChanged,
                      onSubmitted: _searchController.submitQuery,
                      onClear: _onClear,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ValueListenableBuilder<ProductSearchState>(
                valueListenable: _searchController,
                builder: (context, state, _) {
                  final colors = FastGoColors.of(context);
                  if (state.isIdle) {
                    return _Suggestions(
                      items: _suggestions,
                      onPick: _useSuggestion,
                    );
                  }
                  if (state.loading && state.results.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.only(top: 40),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: FastGoLoading(),
                      ),
                    );
                  }
                  if (state.error != null && !state.loading) {
                    return FastGoEmptyState(
                      icon: LucideIcons.cloudOff,
                      title: 'No pudimos buscar',
                      message: state.error!,
                      onRetry: () =>
                          _searchController.submitQuery(_textController.text),
                    );
                  }
                  if (state.results.isEmpty) {
                    return FastGoEmptyState(
                      icon: LucideIcons.searchX,
                      title: 'Sin resultados para “${state.query}”',
                      message:
                          'Prueba con otra palabra o con el nombre de la tienda.',
                    );
                  }
                  return Stack(
                    children: [
                      ListView.builder(
                        addAutomaticKeepAlives: false,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.fromLTRB(
                          padding.left,
                          0,
                          padding.right,
                          24,
                        ),
                        itemCount: state.results.length + 1,
                        itemBuilder: (_, i) {
                          if (i == 0) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                state.results.length == 1
                                    ? '1 resultado'
                                    : '${state.results.length} resultados',
                                style: FastGoType.text(
                                  13,
                                  color: colors.textSecondary,
                                ),
                              ),
                            );
                          }
                          final item = state.results[i - 1];
                          final itemKey = item.id.isNotEmpty
                              ? ValueKey(item.uniqueKey)
                              : ValueKey('idx_$i');
                          return RepaintBoundary(
                            key: itemKey,
                            child: _SearchResultRow(item: item),
                          );
                        },
                      ),
                      if (state.loading)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: LinearProgressIndicator(
                            minHeight: 2,
                            color: colors.accentText,
                            backgroundColor: Colors.transparent,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: const CartSummaryBar(),
    );
  }
}

class _SearchField extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  Animation<double>? _routeAnimation;
  bool _focusRequested = false;
  late final ValueNotifier<bool> _hasText = ValueNotifier<bool>(
    widget.controller.text.isNotEmpty,
  );

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_syncHasText);
  }

  void _syncHasText() {
    final next = widget.controller.text.isNotEmpty;
    if (_hasText.value != next) {
      _hasText.value = next;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_focusRequested) return;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.status == AnimationStatus.completed) {
      _focusRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.focusNode.hasFocus) {
          widget.focusNode.requestFocus();
        }
      });
      return;
    }
    if (_routeAnimation != animation) {
      _routeAnimation?.removeStatusListener(_onRouteStatus);
      _routeAnimation = animation;
      animation.addStatusListener(_onRouteStatus);
    }
  }

  void _onRouteStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _routeAnimation?.removeStatusListener(_onRouteStatus);
      _routeAnimation = null;
      if (!_focusRequested && mounted) {
        _focusRequested = true;
        if (!widget.focusNode.hasFocus) {
          widget.focusNode.requestFocus();
        }
      }
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncHasText);
    _hasText.dispose();
    _routeAnimation?.removeStatusListener(_onRouteStatus);
    _routeAnimation = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide(color: colors.lineStrong),
    );
    final clearButton = Padding(
      padding: const EdgeInsets.only(right: 6),
      child: TextButton(
        onPressed: widget.onClear,
        style: TextButton.styleFrom(
          foregroundColor: colors.accentText,
          textStyle: FastGoType.text(14, weight: FontWeight.w600),
          minimumSize: const Size(64, 40),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        child: const Text('Borrar'),
      ),
    );
    return TextField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      smartDashesType: SmartDashesType.disabled,
      smartQuotesType: SmartQuotesType.disabled,
      textInputAction: TextInputAction.search,
      textCapitalization: TextCapitalization.none,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      cursorColor: colors.accentText,
      style: FastGoType.text(16, color: colors.text),
      decoration: InputDecoration(
        hintText: 'Un plato, un producto…',
        hintStyle: FastGoType.text(16, color: colors.textSecondary),
        filled: true,
        fillColor: colors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(
            color: colors.accentText.withValues(alpha: .7),
            width: 1.5,
          ),
        ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: 70,
          minHeight: 40,
        ),
        suffixIcon: ValueListenableBuilder<bool>(
          valueListenable: _hasText,
          child: clearButton,
          builder: (_, hasText, child) {
            return SizedBox(
              width: 70,
              child: Visibility(
                visible: hasText,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: child!,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Suggestions extends StatelessWidget {
  final List<String> items;
  final ValueChanged<String> onPick;

  const _Suggestions({required this.items, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final padding = FastGoUi.pagePadding(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(padding.left, 0, padding.right, 24),
      children: [
        Text(
          'Prueba con',
          style: FastGoType.text(
            13,
            weight: FontWeight.w500,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        for (final item in items)
          FastGoPressable(
            semanticLabel: 'Buscar $item',
            onTap: () => onPick(item),
            child: Container(
              height: 54,
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: FastGoColors.of(context).lineStrong,
                  ),
                ),
              ),
              child: Text(
                item,
                style: FastGoType.shopDisplay(
                  20,
                  weight: FontWeight.w600,
                  color: colors.text,
                ),
              ),
            ),
          ),
        const SizedBox(height: 18),
        Text(
          'Buscamos entre los productos más pedidos del momento.',
          style: FastGoType.text(13, height: 1.45, color: colors.textTertiary),
        ),
      ],
    );
  }
}

class _SearchResultRow extends StatelessWidget {
  final SearchProductItem item;

  const _SearchResultRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final pricing = item.pricing;

    return Semantics(
      button: true,
      label: 'Ver ${item.name}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (item.directoryOnly && item.directoryStore != null) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    StoreCategoriesScreen(store: item.directoryStore!),
              ),
            );
          } else {
            ProductDetailSheet.show(context, item.toProductMap());
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: FastGoType.text(
                        16,
                        weight: FontWeight.w600,
                        color: colors.text,
                        height: 1.25,
                      ),
                    ),
                    if (item.meta.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        item.meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: FastGoType.text(13, color: colors.textSecondary),
                      ),
                    ],
                    const SizedBox(height: 8),
                    FastGoPrice(
                      current: pricing.effectivePrice,
                      previous: pricing.hasOffer ? pricing.basePrice : null,
                    ),
                    if (item.directoryOnly)
                      Text(
                        'Precio referencial',
                        style: FastGoType.text(11, color: colors.textSecondary),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              FastGoImage(
                url: item.imageUrl,
                width: 92,
                height: 92,
                borderRadius: BorderRadius.circular(14),
                semanticLabel: item.name,
                fadeInDuration: Duration.zero,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

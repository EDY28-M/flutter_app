import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../providers/cart_provider.dart';
import '../providers/orders_provider.dart';
import '../providers/shell_navigation.dart';
import '../services/loyalty_service.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/fastgo_ui.dart';
import 'checkout_screen.dart';
import 'store_catalog_screen.dart';

/// "Tu carrito": the lines of the current store's cart, the delivery quote
/// and the step to confirm the order. With carts from several stores the
/// store names become tabs.
class CartScreen extends StatefulWidget {
  const CartScreen({super.key});
  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  late final CartProvider _cart = context.read<CartProvider>();
  double? _deliveryFee;
  double? _quotedSubtotal;
  String? _quotedCartId;
  bool _quoting = false;
  String? _quoteError;

  @override
  void initState() {
    super.initState();
    _cart.addListener(_onCartChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _cart.loadMyCarts();
      _syncQuote();
    });
  }

  @override
  void dispose() {
    _cart.removeListener(_onCartChanged);
    super.dispose();
  }

  Map<String, dynamic>? get _current =>
      _cart.currentCart ?? (_cart.carts.isNotEmpty ? _cart.carts.first : null);

  void _onCartChanged() {
    if (!mounted) return;
    final error = _cart.lastError;
    if (error != null) {
      // Clear without re-entering notifyListeners synchronously during dispatch.
      _cart.clearError(notify: false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.length > 120 ? 'No pudimos actualizar tu carrito.' : error,
          ),
        ),
      );
    }
    _syncQuote();
  }

  void _syncQuote() {
    final cartId = _current?['id']?.toString();
    final items = _current?['items'];
    final subtotal = FastGoUi.number(_current?['subtotal']);
    if (items is! List || items.isEmpty || subtotal <= 0) {
      if (_deliveryFee != null ||
          _quotedSubtotal != null ||
          _quotedCartId != null ||
          _quoting ||
          _quoteError != null) {
        if (mounted) {
          setState(() {
            _deliveryFee = null;
            _quotedSubtotal = null;
            _quotedCartId = null;
            _quoting = false;
            _quoteError = null;
          });
        }
      }
      return;
    }
    _ensureQuote(cartId, subtotal);
  }

  void _ensureQuote(String? cartId, double subtotal) {
    final cartChanged = _quotedCartId != cartId;
    if (!cartChanged &&
        _quotedSubtotal == subtotal &&
        (_quoting || _deliveryFee != null || _quoteError != null)) {
      return;
    }
    if (!mounted) return;
    // Clear the fee when switching to another store's cart so stale fees from
    // Store A never display on Store B; keep the previous fee during
    // intra-store quantity re-quotes to prevent CTA digit flicker.
    setState(() {
      if (cartChanged) _deliveryFee = null;
      _quoting = true;
      _quotedCartId = cartId;
      _quotedSubtotal = subtotal;
      _quoteError = null;
    });
    LoyaltyService.quoteDeliveryFee(subtotal)
        .then((fee) {
          if (!mounted ||
              _quotedCartId != cartId ||
              _quotedSubtotal != subtotal) {
            return;
          }
          setState(() {
            _deliveryFee = fee;
            _quoteError = fee == null
                ? 'El envío no está disponible en este momento.'
                : null;
            _quoting = false;
          });
        })
        .catchError((_) {
          if (!mounted ||
              _quotedCartId != cartId ||
              _quotedSubtotal != subtotal) {
            return;
          }
          setState(() {
            _deliveryFee = null;
            _quoteError = 'No se pudo cotizar el envío.';
            _quoting = false;
          });
        });
  }

  void _retryQuote() {
    final cartId = _current?['id']?.toString();
    final subtotal = FastGoUi.number(_current?['subtotal']);
    setState(() {
      _quotedSubtotal = null;
      _quoteError = null;
    });
    _ensureQuote(cartId, subtotal);
  }

  void _checkout(BuildContext context, Map<String, dynamic> current) {
    Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CheckoutScreen(cart: current, onSuccess: _cart.clearCurrent),
      ),
    ).then((result) async {
      if (result == true && context.mounted) {
        final shellNavigation = context.read<ShellNavigation>();
        final orders = context.read<OrdersProvider>();
        Navigator.of(context).pop();
        await orders.load(silent: true);
        shellNavigation.goTo(NavItem.orders);
      } else if (mounted) {
        _cart.loadMyCarts();
      }
    });
  }

  void _openStore(Map<String, dynamic> current) {
    final storeId = current['store_id'] as String?;
    if (storeId == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StoreCatalogScreen(
          storeId: storeId,
          branchId: '${current['branch_id'] ?? ''}',
          storeName: current['store_name'] as String? ?? 'Tienda',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final padding = FastGoUi.pagePadding(context);

    return Consumer<CartProvider>(
      builder: (context, cart, _) {
        final current = _current;
        final items = ((current?['items'] as List?) ?? const [])
            .whereType<Map>()
            .toList(growable: false);
        final subtotal = FastGoUi.number(current?['subtotal']);
        final count = items.fold<int>(
          0,
          (sum, i) => sum + ((i['qty'] as num?)?.toInt() ?? 1),
        );
        final storeName = current?['store_name'] as String?;
        final carts = cart.carts
            .where(
              (c) =>
                  ((c['items'] as List?) ?? const []).isNotEmpty ||
                  ((c['item_count'] as num?) ?? 0) > 0,
            )
            .toList();
        final selectedCart = current == null
            ? 0
            : carts.indexWhere((c) => c['id'] == current['id']);
        final ready = !cart.isLoading && items.isNotEmpty;
        final showEmpty =
            items.isEmpty &&
            !(cart.isLoading && cart.carts.isEmpty && cart.currentCart == null);

        return Scaffold(
          backgroundColor: colors.surface,
          body: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (Navigator.canPop(context))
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
                if (cart.isLoading)
                  LinearProgressIndicator(
                    minHeight: 2,
                    color: colors.accentText,
                    backgroundColor: Colors.transparent,
                  )
                else
                  const SizedBox(height: 2),
                Expanded(
                  child: items.isEmpty
                      ? (showEmpty
                            ? const FastGoEmptyState(
                                icon: LucideIcons.shoppingBag,
                                title: 'Tu carrito está vacío',
                                message:
                                    'Agrega productos desde Inicio, una tienda u Ofertas.',
                              )
                            : const FastGoLoading())
                      : ListView(
                          padding: EdgeInsets.fromLTRB(
                            padding.left,
                            6,
                            padding.right,
                            28,
                          ),
                          children: [
                            const FastGoPageTitle('Tu carrito', size: 28),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    [
                                      ?storeName,
                                      count == 1
                                          ? '1 producto'
                                          : '$count productos',
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: FastGoType.text(
                                      14,
                                      color: FastGoColors.of(
                                        context,
                                      ).textSecondary,
                                    ),
                                  ),
                                ),
                                if (current?['store_id'] != null)
                                  TextButton(
                                    onPressed: () => _openStore(current!),
                                    style: TextButton.styleFrom(
                                      foregroundColor: colors.accentText,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      textStyle: FastGoType.text(
                                        14,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                    child: const Text('Ver tienda'),
                                  ),
                              ],
                            ),
                            if (carts.length > 1) ...[
                              const SizedBox(height: 6),
                              FastGoTabs(
                                labels: [
                                  for (final c in carts)
                                    c['store_name'] as String? ?? 'Tienda',
                                ],
                                selected: selectedCart < 0 ? 0 : selectedCart,
                                onChanged: (i) => cart.selectCart(carts[i]),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Container(
                              decoration: BoxDecoration(
                                border: Border(
                                  top: BorderSide(
                                    color: FastGoColors.of(context).lineStrong,
                                  ),
                                ),
                              ),
                              child: Column(
                                children: [
                                  for (final item in items)
                                    _CartLine(
                                      key: ValueKey(item['id']),
                                      item: item,
                                      busy: cart.isLoading,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            _Totals(
                              subtotal: subtotal,
                              deliveryFee: _deliveryFee,
                              quoting: _quoting,
                              quoteError: _quoteError,
                              onRetry: _retryQuote,
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: items.isEmpty || current == null
              ? null
              : FastGoBottomBar(
                  child: FastGoPrimaryButton(
                    label: 'Continuar',
                    trailing: _deliveryFee == null
                        ? null
                        : FastGoUi.money(subtotal + _deliveryFee!),
                    onPressed: (ready && !_quoting)
                        ? () => _checkout(context, current)
                        : null,
                  ),
                ),
        );
      },
    );
  }
}

class _Totals extends StatelessWidget {
  final double subtotal;
  final double? deliveryFee;
  final bool quoting;
  final String? quoteError;
  final VoidCallback onRetry;

  const _Totals({
    required this.subtotal,
    required this.deliveryFee,
    required this.quoting,
    required this.quoteError,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final free = deliveryFee != null && deliveryFee! <= 0;
    final shipping = quoting && deliveryFee == null
        ? 'Cotizando…'
        : quoteError != null || deliveryFee == null
        ? 'No disponible'
        : free
        ? 'Gratis'
        : FastGoUi.money(deliveryFee);
    final label = FastGoType.text(
      15,
      color: FastGoColors.of(context).textSecondary,
    );
    final value = FastGoType.text(15, tabular: true, color: colors.text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Subtotal', style: label),
            Text(FastGoUi.money(subtotal), style: value),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Envío estimado', style: label),
            Text(
              shipping,
              style: free
                  ? FastGoType.text(
                      15,
                      weight: FontWeight.w700,
                      color: colors.accentText,
                    )
                  : value,
            ),
          ],
        ),
        if (quoteError != null)
          Row(
            children: [
              Expanded(
                child: Text(
                  quoteError!,
                  style: FastGoType.text(13, color: colors.cancelled),
                ),
              ),
              TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  foregroundColor: colors.accentText,
                  textStyle: FastGoType.text(14, weight: FontWeight.w700),
                ),
                child: const Text('Reintentar'),
              ),
            ],
          ),
        const SizedBox(height: 12),
        Divider(height: 1, color: colors.line),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              'Total estimado',
              style: FastGoType.text(
                16,
                weight: FontWeight.w600,
                color: colors.text,
              ),
            ),
            Text(
              deliveryFee == null
                  ? '—'
                  : FastGoUi.money(subtotal + deliveryFee!),
              style: FastGoType.shopDisplay(
                28,
                color: colors.text,
                tracking: -0.02,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CartLine extends StatelessWidget {
  final Map item;
  final bool busy;

  const _CartLine({super.key, required this.item, required this.busy});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final name = item['name'] as String? ?? 'Producto';
    final price = FastGoUi.number(item['unit_price']);
    final qty = (item['qty'] as num?)?.toInt() ?? 1;
    final lineTotal = item['line_total'] != null
        ? FastGoUi.number(item['line_total'])
        : price * qty;
    final notes = (item['notes'] as String?)?.trim();
    final itemId = item['id'] as String?;
    final cart = context.read<CartProvider>();

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FastGoImage(
            url: item['image_url'] as String?,
            width: 80,
            height: 80,
            borderRadius: BorderRadius.circular(12),
            semanticLabel: name,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: FastGoType.text(
                    15,
                    weight: FontWeight.w600,
                    color: colors.text,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${FastGoUi.money(price)} c/u',
                  style: FastGoType.text(
                    13,
                    tabular: true,
                    color: colors.textSecondary,
                  ),
                ),
                if (notes != null && notes.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    notes,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: FastGoType.text(
                      13,
                      fontStyle: FontStyle.italic,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                FastGoUi.money(lineTotal),
                style: FastGoType.text(
                  15,
                  weight: FontWeight.w700,
                  tabular: true,
                  color: colors.text,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    button: true,
                    label: 'Eliminar del carrito',
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: itemId == null || busy
                          ? null
                          : () => cart.removeItem(itemId),
                      child: SizedBox(
                        width: 34,
                        height: 44,
                        child: Center(
                          child: CustomPaint(
                            size: const Size(20, 20),
                            painter: _TrashPainter(
                              itemId == null || busy
                                  ? colors.accentText.withValues(alpha: 0.35)
                                  : colors.accentText,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _Stepper(
                    qty: qty,
                    onMinus: itemId == null || busy
                        ? null
                        : () => qty <= 1
                              ? cart.removeItem(itemId)
                              : cart.updateQty(itemId, qty - 1),
                    onPlus: itemId == null || busy
                        ? null
                        : () => cart.updateQty(itemId, qty + 1),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  final int qty;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  const _Stepper({required this.qty, this.onMinus, this.onPlus});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    Widget button(String glyph, String label, VoidCallback? onTap) {
      final glyphColor = onTap == null
          ? colors.text.withValues(alpha: 0.35)
          : colors.text;
      return Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 42,
            child: Center(
              child: Text(glyph, style: FastGoType.text(18, color: glyphColor)),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.lineStrong),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button('−', qty <= 1 ? 'Quitar del carrito' : 'Quitar uno', onMinus),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 22),
            child: Text(
              '$qty',
              textAlign: TextAlign.center,
              style: FastGoType.text(
                15,
                weight: FontWeight.w700,
                tabular: true,
                color: colors.text,
              ),
            ),
          ),
          button('+', 'Agregar uno', onPlus),
        ],
      ),
    );
  }
}

/// House trash can: tapered body, lid with a handle and two slits, drawn to
/// match FastGo's rounded strokes instead of the stock Material glyph.
class _TrashPainter extends CustomPainter {
  const _TrashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 18, size.height / 18);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // lid + handle
    canvas.drawLine(const Offset(2.2, 4.8), const Offset(15.8, 4.8), pen);
    canvas.drawPath(
      Path()
        ..moveTo(6.4, 4.8)
        ..lineTo(6.9, 2.6)
        ..quadraticBezierTo(7.1, 2, 7.7, 2)
        ..lineTo(10.3, 2)
        ..quadraticBezierTo(10.9, 2, 11.1, 2.6)
        ..lineTo(11.6, 4.8),
      pen,
    );
    // tapered body with soft bottom corners
    canvas.drawPath(
      Path()
        ..moveTo(3.7, 4.8)
        ..lineTo(4.8, 14.9)
        ..quadraticBezierTo(5, 16.4, 6.5, 16.4)
        ..lineTo(11.5, 16.4)
        ..quadraticBezierTo(13, 16.4, 13.2, 14.9)
        ..lineTo(14.3, 4.8),
      pen,
    );
    // slits follow the taper
    canvas.drawLine(const Offset(7.4, 7.8), const Offset(7.7, 13.2), pen);
    canvas.drawLine(const Offset(10.6, 7.8), const Offset(10.3, 13.2), pen);
  }

  @override
  bool shouldRepaint(covariant _TrashPainter old) => old.color != color;
}

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../providers/orders_provider.dart';
import '../providers/shell_navigation.dart';
import '../services/address_service.dart';
import '../services/order_service.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/fastgo_ui.dart';
import 'address_form_screen.dart';
import 'orders_screen.dart';

/// "Confirmar pedido": pick where to deliver, review the order and the
/// delivery fee, confirm.
class CheckoutScreen extends StatefulWidget {
  final Map<String, dynamic> cart;
  final VoidCallback onSuccess;
  const CheckoutScreen({
    super.key,
    required this.cart,
    required this.onSuccess,
  });
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  List<Map<String, dynamic>> _addresses = [];
  Map<String, dynamic>? _selectedAddress;
  bool _loading = true;
  bool _placing = false;
  double? _deliveryFee;
  bool _quoting = false;
  String? _quoteError;
  String? _loadError;
  double? _quotedTotal;
  double? _quotedSubtotal;
  bool _coverageVerified = false;
  int _quoteGeneration = 0;
  // Points the customer asked to spend; the quote clamps it server-side.
  int _redeemPoints = 0;
  double _pointsDiscount = 0;
  int _pointsBalance = 0;
  int _maxRedeemPoints = 0;
  int _earnPoints = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final list = await AddressService.getMyAddresses();
      Map<String, dynamic>? selected;
      final previousId = _selectedAddress?['id'];
      for (final address in list) {
        if (previousId != null && address['id'] == previousId) {
          selected = address;
          break;
        }
      }
      if (selected == null) {
        for (final address in list) {
          if (address['is_default'] == true) {
            selected = address;
            break;
          }
        }
      }
      if (selected == null && list.isNotEmpty) selected = list.first;
      if (!mounted) return;
      setState(() {
        _addresses = list;
        _selectedAddress = selected;
        _loading = false;
      });
      await _quoteDelivery();
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = 'No pudimos cargar tus direcciones. Revisa tu conexión.';
        });
      }
    }
  }

  Future<void> _quoteDelivery() async {
    final generation = ++_quoteGeneration;
    final addressId = _selectedAddress?['id']?.toString();
    final cartId = widget.cart['id']?.toString();
    if (mounted) {
      setState(() {
        _quoting = addressId != null && cartId != null && cartId.isNotEmpty;
        _deliveryFee = null;
        _quotedTotal = null;
        _quotedSubtotal = null;
        _pointsDiscount = 0;
        _coverageVerified = false;
        _quoteError = (cartId == null || cartId.isEmpty)
            ? 'No se pudo identificar tu carrito.'
            : null;
      });
    }
    if (addressId == null || cartId == null || cartId.isEmpty) return;
    try {
      final quote = await OrderService.quote(
        cartId: cartId,
        addressId: addressId,
        redeemPoints: _redeemPoints,
      );
      if (!mounted || generation != _quoteGeneration) return;
      final loyalty = quote['loyalty'] is Map
          ? Map<String, dynamic>.from(quote['loyalty'] as Map)
          : const <String, dynamic>{};
      setState(() {
        _redeemPoints = FastGoUi.number(loyalty['redeem_points']).toInt();
        _pointsBalance = FastGoUi.number(loyalty['points_balance']).toInt();
        _maxRedeemPoints = FastGoUi.number(
          loyalty['max_redeem_points'],
        ).toInt();
        _earnPoints = FastGoUi.number(loyalty['earn_points']).toInt();
        _pointsDiscount = FastGoUi.number(quote['discount_amount']);
        _deliveryFee = FastGoUi.number(quote['delivery_fee_amount']);
        _quotedTotal = FastGoUi.number(quote['total_amount']);
        _quotedSubtotal = FastGoUi.number(quote['subtotal']);
        _coverageVerified = quote['coverage_verified'] == true;
        _quoting = false;
      });
    } catch (e) {
      if (!mounted || generation != _quoteGeneration) return;
      setState(() {
        _deliveryFee = null;
        _quoteError = e is Exception
            ? e.toString().replaceFirst('Exception: ', '')
            : 'No se pudo cotizar el pedido.';
        _quoting = false;
      });
    }
  }

  Future<void> _placeOrder() async {
    if (_placing || _quoting || _quotedTotal == null || _quoteError != null) {
      return;
    }
    final cartId = widget.cart['id']?.toString();
    final addressId = _selectedAddress?['id']?.toString();
    if (cartId == null || cartId.isEmpty) {
      _message('No se pudo identificar tu carrito.');
      return;
    }
    if (addressId == null || addressId.isEmpty) {
      _message('Elige una dirección de entrega.');
      return;
    }
    setState(() => _placing = true);
    try {
      final res = await OrderService.createOrder(
        cartId: cartId,
        deliveryAddressId: addressId,
        expectedTotal: _quotedTotal,
        redeemPoints: _redeemPoints,
      );
      widget.onSuccess();
      if (!mounted) return;
      context.read<OrdersProvider>().load(silent: true);
      context.read<ShellNavigation>().goTo(NavItem.orders);
      _message('¡Listo! Tu pedido fue enviado a la tienda.');
      final createdId =
          res['id'] ??
          (res['data'] is Map ? res['data']['id'] : null) ??
          (res['order'] is Map ? res['order']['id'] : null);
      final navigator = Navigator.of(context);
      navigator.popUntil((route) => route.isFirst);
      if (createdId != null) {
        navigator.push(
          MaterialPageRoute(
            builder: (_) => OrderDetailScreen(orderId: '$createdId'),
          ),
        );
      }
    } catch (e) {
      final reason = e.toString().replaceFirst('Exception: ', '').trim();
      if (mounted) {
        _message(
          reason.isEmpty || reason.length > 140
              ? 'No se pudo crear el pedido. Intenta de nuevo.'
              : reason,
        );
        await _quoteDelivery();
      }
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  void _toggleRedeem(bool use) {
    if (_placing || _quoting) return;
    setState(() => _redeemPoints = use ? _maxRedeemPoints : 0);
    _quoteDelivery();
  }

  Future<void> _addAddress() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddressFormScreen()),
    );
    if (mounted) _load();
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final padding = FastGoUi.pagePadding(context);
    final items = (widget.cart['items'] as List? ?? [])
        .whereType<Map>()
        .toList();
    final subtotal = FastGoUi.number(widget.cart['subtotal']);
    final storeName = widget.cart['store_name'] as String?;
    final total = _quotedTotal;
    final canPlace =
        !_placing &&
        _selectedAddress != null &&
        _quotedTotal != null &&
        _quoteError == null &&
        !_quoting;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        bottom: false,
        child: _loading
            ? const FastGoLoading()
            : _loadError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_loadError!, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              )
            : ListView(
                padding: EdgeInsets.fromLTRB(
                  padding.left,
                  4,
                  padding.right,
                  28,
                ),
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: FastGoBackButton(),
                  ),
                  const FastGoPageTitle('Confirmar pedido', size: 28),
                  const SizedBox(height: 7),
                  Text(
                    'Revisa tu entrega y el importe final.',
                    style: FastGoType.text(14, color: colors.textSecondary),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Entregar en',
                    style: FastGoType.text(
                      14,
                      weight: FontWeight.w600,
                      color: FastGoColors.of(context).textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_addresses.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        'Aún no tienes direcciones guardadas. Agrega una para recibir tu pedido.',
                        style: FastGoType.text(
                          14,
                          height: 1.45,
                          color: colors.textSecondary,
                        ),
                      ),
                    )
                  else
                    for (final address in _addresses)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _AddressOption(
                          address: address,
                          selected: _selectedAddress?['id'] == address['id'],
                          onTap: () {
                            if (_placing ||
                                _selectedAddress?['id'] == address['id']) {
                              return;
                            }
                            setState(() => _selectedAddress = address);
                            _quoteDelivery();
                          },
                        ),
                      ),
                  _DashedButton(
                    label: _addresses.isEmpty
                        ? 'Agregar dirección'
                        : 'Agregar otra dirección',
                    onTap: () {
                      if (!_placing) _addAddress();
                    },
                  ),
                  const SizedBox(height: 26),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        'Tu pedido',
                        style: FastGoType.shopDisplay(
                          19,
                          color: colors.text,
                          tracking: -0.02,
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (storeName != null)
                        Expanded(
                          child: Text(
                            storeName,
                            textAlign: TextAlign.right,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: FastGoType.text(
                              13,
                              color: FastGoColors.of(context).textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final item in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${item['qty'] ?? 1} ×  ',
                                    style: FastGoType.text(
                                      15,
                                      tabular: true,
                                      color: FastGoColors.of(
                                        context,
                                      ).textSecondary,
                                    ),
                                  ),
                                  TextSpan(
                                    text: '${item['name'] ?? 'Producto'}',
                                  ),
                                ],
                              ),
                              style: FastGoType.text(15, color: colors.text),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            FastGoUi.money(
                              item['line_total'] ??
                                  FastGoUi.number(item['unit_price']) *
                                      FastGoUi.number(item['qty'] ?? 1),
                            ),
                            style: FastGoType.text(
                              15,
                              tabular: true,
                              color: colors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 4),
                  Divider(height: 1, color: colors.line),
                  const SizedBox(height: 12),
                  if (_quotedSubtotal != null &&
                      (_quotedSubtotal! - subtotal).abs() > .009)
                    Text(
                      'Los precios se actualizaron. Subtotal vigente: ${FastGoUi.money(_quotedSubtotal)}',
                      style: TextStyle(color: colors.accentText),
                    ),
                  if (_quotedTotal != null && !_coverageVerified)
                    const Text(
                      'La cobertura de esta dirección aún no está verificada.',
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: colors.background,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          LucideIcons.banknote,
                          color: colors.accentText,
                          size: 23,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Forma de pago',
                              style: FastGoType.text(
                                12,
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Efectivo al recibir',
                              style: FastGoType.shopDisplay(
                                16,
                                weight: FontWeight.w600,
                                color: colors.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_maxRedeemPoints > 0) ...[
                    const SizedBox(height: 14),
                    _PointsToggle(
                      balance: _pointsBalance,
                      maxRedeem: _maxRedeemPoints,
                      using: _redeemPoints > 0,
                      enabled: !_placing && !_quoting,
                      onChanged: _toggleRedeem,
                    ),
                  ],
                  const SizedBox(height: 18),
                  _FeeRow(
                    quoting: _quoting,
                    fee: _deliveryFee,
                    error: _quoteError,
                    onRetry: _quoteDelivery,
                  ),
                  if (_pointsDiscount > 0) ...[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Descuento con puntos',
                          style: FastGoType.text(
                            15,
                            color: colors.textSecondary,
                          ),
                        ),
                        Text(
                          '−${FastGoUi.money(_pointsDiscount)}',
                          style: FastGoType.text(
                            15,
                            weight: FontWeight.w700,
                            tabular: true,
                            color: colors.accentText,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        'Total',
                        style: FastGoType.text(
                          16,
                          weight: FontWeight.w600,
                          color: colors.text,
                        ),
                      ),
                      Text(
                        total == null ? '—' : FastGoUi.money(total),
                        style: FastGoType.shopDisplay(
                          26,
                          color: colors.text,
                          tracking: -0.02,
                        ),
                      ),
                    ],
                  ),
                  if (total != null && _earnPoints > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Ganarás $_earnPoints pts cuando pagues tu pedido.',
                      textAlign: TextAlign.right,
                      style: FastGoType.text(13, color: colors.textSecondary),
                    ),
                  ],
                ],
              ),
      ),
      bottomNavigationBar: _loading || _loadError != null
          ? null
          : FastGoBottomBar(
              child: FastGoPrimaryButton(
                label: 'Confirmar pedido',
                trailing: total == null ? null : FastGoUi.money(total),
                loading: _placing,
                onPressed: canPlace ? _placeOrder : null,
              ),
            ),
    );
  }
}

/// Spend FastGo points on the order (100 pts = S/ 1, up to the subtotal).
class _PointsToggle extends StatelessWidget {
  final int balance;
  final int maxRedeem;
  final bool using;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _PointsToggle({
    required this.balance,
    required this.maxRedeem,
    required this.using,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final detail = using
        ? 'Usas $maxRedeem pts · −${FastGoUi.money(maxRedeem / 100)}'
        : 'Tienes $balance pts · hasta −${FastGoUi.money(maxRedeem / 100)}';
    return MergeSemantics(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              LucideIcons.sparkles,
              color: colors.accentText,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Puntos FastGo',
                  style: FastGoType.shopDisplay(
                    16,
                    weight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: FastGoType.text(
                    13,
                    tabular: true,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: using,
            onChanged: enabled ? onChanged : null,
            activeThumbColor: Colors.white,
            activeTrackColor: colors.accent,
            inactiveThumbColor: colors.textSecondary,
            inactiveTrackColor: colors.surface,
          ),
        ],
      ),
    );
  }
}

class _FeeRow extends StatelessWidget {
  final bool quoting;
  final double? fee;
  final String? error;
  final VoidCallback onRetry;

  const _FeeRow({
    required this.quoting,
    required this.fee,
    required this.error,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final free = !quoting && error == null && fee != null && fee! <= 0;
    final value = quoting
        ? 'Cotizando…'
        : error != null || fee == null
        ? 'No disponible'
        : free
        ? 'Gratis'
        : FastGoUi.money(fee);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Envío',
              style: FastGoType.text(
                15,
                color: FastGoColors.of(context).textSecondary,
              ),
            ),
            Text(
              value,
              style: FastGoType.text(
                15,
                weight: free ? FontWeight.w700 : FontWeight.w400,
                tabular: true,
                color: free ? colors.accentText : colors.text,
              ),
            ),
          ],
        ),
        if (error != null)
          Row(
            children: [
              Expanded(
                child: Text(
                  error!,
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
      ],
    );
  }
}

class _AddressOption extends StatelessWidget {
  final Map<String, dynamic> address;
  final bool selected;
  final VoidCallback onTap;
  const _AddressOption({
    required this.address,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final label = address['label'] as String? ?? 'Dirección';
    final line = [
      address['address_line1'],
      address['district'],
    ].whereType<String>().where((v) => v.trim().isNotEmpty).join(', ');
    final reference = (address['reference'] as String?)?.trim();
    final isDefault = address['is_default'] == true;

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: FastGoPressable(
        onTap: onTap,
        semanticLabel: '$label${line.isEmpty ? '' : ', $line'}',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
          decoration: BoxDecoration(
            color: selected
                ? colors.accent.withValues(alpha: .055)
                : colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? colors.accentText
                  : FastGoColors.of(context).lineStrong,
              width: 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: _Radio(selected: selected),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          label,
                          style: FastGoType.text(
                            16,
                            weight: FontWeight.w600,
                            color: colors.text,
                          ),
                        ),
                        if (isDefault)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: colors.accentText.withValues(alpha: .55),
                              ),
                            ),
                            child: Text(
                              'Predeterminada',
                              style: FastGoType.text(
                                11,
                                weight: FontWeight.w600,
                                color: colors.accentText,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (line.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        line,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: FastGoType.text(
                          14,
                          color: FastGoColors.of(context).textSecondary,
                        ),
                      ),
                    ],
                    if (reference != null && reference.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Ref. $reference',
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
            ],
          ),
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  final bool selected;

  const _Radio({required this.selected});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected
              ? colors.accent
              : FastGoColors.of(context).textSecondary,
          width: 2,
        ),
      ),
      child: AnimatedScale(
        scale: selected ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: colors.accent,
          ),
        ),
      ),
    );
  }
}

class _DashedButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _DashedButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return FastGoPressable(
      onTap: onTap,
      semanticLabel: label,
      child: CustomPaint(
        painter: const _DashedRRectPainter(),
        child: SizedBox(
          height: 48,
          child: Center(
            child: Text(
              label,
              style: FastGoType.text(
                14,
                weight: FontWeight.w600,
                color: colors.accentText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFC8B9AD)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(AppRadius.md),
        ).deflate(.5),
      );
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 5), paint);
        distance += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

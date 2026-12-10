import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../core/app_theme.dart';
import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../core/product_pricing.dart';
import 'cart_feedback.dart';
import 'discount_badge.dart';
import 'fastgo_ui.dart';

/// Product detail as a bottom sheet over the current screen: photo, name,
/// price, notes for the store, quantity and "Agregar al carrito".
class ProductDetailSheet extends StatefulWidget {
  final Map<String, dynamic> product;

  const ProductDetailSheet({super.key, required this.product});

  static void show(BuildContext context, Map<String, dynamic> product) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x73140C08),
      builder: (_) => ProductDetailSheet(product: product),
    );
  }

  @override
  State<ProductDetailSheet> createState() => _ProductDetailSheetState();
}

class _ProductDetailSheetState extends State<ProductDetailSheet>
    with SingleTickerProviderStateMixin {
  static const _maxQty = 20;

  final _notes = TextEditingController();
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final CurvedAnimation _introCurve = CurvedAnimation(
    parent: _intro,
    curve: Curves.easeOutCubic,
  );
  bool _isAdding = false;
  int _qty = 1;

  Map<String, dynamic> get _p => widget.product;

  ProductPricing get _pricing => ProductPricing.fromProduct(_p);

  double get _basePrice => _pricing.basePrice;

  double get _unitPrice => _pricing.effectivePrice;

  double get _totalPrice => _unitPrice * _qty;

  bool get _canAdd => _p['branch_catalog_item_id'] != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (AppMotion.reduceMotion(context)) {
        _intro.value = 1;
      } else {
        _intro.forward();
      }
    });
  }

  @override
  void dispose() {
    _introCurve.dispose();
    _intro.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _addToCart() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final storeId = _p['store_id'] as String?;
    final branchId = _p['branch_id'] as String?;
    final id = _p['id'] as String?;
    final bciId = _p['branch_catalog_item_id'] as String?;

    if (storeId == null || branchId == null || id == null || bciId == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Este producto no se puede agregar por ahora.'),
        ),
      );
      return;
    }

    setState(() => _isAdding = true);
    final notes = _notes.text.trim();

    try {
      await addProductToCartWithFeedback(
        context,
        storeId: storeId,
        branchId: branchId,
        catalogItemId: id,
        branchCatalogItemId: bciId,
        productName: (_p['name'] as String?) ?? 'Producto',
        variantId: (_p['variant'] as Map?)?['id'] as String?,
        qty: _qty,
        notes: notes.isEmpty ? null : notes,
        onSuccessBeforeSnackBar: () {
          if (mounted) navigator.pop();
        },
      );
    } finally {
      if (mounted) setState(() => _isAdding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final media = MediaQuery.of(context);
    final name = _p['name'] as String? ?? 'Producto';
    final storeName = _p['store_name'] as String?;
    final description = (_p['description'] as String?)?.trim();
    final imageUrl = _p['image_url'] as String?;
    final pricing = _pricing;
    final offer = pricing.offerPrice;
    final percent = pricing.discountPercent;

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceRaised,
              border: Border(top: BorderSide(color: colors.line)),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 10, bottom: 12),
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: FastGoColors.of(context).textSecondary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _ProductPhoto(
                              url: imageUrl,
                              name: name,
                              intro: _introCurve,
                              percent: percent,
                              onClose: () => Navigator.maybePop(context),
                            ),
                            const SizedBox(height: 16),
                            if (storeName != null && storeName.isNotEmpty) ...[
                              Text(
                                storeName,
                                style: FastGoType.text(
                                  13,
                                  weight: FontWeight.w600,
                                  color: FastGoColors.of(context).textSecondary,
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Text(
                                    name,
                                    style: FastGoType.shopDisplay(
                                      28,
                                      color: colors.text,
                                      height: 1.02,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (offer != null)
                                      Text(
                                        FastGoUi.money(_basePrice),
                                        style: FastGoType.text(
                                          13,
                                          tabular: true,
                                          color: FastGoColors.of(
                                            context,
                                          ).textSecondary,
                                          decoration:
                                              TextDecoration.lineThrough,
                                          decorationColor: FastGoColors.of(
                                            context,
                                          ).textSecondary,
                                        ),
                                      ),
                                    Text(
                                      FastGoUi.money(_unitPrice),
                                      style: FastGoType.shopDisplay(
                                        24,
                                        color: colors.accentText,
                                        height: 1.1,
                                        tracking: -0.02,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            if (description != null &&
                                description.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              Text(
                                description,
                                style: FastGoType.text(
                                  14,
                                  height: 1.55,
                                  color: FastGoColors.of(context).textSecondary,
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),
                            _NotesField(controller: _notes),
                          ],
                        ),
                      ),
                    ),
                    _SheetActions(
                      qty: _qty,
                      maxQty: _maxQty,
                      canAdd: _canAdd,
                      loading: _isAdding,
                      total: _totalPrice,
                      onQty: (value) => setState(() => _qty = value),
                      onAdd: _addToCart,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
  }
}

/// 224px photo well. Real photos settle in with a slow zoom-out; products
/// without a photo get the FastGo mark inside a dashed yellow ring that
/// turns into place once.
class _ProductPhoto extends StatelessWidget {
  final String? url;
  final String name;
  final Animation<double> intro;
  final int percent;
  final VoidCallback onClose;

  const _ProductPhoto({
    required this.url,
    required this.name,
    required this.intro,
    required this.percent,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = AppConfig.resolveMediaUrl(url);
    final hasPhoto = resolvedUrl != null;
    final fallback = _PhotoFallback(animation: intro);
    final memCacheWidth =
        (MediaQuery.sizeOf(context).width *
                MediaQuery.devicePixelRatioOf(context))
            .round()
            .clamp(1, 1200);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: SizedBox(
        height: 224,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0x73221610)),
            if (hasPhoto)
              ScaleTransition(
                scale: Tween<double>(begin: 1.08, end: 1).animate(intro),
                child: Semantics(
                  image: true,
                  label: name,
                  child: CachedNetworkImage(
                    imageUrl: resolvedUrl,
                    memCacheWidth: memCacheWidth,
                    fit: BoxFit.cover,
                    fadeInDuration: AppMotion.imageFade,
                    placeholder: (_, _) => const SizedBox.expand(),
                    errorWidget: (_, _, _) => fallback,
                  ),
                ),
              )
            else
              fallback,
            if (percent > 0)
              Positioned(
                top: 12,
                left: 12,
                child: DiscountBadge(percent: percent),
              ),
            Positioned(
              top: 8,
              right: 8,
              child: FastGoGlassButton(label: 'Cerrar', onPressed: onClose),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoFallback extends StatelessWidget {
  final Animation<double> animation;

  const _PhotoFallback({required this.animation});

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        RotationTransition(
          turns: Tween<double>(begin: -0.18, end: 0).animate(animation),
          child: FadeTransition(
            opacity: animation,
            child: const SizedBox(
              width: 196,
              height: 196,
              child: CustomPaint(painter: _DashedRingPainter()),
            ),
          ),
        ),
        Container(
          width: 150,
          height: 150,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0x33000000),
          ),
        ),
        const Opacity(opacity: .55, child: FastGoLogo(height: 44)),
      ],
    );
  }
}

class _DashedRingPainter extends CustomPainter {
  const _DashedRingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x66FFD700)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final radius = size.shortestSide / 2 - 1;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    const dash = 6.0;
    const gap = 5.0;
    final count = (2 * math.pi * radius / (dash + gap)).floor();
    final step = 2 * math.pi / count;
    final sweep = step * dash / (dash + gap);
    for (var i = 0; i < count; i++) {
      canvas.drawArc(rect, i * step, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _NotesField extends StatelessWidget {
  final TextEditingController controller;

  const _NotesField({required this.controller});

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      borderSide: BorderSide(color: FastGoColors.of(context).lineStrong),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            style: FastGoType.text(
              14,
              weight: FontWeight.w600,
              color: FastGoColors.of(context).text,
            ),
            children: [
              const TextSpan(text: 'Indicaciones para la tienda '),
              TextSpan(
                text: '(opcional)',
                style: FastGoType.text(
                  14,
                  color: FastGoColors.of(context).textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          minLines: 2,
          maxLines: 3,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          style: FastGoType.text(15, color: FastGoColors.of(context).text),
          cursorColor: FastGoColors.of(context).accentText,
          decoration: InputDecoration(
            hintText: 'Ej. sin cebolla, salsa aparte',
            hintStyle: FastGoType.text(
              15,
              color: FastGoColors.of(context).textSecondary,
            ),
            counterText: '',
            filled: true,
            fillColor: FastGoColors.of(context).surface,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: border,
            enabledBorder: border,
            focusedBorder: border.copyWith(
              borderSide: BorderSide(
                color: FastGoColors.of(context).accent,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Brown action strip: quantity stepper + orange "Agregar al carrito".
/// The running total only appears once there is more than one unit, when
/// it stops being the price already shown above.
class _SheetActions extends StatelessWidget {
  final int qty;
  final int maxQty;
  final bool canAdd;
  final bool loading;
  final double total;
  final ValueChanged<int> onQty;
  final VoidCallback onAdd;

  const _SheetActions({
    required this.qty,
    required this.maxQty,
    required this.canAdd,
    required this.loading,
    required this.total,
    required this.onQty,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.background,
        border: Border(
          top: BorderSide(color: FastGoColors.of(context).lineStrong),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Row(
        children: [
          if (canAdd) ...[
            Container(
              height: 52,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: FastGoColors.of(context).lineStrong),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _StepButton(
                    glyph: '−',
                    label: 'Quitar uno',
                    onTap: qty > 1 && !loading ? () => onQty(qty - 1) : null,
                  ),
                  SizedBox(
                    width: 24,
                    child: Text(
                      '$qty',
                      textAlign: TextAlign.center,
                      style: FastGoType.text(
                        16,
                        weight: FontWeight.w700,
                        tabular: true,
                        color: colors.text,
                      ),
                    ),
                  ),
                  _StepButton(
                    glyph: '+',
                    label: 'Agregar uno',
                    onTap: qty < maxQty && !loading
                        ? () => onQty(qty + 1)
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: FastGoPrimaryButton(
              label: canAdd ? 'Agregar al carrito' : 'No disponible',
              trailing: canAdd && qty > 1 ? FastGoUi.money(total) : null,
              loading: loading,
              onPressed: canAdd ? onAdd : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final String glyph;
  final String label;
  final VoidCallback? onTap;

  const _StepButton({required this.glyph, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 46,
          height: 50,
          child: Center(
            child: Text(
              glyph,
              style: FastGoType.text(
                22,
                color: FastGoColors.of(
                  context,
                ).text.withValues(alpha: onTap == null ? .35 : 1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

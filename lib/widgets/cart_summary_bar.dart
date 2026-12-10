import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/cart_provider.dart';
import '../screens/cart_screen.dart';
import 'fastgo_ui.dart';

/// Count and total of the cart the Carrito screen will open (the current
/// one, or the first saved one).
typedef CartSummary = ({int count, double total});

/// Bottom "Ver carrito" strip for pushed screens (Tienda, Ofertas,
/// Búsqueda). Slides in when the cart has something and stays out of the
/// way when it is empty. With [storeId] (and optional [branchId]) it only
/// counts that store/branch cart.
class CartSummaryBar extends StatelessWidget {
  final String? storeId;
  final String? branchId;

  const CartSummaryBar({super.key, this.storeId, this.branchId});

  static CartSummary summaryOf(
    CartProvider cart, {
    String? storeId,
    String? branchId,
  }) {
    final target = cart.findCart(storeId: storeId, branchId: branchId);
    if (target == null) return (count: 0, total: 0);
    final items = target['items'];
    final count =
        (target['item_count'] as num?)?.toInt() ??
        (items is List
            ? items.fold<int>(
                0,
                (sum, i) =>
                    sum + ((i is Map ? i['qty'] as num? : null)?.toInt() ?? 1),
              )
            : 0);
    return (
      count: count,
      total: FastGoUi.number(target['total'] ?? target['subtotal']),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Selector<CartProvider, CartSummary>(
      selector: (_, cart) =>
          summaryOf(cart, storeId: storeId, branchId: branchId),
      builder: (context, summary, _) {
        return AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          child: summary.count == 0
              ? const SizedBox(width: double.infinity)
              : FastGoBottomBar(
                  child: FastGoCartBar(
                    count: summary.count,
                    total: summary.total,
                    onTap: () {
                      final cart = context.read<CartProvider>();
                      final target = cart.findCart(
                        storeId: storeId,
                        branchId: branchId,
                      );
                      if (target != null) {
                        cart.selectCart(target);
                      }
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const CartScreen()),
                      );
                    },
                  ),
                ),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/cart_provider.dart';
import 'auth_gate.dart';

/// Adds a product to the cart via [CartProvider] and displays consistent
/// SnackBar feedback for success or failure.
///
/// Returns `true` when the item was added successfully.
Future<bool> addProductToCartWithFeedback(
  BuildContext context, {
  required String storeId,
  required String branchId,
  required String catalogItemId,
  required String branchCatalogItemId,
  required String productName,
  String? variantId,
  int qty = 1,
  String? notes,
  VoidCallback? onSuccessBeforeSnackBar,
}) async {
  if (!requireCustomerAuth(
    context,
    reason:
        'Inicia sesión para agregar productos a tu carrito y hacer tu pedido.',
  )) {
    return false;
  }
  final messenger = ScaffoldMessenger.of(context);

  try {
    await context.read<CartProvider>().addItem(
      storeId: storeId,
      branchId: branchId,
      catalogItemId: catalogItemId,
      branchCatalogItemId: branchCatalogItemId,
      variantId: variantId,
      qty: qty,
      notes: notes,
    );
    onSuccessBeforeSnackBar?.call();
    final label = productName.trim().isEmpty ? 'Producto' : productName.trim();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          qty > 1 ? '$qty × $label en tu carrito' : '$label está en tu carrito',
        ),
      ),
    );
    return true;
  } catch (e) {
    final reason = e.toString().replaceFirst('Exception: ', '').trim();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          reason.isEmpty || reason.length > 120
              ? 'No pudimos agregarlo. Intenta de nuevo.'
              : reason,
        ),
      ),
    );
    return false;
  }
}

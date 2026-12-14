import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../providers/auth_provider.dart';

/// Ensures a customer is authenticated before performing an account-bound
/// action (cart, checkout, favorites, addresses). In guest mode, prompts
/// cleanly to sign in and returns `false`.
bool requireCustomerAuth(
  BuildContext context, {
  String reason =
      'Inicia sesión o crea tu cuenta para guardar favoritos, direcciones y realizar pedidos.',
}) {
  AuthProvider? auth;
  try {
    auth = context.read<AuthProvider>();
  } on ProviderNotFoundException {
    return true;
  }
  if (auth.isLoggedIn) return true;

  showDialog<void>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      title: const Text('Inicia sesión para continuar'),
      content: Text(reason),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogCtx),
          child: const Text('Seguir explorando'),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.pop(dialogCtx);
            auth!.exitGuestMode();
            Navigator.of(context).popUntil((r) => r.isFirst);
          },
          child: const Text('Iniciar sesión'),
        ),
      ],
    ),
  );
  return false;
}

/// Shows an irreversible confirmation dialog before permanently deleting the
/// signed-in account (App Store Guideline 5.1.1(v)).
Future<bool> confirmDeleteAccountDialog(BuildContext context) async {
  final colors = FastGoColors.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      title: const Text('Eliminar cuenta'),
      content: const Text(
        'Esta acción eliminará permanentemente tu perfil, direcciones guardadas, favoritos y puntos FastGo. '
        'No se puede deshacer.\n\n¿Deseas continuar?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogCtx, false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogCtx, true),
          style: TextButton.styleFrom(foregroundColor: colors.cancelled),
          child: Text(
            'Eliminar permanentemente',
            style: FastGoType.text(
              14,
              weight: FontWeight.w700,
              color: colors.cancelled,
            ),
          ),
        ),
      ],
    ),
  );
  return confirmed == true;
}

import 'package:flutter/material.dart';

import '../core/app_colors.dart';

/// Single source of truth for how the 13 backend order statuses
/// (`order_status_type`) are labeled, colored, iconified, and mapped onto
/// the 4-step progress timeline shown on the order detail screen.
///
/// Statuses arrive as raw strings straight from the backend (REST responses
/// and the `order_status_changed` socket payload) — there are no model
/// classes in this app, so these are plain `String -> T` functions using
/// explicit switches, never substring matching.

/// Spanish label for a status. Falls back to the raw value for anything
/// unrecognized so the UI never shows a blank label.
String statusLabel(String status) {
  switch (status) {
    case 'created':
      return 'Recibido';
    case 'pending_store_acceptance':
      return 'Esperando confirmación';
    case 'accepted_by_store':
      return 'Confirmado por la tienda';
    case 'rejected_by_store':
      return 'Rechazado por la tienda';
    case 'preparing':
      return 'En preparación';
    case 'ready_for_pickup':
      return 'Listo para recoger';
    case 'rider_assigned':
      return 'Repartidor asignado';
    case 'picked_up':
      return 'Pedido recogido';
    case 'on_the_way':
      return 'En camino';
    case 'delivered':
      return 'Entregado';
    case 'cancelled':
      return 'Cancelado';
    case 'failed_delivery':
      return 'Entrega fallida';
    case 'returned_to_store':
      return 'Devuelto a la tienda';
    default:
      return status;
  }
}

/// Terminal failure states: the order will never progress further and the
/// UI must show a failure banner instead of the step timeline.
bool isTerminalFailure(String status) {
  switch (status) {
    case 'cancelled':
    case 'rejected_by_store':
    case 'returned_to_store':
      return true;
    default:
      return false;
  }
}

/// Terminal success state.
bool isTerminalSuccess(String status) => status == 'delivered';

/// `failed_delivery` is a problem state but NOT terminal — the rider may
/// still retry — so it's treated as a warning rather than a hard failure.
bool isRetryableFailure(String status) => status == 'failed_delivery';

/// Maps a status onto the 4-step progress bar (0-3).
///
/// Returns `null` for terminal-failure statuses (cancelled,
/// rejected_by_store, returned_to_store): those must NOT be rendered as a
/// step on the timeline at all — callers should show a failure banner
/// instead.
int? statusStep(String status) {
  switch (status) {
    case 'created':
    case 'pending_store_acceptance':
      return 0;
    case 'accepted_by_store':
    case 'preparing':
    case 'ready_for_pickup':
      return 1;
    case 'rider_assigned':
    case 'picked_up':
    case 'on_the_way':
    case 'failed_delivery':
      return 2;
    case 'delivered':
      return 3;
    case 'cancelled':
    case 'rejected_by_store':
    case 'returned_to_store':
      return null;
    default:
      return 0;
  }
}

/// Semantic color for a status badge/icon: green for delivered, red for a
/// terminal failure, orange for a retryable failed delivery, and the brand
/// primary color for anything still in progress.
Color statusColor(String status) {
  if (isTerminalSuccess(status)) return AppColors.accentGreen;
  if (isTerminalFailure(status)) return Colors.red;
  if (isRetryableFailure(status)) return Colors.orange;
  return AppColors.primary;
}

/// Semantic icon matching [statusColor].
IconData statusIcon(String status) {
  if (isTerminalSuccess(status)) return Icons.check_circle;
  if (isTerminalFailure(status)) return Icons.cancel;
  if (isRetryableFailure(status)) return Icons.warning_rounded;
  return Icons.schedule;
}

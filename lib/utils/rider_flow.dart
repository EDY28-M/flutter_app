import 'package:flutter/foundation.dart';

/// How a rider action reaches the backend.
enum RiderActionKind {
  /// `PATCH /rider/orders/:id/status` with [RiderAction.toStatus].
  status,

  /// `POST /rider/orders/:id/reject`: hand the order back to the pool.
  release,
}

/// One move a rider can make on an active delivery. Mirrors the rider rows
/// of BackendAdminweb's `ORDER_STATUS_TRANSITIONS`, which stays the source
/// of truth: the backend rejects anything not in its table.
@immutable
class RiderAction {
  const RiderAction({
    required this.label,
    required this.kind,
    this.toStatus,
    this.primary = false,
    this.confirmTitle,
    this.confirmBody,
  });

  final String label;
  final RiderActionKind kind;
  final String? toStatus;

  /// The single forward move, rendered as the slide-to-confirm control.
  final bool primary;

  /// Disruptive moves ask before running.
  final String? confirmTitle;
  final String? confirmBody;

  bool get needsConfirmation => confirmTitle != null;
}

const _release = RiderAction(
  label: 'Soltar pedido',
  kind: RiderActionKind.release,
  confirmTitle: '¿Soltar este pedido?',
  confirmBody: 'Volverá a la bolsa para que otro repartidor lo tome.',
);

const _returnToStore = RiderAction(
  label: 'Devolver a la tienda',
  kind: RiderActionKind.status,
  toStatus: 'returned_to_store',
  confirmTitle: '¿Devolver el pedido a la tienda?',
  confirmBody: 'El pedido se cerrará como devuelto. Esta acción no se deshace.',
);

/// Actions for [status], primary first. Empty for statuses the rider can't
/// move (terminal, or not yet theirs).
List<RiderAction> riderActionsFor(String status) {
  switch (status) {
    case 'rider_assigned':
      return const [
        RiderAction(
          label: 'Recogí el pedido',
          kind: RiderActionKind.status,
          toStatus: 'picked_up',
          primary: true,
        ),
        _release,
      ];
    case 'picked_up':
      return const [
        RiderAction(
          label: 'Salir a entregar',
          kind: RiderActionKind.status,
          toStatus: 'on_the_way',
          primary: true,
        ),
      ];
    case 'on_the_way':
      return const [
        RiderAction(
          label: 'Pedido entregado',
          kind: RiderActionKind.status,
          toStatus: 'delivered',
          primary: true,
        ),
        RiderAction(
          label: 'No pude entregar',
          kind: RiderActionKind.status,
          toStatus: 'failed_delivery',
          confirmTitle: '¿Marcar entrega fallida?',
          confirmBody:
              'Podrás reintentar la entrega o devolver el pedido a la tienda.',
        ),
        _returnToStore,
      ];
    case 'failed_delivery':
      return const [
        RiderAction(
          label: 'Reintentar entrega',
          kind: RiderActionKind.status,
          toStatus: 'on_the_way',
          primary: true,
        ),
        _returnToStore,
      ];
    default:
      return const [];
  }
}

/// The four legs of a trip shown on the delivery stepper.
const riderStageLabels = ['Asignado', 'Recogido', 'En camino', 'Entregado'];

/// Index into [riderStageLabels] reached by [status] (0-3).
int riderStageIndex(String status) {
  switch (status) {
    case 'picked_up':
      return 1;
    case 'on_the_way':
    case 'failed_delivery':
      return 2;
    case 'delivered':
      return 3;
    default:
      return 0;
  }
}

/// Short, imperative headline for the rider's current leg.
String riderLegTitle(String status) {
  switch (status) {
    case 'rider_assigned':
      return 'Ve a recoger el pedido';
    case 'picked_up':
      return 'Pedido en tus manos';
    case 'on_the_way':
      return 'Llévalo al cliente';
    case 'failed_delivery':
      return 'Entrega pendiente';
    default:
      return 'Entrega';
  }
}

/// Availability the backend should hold for an online rider: busy while
/// carrying deliveries, available otherwise.
String riderAvailabilityState({
  required bool online,
  required bool hasActiveDeliveries,
}) {
  if (!online) return 'offline';
  return hasActiveDeliveries ? 'busy' : 'available';
}

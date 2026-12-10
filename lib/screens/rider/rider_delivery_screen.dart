import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/fastgo_colors.dart';
import '../../models/rider_models.dart';
import '../../providers/rider_dispatch_provider.dart';
import '../../services/delivery_eta_calculator.dart';
import '../../services/geo_service.dart';
import '../../services/rider_location_tracker.dart';
import '../../utils/rider_flow.dart';
import '../../widgets/fastgo_ui.dart';
import '../../widgets/live_order_map.dart';
import '../../widgets/rider/rider_widgets.dart';
import '../../widgets/rider/slide_to_confirm.dart';
import '../../widgets/rider/rider_type.dart';

/// One active delivery, end to end: live street route on a full-screen map,
/// the current stop with call shortcuts, what to collect, and a
/// slide-to-confirm control for the next step.
class RiderDeliveryScreen extends StatefulWidget {
  const RiderDeliveryScreen({super.key, required this.orderId});

  final String orderId;

  @override
  State<RiderDeliveryScreen> createState() => _RiderDeliveryScreenState();
}

class _RiderDeliveryScreenState extends State<RiderDeliveryScreen> {
  final ValueNotifier<DeliveryTelemetry?> _telemetry = ValueNotifier(null);
  RiderOrder? _lastOrder;
  bool _routeSettled = false;
  bool _closing = false;
  Animation<double>? _routeAnimation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_routeSettled) return;
    // Mount the native map only after the push transition: a PlatformView
    // created mid-animation drops frames on both platforms.
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.status == AnimationStatus.completed) {
      _detachRouteAnimation();
      _routeSettled = true;
    } else if (!identical(_routeAnimation, animation)) {
      _detachRouteAnimation();
      _routeAnimation = animation..addStatusListener(_onRouteStatus);
    }
  }

  void _onRouteStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _detachRouteAnimation();
    if (mounted && !_routeSettled) setState(() => _routeSettled = true);
  }

  void _detachRouteAnimation() {
    _routeAnimation?.removeStatusListener(_onRouteStatus);
    _routeAnimation = null;
  }

  @override
  void dispose() {
    _detachRouteAnimation();
    _telemetry.dispose();
    super.dispose();
  }

  Future<void> _perform(RiderOrder order, RiderAction action) async {
    if (action.needsConfirmation && !await _confirm(action)) return;
    if (!mounted) return;
    final dispatch = context.read<RiderDispatchProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final finishes =
        action.kind == RiderActionKind.release ||
        action.toStatus == 'delivered' ||
        action.toStatus == 'returned_to_store';
    if (finishes) _closing = true;

    final ok = await dispatch.perform(order, action);
    if (!mounted) return;
    if (!ok) {
      _closing = false;
      messenger.showSnackBar(
        SnackBar(
          content: Text(dispatch.error ?? 'No se pudo completar la acción'),
        ),
      );
      return;
    }
    if (action.toStatus == 'delivered') {
      unawaited(HapticFeedback.heavyImpact());
      if (!mounted) return;
      await _showDeliveredReceipt(context, order);
      if (navigator.mounted) navigator.pop();
    } else if (finishes) {
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            action.kind == RiderActionKind.release
                ? 'Pedido devuelto a la bolsa'
                : 'Pedido marcado como devuelto a la tienda',
          ),
        ),
      );
    }
  }

  Future<bool> _confirm(RiderAction action) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(action.confirmTitle!),
        content: action.confirmBody == null ? null : Text(action.confirmBody!),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action.label),
          ),
        ],
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final live = context.select<RiderDispatchProvider, RiderOrder?>(
      (d) => d.activeById(widget.orderId),
    );
    if (live != null) _lastOrder = live;
    final order = live ?? _lastOrder;
    final colors = FastGoColors.of(context);

    if (order == null) {
      return Scaffold(
        backgroundColor: colors.background,
        body: SafeArea(
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FastGoBackButton(),
                ),
              ),
              Expanded(
                child: FastGoEmptyState(
                  icon: LucideIcons.package,
                  title: 'Esta entrega ya no está activa',
                  message: 'Puede que se haya completado o reasignado.',
                ),
              ),
            ],
          ),
        ),
      );
    }

    final busy = context.select<RiderDispatchProvider, bool>(
      (d) => d.isBusy(order.id),
    );
    final actions = riderActionsFor(order.status);
    final primary = actions.where((a) => a.primary).firstOrNull;
    final secondary = actions.where((a) => !a.primary).toList();
    final topInset = MediaQuery.paddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: colors.background,
        body: Stack(
          children: [
            Positioned.fill(child: _buildMap(order)),
            Positioned(
              top: topInset + 8,
              left: 8,
              right: 12,
              child: Row(
                children: [
                  const FastGoBackButton(floating: true),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _TelemetryPill(
                      telemetry: _telemetry,
                      toStore: order.headsToStore,
                    ),
                  ),
                ],
              ),
            ),
            DraggableScrollableSheet(
              initialChildSize: 0.46,
              minChildSize: 0.24,
              maxChildSize: 0.9,
              snap: true,
              snapSizes: const [0.46],
              builder: (context, scroll) => _DeliverySheet(
                order: order,
                scrollController: scroll,
                secondary: secondary,
                busy: busy || _closing,
                onAction: (action) => _perform(order, action),
              ),
            ),
          ],
        ),
        bottomNavigationBar: primary == null
            ? null
            : Container(
                decoration: BoxDecoration(
                  color: colors.surfaceRaised,
                  border: Border(top: BorderSide(color: colors.line)),
                ),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: SafeArea(
                  top: false,
                  child: SlideToConfirm(
                    key: ValueKey('${order.id}_${order.status}'),
                    label: primary.label,
                    busy: busy || _closing,
                    color: primary.toStatus == 'delivered'
                        ? colors.delivered
                        : colors.accent,
                    onConfirmed: () => _perform(order, primary),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildMap(RiderOrder order) {
    final colors = FastGoColors.of(context);
    if (!_routeSettled) {
      return ColoredBox(
        color: colors.background,
        child: const Center(child: FastGoLoading()),
      );
    }
    final tracker = context.read<RiderDispatchProvider>().tracker;
    final sheetTop = MediaQuery.sizeOf(context).height * 0.46;
    // Only the map listens to GPS ticks; the sheet and actions never rebuild.
    return RepaintBoundary(
      child: ValueListenableBuilder<RiderFix?>(
        valueListenable: tracker.fix,
        builder: (context, fix, _) => LiveOrderMap(
          key: ValueKey('rider_map_${order.id}'),
          order: order.toLiveMapOrder(riderLocation: fix?.toLiveJson()),
          showHud: false,
          destinationLabel: 'Cliente',
          mapStyleUrl: GeoService.riderStyle,
          hudBottomInset: sheetTop,
          controlsTopInset: MediaQuery.paddingOf(context).top + 64,
          onTelemetryChanged: (next) => _telemetry.value = next,
        ),
      ),
    );
  }
}

class _TelemetryPill extends StatelessWidget {
  const _TelemetryPill({required this.telemetry, required this.toStore});

  final ValueListenable<DeliveryTelemetry?> telemetry;
  final bool toStore;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return ValueListenableBuilder<DeliveryTelemetry?>(
      valueListenable: telemetry,
      builder: (context, t, _) {
        final target = toStore ? 'a la tienda' : 'al cliente';
        final text = t == null
            ? 'Calculando ruta $target…'
            : '${t.formattedDistance} · ${t.formattedEta} $target';
        return Semantics(
          liveRegion: true,
          label: text,
          excludeSemantics: true,
          child: Container(
            height: 48,
            padding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
            decoration: BoxDecoration(
              color: FastGoColors.gradientBottom,
              borderRadius: BorderRadius.circular(24),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x24000000),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colors.discount,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    toStore ? LucideIcons.store : LucideIcons.navigation,
                    size: 17,
                    color: colors.onDiscount,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RiderType.text(
                      14.5,
                      weight: FontWeight.w800,
                      tabular: true,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DeliverySheet extends StatelessWidget {
  const _DeliverySheet({
    required this.order,
    required this.scrollController,
    required this.secondary,
    required this.busy,
    required this.onAction,
  });

  final RiderOrder order;
  final ScrollController scrollController;
  final List<RiderAction> secondary;
  final bool busy;
  final ValueChanged<RiderAction> onAction;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final pad = FastGoUi.pagePadding(context);
    final toStore = order.headsToStore;
    final warn = order.status == 'failed_delivery';

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceRaised,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: colors.lineStrong)),
      ),
      child: ListView(
        controller: scrollController,
        padding: EdgeInsets.fromLTRB(pad.left, 10, pad.right, 24),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colors.lineStrong,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  riderLegTitle(order.status),
                  style: RiderType.title(
                    22,
                    color: warn ? colors.cancelled : colors.text,
                  ),
                ),
              ),
              Text(
                '#${order.code}',
                style: RiderType.text(
                  12,
                  weight: FontWeight.w600,
                  tabular: true,
                  color: colors.textTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          RiderStageTrack(status: order.status),
          const SizedBox(height: 18),
          if (order.collectsCash) ...[
            CashBadge(amount: FastGoUi.money(order.totalAmount)),
            const SizedBox(height: 14),
          ],
          _StopCard(
            label: toStore ? 'Recoge en' : 'Entrega a',
            icon: toStore ? LucideIcons.store : LucideIcons.userRound,
            title: toStore
                ? order.storeName
                : (order.customerName ?? 'Cliente'),
            lines: toStore
                ? [order.branchName, order.pickupAddress, order.pickupReference]
                : [
                    order.dropAddress,
                    order.dropAddressExtra,
                    order.dropArea.isEmpty ? null : order.dropArea,
                    order.dropReference == null
                        ? null
                        : 'Ref: ${order.dropReference}',
                  ],
            phone: toStore ? order.branchPhone : order.customerPhone,
            callLabel: toStore ? 'Llamar a la tienda' : 'Llamar al cliente',
          ),
          if (!toStore) ...[
            const SizedBox(height: 10),
            _MiniStop(text: 'Recogido en ${order.storeName}'),
          ],
          if (order.notes != null) ...[
            const SizedBox(height: 14),
            _NoteBox(text: order.notes!),
          ],
          if (order.items.isNotEmpty) ...[
            const SizedBox(height: 22),
            RiderSectionLabel(
              toStore ? 'Verifica al recoger' : 'Productos',
              trailing: '${order.itemsCount}',
            ),
            RiderCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (var i = 0; i < order.items.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        thickness: 1,
                        indent: 62,
                        color: colors.line,
                      ),
                    _ItemRow(item: order.items[i]),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          _EarningsRow(order: order),
          if (secondary.isNotEmpty) ...[
            const SizedBox(height: 22),
            const RiderSectionLabel('¿Algún problema?'),
            RiderCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < secondary.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        thickness: 1,
                        indent: 62,
                        color: colors.line,
                      ),
                    _ProblemRow(
                      action: secondary[i],
                      icon: _iconFor(secondary[i]),
                      enabled: !busy,
                      onTap: () => onAction(secondary[i]),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  static IconData _iconFor(RiderAction action) {
    if (action.kind == RiderActionKind.release) return LucideIcons.undo2;
    return switch (action.toStatus) {
      'failed_delivery' => LucideIcons.triangleAlert,
      'returned_to_store' => LucideIcons.cornerUpLeft,
      _ => LucideIcons.ellipsis,
    };
  }
}

/// Secondary, disruptive step ("No pude entregar", "Devolver a la tienda")
/// as a settings-style row.
class _ProblemRow extends StatelessWidget {
  const _ProblemRow({
    required this.action,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final RiderAction action;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final ink = enabled ? colors.cancelled : colors.textTertiary;
    return FastGoPressable(
      semanticLabel: action.label,
      onTap: enabled ? onTap : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            RiderIconTile(icon: icon, color: ink),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                action.label,
                style: RiderType.text(15, weight: FontWeight.w600, color: ink),
              ),
            ),
            Icon(LucideIcons.chevronRight, size: 18, color: colors.lineStrong),
          ],
        ),
      ),
    );
  }
}

class _StopCard extends StatelessWidget {
  const _StopCard({
    required this.label,
    required this.icon,
    required this.title,
    required this.lines,
    required this.callLabel,
    this.phone,
  });

  final String label;
  final IconData icon;
  final String title;
  final List<String?> lines;
  final String? phone;
  final String callLabel;

  Future<void> _call(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final uri = Uri(scheme: 'tel', path: phone);
    if (!await launchUrl(uri)) {
      messenger.showSnackBar(
        SnackBar(content: Text('No se pudo llamar a $phone')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final details = lines.whereType<String>().where((l) => l.isNotEmpty);
    return RiderCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RiderIconTile(icon: icon),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: RiderType.text(12, color: colors.textSecondary),
                      ),
                      Text(
                        title,
                        style: RiderType.text(
                          16,
                          weight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                      for (final line in details)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            line,
                            style: RiderType.text(
                              14,
                              color: colors.textSecondary,
                              height: 1.3,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (phone != null) ...[
            Divider(height: 1, thickness: 1, color: colors.line),
            FastGoPressable(
              semanticLabel: callLabel,
              onTap: () => _call(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 34,
                      child: Icon(
                        LucideIcons.phone,
                        size: 20,
                        color: colors.accentText,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        callLabel,
                        style: RiderType.text(
                          15,
                          weight: FontWeight.w600,
                          color: colors.accentText,
                        ),
                      ),
                    ),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 18,
                      color: colors.lineStrong,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniStop extends StatelessWidget {
  const _MiniStop({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: [
          Icon(LucideIcons.circleCheck, size: 16, color: colors.delivered),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: RiderType.text(13, color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoteBox extends StatelessWidget {
  const _NoteBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return RiderCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.stickyNote, size: 18, color: colors.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: RiderType.text(14, color: colors.text, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});

  final RiderOrderItem item;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 34,
            child: Text(
              '${item.qty}×',
              style: RiderType.text(
                14,
                weight: FontWeight.w700,
                tabular: true,
                color: colors.accentText,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.variant == null
                      ? item.name
                      : '${item.name} · ${item.variant}',
                  style: RiderType.text(
                    14,
                    weight: FontWeight.w500,
                    color: colors.text,
                  ),
                ),
                if (item.notes != null)
                  Text(
                    item.notes!,
                    style: RiderType.text(12, color: colors.textSecondary),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EarningsRow extends StatelessWidget {
  const _EarningsRow({required this.order});

  final RiderOrder order;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return RiderCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ganas en este viaje',
                  style: RiderType.text(
                    14,
                    weight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
                Text(
                  [
                    order.tip > 0
                        ? 'Envío ${FastGoUi.money(order.deliveryFee)} + '
                              'propina ${FastGoUi.money(order.tip)}'
                        : 'Tarifa de envío',
                    ?order.paymentMethodName,
                  ].join(' · '),
                  style: RiderType.text(12, color: colors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            FastGoUi.money(order.tripEarnings),
            style: RiderType.text(
              18,
              weight: FontWeight.w700,
              tabular: true,
              color: colors.text,
            ),
          ),
        ],
      ),
    );
  }
}

/// Plain confirmation once the drop-off is recorded, with what the trip
/// added to the rider's day.
Future<void> _showDeliveredReceipt(BuildContext context, RiderOrder order) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final colors = FastGoColors.of(dialogContext);
      return Dialog(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: RiderIconTile(
                  icon: LucideIcons.check,
                  color: colors.delivered,
                  size: 44,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Entrega completada',
                style: RiderType.title(22, color: colors.text),
              ),
              const SizedBox(height: 4),
              Text(
                '${order.storeName} · #${order.code}',
                style: RiderType.text(13, color: colors.textSecondary),
              ),
              const SizedBox(height: 18),
              Divider(height: 1, thickness: 1, color: colors.line),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Sumaste a tu día',
                      style: RiderType.text(14, color: colors.textSecondary),
                    ),
                  ),
                  Text(
                    '+${FastGoUi.money(order.tripEarnings)}',
                    style: RiderType.text(
                      18,
                      weight: FontWeight.w700,
                      tabular: true,
                      color: colors.delivered,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              RiderButton(
                label: 'Seguir repartiendo',
                onPressed: () => Navigator.pop(dialogContext),
              ),
            ],
          ),
        ),
      );
    },
  );
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lottie/lottie.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:ticketcher/ticketcher.dart';

import '../core/app_theme.dart';
import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';
import '../providers/auth_provider.dart';
import '../providers/orders_provider.dart';
import '../services/delivery_eta_calculator.dart';
import '../services/geo_service.dart';
import '../services/order_service.dart';
import '../services/socket_service.dart';
import '../utils/order_status.dart';
import '../widgets/live_order_map.dart';
import '../widgets/live_route_preview.dart';
import '../widgets/order_review_card.dart';
import '../widgets/fastgo_ui.dart';
import '../widgets/order_route_strip.dart';
import '../widgets/join_prompt.dart';
import 'store_catalog_screen.dart';

Color _statusInk(BuildContext context, String status) {
  final colors = FastGoColors.of(context);
  if (isTerminalSuccess(status)) return colors.delivered;
  if (isTerminalFailure(status) || isRetryableFailure(status)) {
    return colors.cancelled;
  }
  return colors.accentText;
}

void _shopAgain(BuildContext context, Map<String, dynamic> order) {
  final storeId = _text(order['store_id']);
  final branchId = _text(order['branch_id']);
  if (storeId == null || branchId == null || order['can_reorder'] != true) {
    return;
  }
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => StoreCatalogScreen(
        storeId: storeId,
        branchId: branchId,
        storeName: _text(order['store_name']) ?? 'Tienda',
      ),
    ),
  );
}

String? _text(dynamic value) {
  if (value == null) return null;
  final text = '$value'.trim();
  return text.isEmpty ? null : text;
}

int _itemCount(Map<String, dynamic> order) {
  final count = order['item_count'];
  if (count is num) return count.toInt();
  final items = order['items'];
  if (items is! List) return 0;
  return items.fold<int>(
    0,
    (sum, i) => sum + ((i is Map ? i['qty'] as num? : null)?.toInt() ?? 1),
  );
}

/// "12 sept, 19:40" from an ISO date, in the phone's time zone.
String? _shortDate(dynamic raw) {
  final parsed = raw is String ? DateTime.tryParse(raw) : null;
  if (parsed == null) return null;
  const months = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sept',
    'oct',
    'nov',
    'dic',
  ];
  final d = parsed.toLocal();
  final hh = d.hour.toString().padLeft(2, '0');
  final mm = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${months[d.month - 1]}, $hh:$mm';
}

/// Store logo when the order carries one, otherwise the store initials on
/// an orange tile.
class _StoreTile extends StatelessWidget {
  final Map<String, dynamic> order;
  final double size;
  final double radius;

  const _StoreTile({
    required this.order,
    this.size = 52,
    this.radius = AppRadius.md,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final name = _text(order['store_name']) ?? 'Tienda';
    final logo = _text(order['store_logo_url'] ?? order['store_image_url']);
    if (logo != null) {
      return FastGoImage(
        url: logo,
        width: size,
        height: size,
        borderRadius: BorderRadius.circular(radius),
        semanticLabel: name,
      );
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.accent,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Text(
        FastGoUi.initials(name),
        style: FastGoType.shopDisplay(size * .36, color: colors.onAccent),
      ),
    );
  }
}

// ─────────────────────────────── Pedidos ───────────────────────────────

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    // The provider is shared app-wide (see main.dart), so a previous tab
    // visit or the checkout flow may have already loaded it — only fetch
    // here if nothing has been loaded yet.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      bool isLoggedIn = true;
      try {
        isLoggedIn = context.read<AuthProvider>().isLoggedIn;
      } on ProviderNotFoundException {
        isLoggedIn = true;
      }
      if (!isLoggedIn) return;
      final provider = context.read<OrdersProvider>();
      if (!provider.hasLoaded) provider.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return _buildOrders(context);
  }

  Widget _buildOrders(BuildContext context) {
    final padding = FastGoUi.pagePadding(context);
    final colors = FastGoColors.of(context);
    AuthProvider? auth;
    try {
      auth = context.watch<AuthProvider>();
    } on ProviderNotFoundException {
      auth = null;
    }
    final isGuest = auth != null && !auth.isLoggedIn;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        bottom: false,
        child: isGuest
            ? Padding(
                padding: EdgeInsets.fromLTRB(
                  padding.left,
                  20,
                  padding.right,
                  24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const FastGoPageTitle('Pedidos', size: 28),
                    const Spacer(),
                    Icon(
                      LucideIcons.receiptText,
                      size: 46,
                      color: colors.accentText,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Inicia sesión para ver tus pedidos',
                      textAlign: TextAlign.center,
                      style: FastGoType.shopDisplay(22, color: colors.text),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Aquí podrás seguir tus entregas en vivo y revisar tu historial de compras.',
                      textAlign: TextAlign.center,
                      style: FastGoType.text(14, color: colors.textSecondary),
                    ),
                    const SizedBox(height: 22),
                    FastGoPrimaryButton(
                      label: 'Iniciar sesión',
                      onPressed: () => JoinPrompt.show(context),
                    ),
                    const Spacer(),
                  ],
                ),
              )
            : Column(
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
                    )
                  else
                    const SizedBox(height: 20),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      padding.left,
                      0,
                      padding.right,
                      14,
                    ),
                    child: const FastGoPageTitle('Pedidos', size: 28),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      padding.left,
                      0,
                      padding.right,
                      4,
                    ),
                    child: Selector<OrdersProvider, int>(
                      selector: (_, p) => p.active.length,
                      builder: (_, activeCount, _) => _OrdersSegmentedTabs(
                        selected: _tab,
                        activeCount: activeCount,
                        onChanged: (i) => setState(() => _tab = i),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Selector<OrdersProvider, bool>(
                      selector: (_, p) => p.isLoading && !p.hasLoaded,
                      builder: (context, showInitialLoader, _) {
                        if (showInitialLoader) return const FastGoLoading();
                        Future<void> onRefresh() =>
                            context.read<OrdersProvider>().load(silent: true);
                        return IndexedStack(
                          index: _tab,
                          children: [
                            TickerMode(
                              enabled: _tab == 0,
                              child: _ActiveOrdersTab(
                                key: const ValueKey('active_tab'),
                                onRefresh: onRefresh,
                                onVerHistorial: () => setState(() => _tab = 1),
                              ),
                            ),
                            TickerMode(
                              enabled: _tab == 1,
                              child:
                                  Selector<
                                    OrdersProvider,
                                    ({
                                      List<Map<String, dynamic>> history,
                                      String? lastError,
                                    })
                                  >(
                                    key: const ValueKey('history'),
                                    selector: (_, p) => (
                                      history: p.history,
                                      lastError: p.lastError,
                                    ),
                                    builder: (_, data, _) => _OrdersList(
                                      orders: data.history,
                                      lastError: data.lastError,
                                      emptyTitle: 'Aún no hay pedidos',
                                      emptyMessage:
                                          'Tus pedidos entregados y cancelados aparecerán aquí.',
                                      onRefresh: onRefresh,
                                      itemBuilder: (order) =>
                                          _HistoryRow(order: order),
                                      spacing: 0,
                                    ),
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
    );
  }
}

class _OrdersSegmentedTabs extends StatelessWidget {
  const _OrdersSegmentedTabs({
    required this.selected,
    required this.activeCount,
    required this.onChanged,
  });

  final int selected;
  final int activeCount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentTabItem(
              label: 'En curso',
              badgeCount: activeCount,
              selected: selected == 0,
              onTap: () => onChanged(0),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _SegmentTabItem(
              label: 'Historial',
              selected: selected == 1,
              onTap: () => onChanged(1),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentTabItem extends StatelessWidget {
  const _SegmentTabItem({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? colors.surfaceRaised : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x14241B17),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: FastGoType.text(
                  14,
                  weight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? colors.text : colors.textSecondary,
                ),
              ),
              if (badgeCount > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? colors.accent
                        : colors.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: FastGoType.text(
                      11,
                      weight: FontWeight.w700,
                      tabular: true,
                      color: selected ? colors.onAccent : colors.accentText,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveOrdersTab extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final VoidCallback onVerHistorial;

  const _ActiveOrdersTab({
    super.key,
    required this.onRefresh,
    required this.onVerHistorial,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final padding = FastGoUi.pagePadding(context);
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: colors.accent,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(padding.left, 16, padding.right, 132),
        children: [
          Selector<OrdersProvider, String?>(
            selector: (_, p) => p.lastError,
            builder: (_, lastError, _) {
              if (lastError == null) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No se pudieron actualizar tus pedidos.',
                    style: FastGoType.text(14, color: colors.textSecondary),
                  ),
                  TextButton(
                    onPressed: onRefresh,
                    child: const Text('Reintentar'),
                  ),
                ],
              );
            },
          ),
          Selector<OrdersProvider, ({List<String> ids, bool hasError})>(
            selector: (_, p) => (
              ids: [
                for (var i = 0; i < p.active.length; i++)
                  '${p.active[i]['id'] ?? i}',
              ],
              hasError: p.lastError != null,
            ),
            shouldRebuild: (prev, next) =>
                prev.hasError != next.hasError ||
                !listEquals(prev.ids, next.ids),
            builder: (_, slice, _) {
              if (slice.ids.isNotEmpty) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < slice.ids.length; i++)
                      _ActiveOrderCardSlice(
                        key: ValueKey(slice.ids[i]),
                        orderId: slice.ids[i],
                        fallbackIndex: i,
                      ),
                    const SizedBox(height: 8),
                  ],
                );
              }
              if (slice.hasError) return const SizedBox.shrink();
              return Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 24,
                  horizontal: 16,
                ),
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: colors.surfaceRaised,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.line),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.two_wheeler_rounded,
                      size: 40,
                      color: colors.textSecondary,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Nada en camino',
                      style: FastGoType.shopDisplay(18, color: colors.text),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Cuando hagas un pedido, lo sigues desde aquí.',
                      textAlign: TextAlign.center,
                      style: FastGoType.text(13, color: colors.textSecondary),
                    ),
                  ],
                ),
              );
            },
          ),
          Selector<OrdersProvider, List<Map<String, dynamic>>>(
            selector: (_, p) => p.history,
            builder: (_, historyOrders, _) {
              if (historyOrders.isEmpty) return const SizedBox.shrink();
              return _ReorderSection(
                onVerHistorial: onVerHistorial,
                historyOrders: historyOrders,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ActiveOrderCardSlice extends StatelessWidget {
  const _ActiveOrderCardSlice({
    super.key,
    required this.orderId,
    required this.fallbackIndex,
  });

  final String orderId;
  final int fallbackIndex;

  @override
  Widget build(BuildContext context) {
    return Selector<OrdersProvider, Map<String, dynamic>?>(
      selector: (_, p) {
        for (var i = 0; i < p.active.length; i++) {
          final order = p.active[i];
          if ('${order['id'] ?? i}' == orderId) return order;
        }
        return fallbackIndex < p.active.length ? p.active[fallbackIndex] : null;
      },
      builder: (_, order, _) {
        if (order == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: _ActiveOrderCard(order: order),
        );
      },
    );
  }
}

class _ReorderSection extends StatelessWidget {
  final VoidCallback onVerHistorial;
  final List<Map<String, dynamic>> historyOrders;

  const _ReorderSection({
    required this.onVerHistorial,
    required this.historyOrders,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final items = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final order in historyOrders) {
      if (order['status'] != 'delivered' ||
          order['can_reorder'] != true ||
          !seen.add('${order['store_id']}:${order['branch_id']}')) {
        continue;
      }
      final storeName = _text(order['store_name']) ?? 'Tienda';
      final storeImage = _text(
        order['store_logo_url'] ?? order['store_image_url'],
      );
      final orderItems = order['items'];
      String itemName = 'Pedido anterior';
      if (orderItems is List &&
          orderItems.isNotEmpty &&
          orderItems.first is Map) {
        itemName = orderItems.first['name'] as String? ?? 'Pedido';
      }
      items.add({
        'store': storeName,
        'name': itemName,
        'image': storeImage,
        'order': order,
      });
      if (items.length >= 2) break;
    }

    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              'Pedir de nuevo',
              style: FastGoType.shopDisplay(
                19,
                color: colors.text,
                tracking: -0.02,
              ),
            ),
            TextButton(
              onPressed: onVerHistorial,
              style: TextButton.styleFrom(
                foregroundColor: colors.accentText,
                padding: EdgeInsets.zero,
                textStyle: FastGoType.text(14, weight: FontWeight.w600),
              ),
              child: const Text('Ver historial'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: colors.surfaceRaised,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: colors.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 108,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Container(
                              color: colors.surface,
                              child: items[i]['image'] != null
                                  ? (items[i]['image'].toString().startsWith(
                                          'assets/',
                                        )
                                        ? Image.asset(
                                            items[i]['image'],
                                            cacheWidth:
                                                ((MediaQuery.sizeOf(
                                                              context,
                                                            ).width /
                                                            2) *
                                                        MediaQuery.devicePixelRatioOf(
                                                          context,
                                                        ))
                                                    .round()
                                                    .clamp(1, 800),
                                            fit: BoxFit.cover,
                                          )
                                        : FastGoImage(
                                            url: items[i]['image'],
                                            width: double.infinity,
                                            height: 108,
                                            borderRadius: BorderRadius.zero,
                                            semanticLabel: items[i]['store'],
                                          ))
                                  : Icon(
                                      Icons.storefront_outlined,
                                      size: 36,
                                      color: colors.textSecondary,
                                    ),
                            ),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0x00000000),
                                    Color(0x8A1C1410),
                                  ],
                                  stops: [0.42, 1.0],
                                ),
                              ),
                            ),
                            Positioned(
                              left: 8,
                              right: 8,
                              bottom: 8,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.surfaceRaised.withValues(
                                      alpha: 0.94,
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    items[i]['store'],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: FastGoType.text(
                                      11,
                                      weight: FontWeight.w700,
                                      color: colors.text,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              height: 38,
                              child: Text(
                                items[i]['name'],
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: FastGoType.text(
                                  14,
                                  weight: FontWeight.w600,
                                  height: 1.3,
                                  color: colors.text,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            FastGoPressable(
                              semanticLabel:
                                  'Pedir de nuevo en ${items[i]['store']}',
                              onTap: () => _shopAgain(
                                context,
                                items[i]['order'] as Map<String, dynamic>,
                              ),
                              child: Container(
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: colors.accent.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.add_rounded,
                                      size: 16,
                                      color: colors.accentText,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        'Pedir de nuevo',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: FastGoType.text(
                                          13,
                                          weight: FontWeight.w700,
                                          color: colors.accentText,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (items.length == 1) const Expanded(child: SizedBox()),
          ],
        ),
      ],
    );
  }
}

class _OrdersList extends StatelessWidget {
  final List<Map<String, dynamic>> orders;
  final String? lastError;
  final String emptyTitle;
  final String emptyMessage;
  final Future<void> Function() onRefresh;
  final Widget Function(Map<String, dynamic> order) itemBuilder;
  final double spacing;

  const _OrdersList({
    required this.orders,
    required this.lastError,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.onRefresh,
    required this.itemBuilder,
    this.spacing = 12,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final padding = FastGoUi.pagePadding(context);
    if (orders.isEmpty) {
      // Always scrollable, so pull-to-refresh works on an empty list too.
      return RefreshIndicator(
        onRefresh: onRefresh,
        color: colors.accent,
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: FastGoEmptyState(
                  icon: Icons.receipt_long_rounded,
                  title: lastError != null
                      ? 'No cargaron tus pedidos'
                      : emptyTitle,
                  message: lastError ?? emptyMessage,
                  onRetry: lastError != null ? onRefresh : null,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: colors.accent,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(padding.left, 16, padding.right, 132),
        itemCount: orders.length,
        separatorBuilder: (_, _) => SizedBox(height: spacing),
        itemBuilder: (_, i) => KeyedSubtree(
          key: ValueKey(orders[i]['id'] ?? i),
          child: itemBuilder(orders[i]),
        ),
      ),
    );
  }
}

void _openOrder(BuildContext context, Map<String, dynamic> order) {
  final id = order['id'];
  if (id == null) return;
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => OrderDetailScreen(orderId: '$id', initialOrder: order),
    ),
  );
}

class _ActiveOrderCard extends StatefulWidget {
  final Map<String, dynamic> order;

  const _ActiveOrderCard({required this.order});

  @override
  State<_ActiveOrderCard> createState() => _ActiveOrderCardState();
}

class _ActiveOrderCardState extends State<_ActiveOrderCard> {
  DeliveryTelemetry? _liveTelemetry;

  void _openDetail() => _openOrder(context, widget.order);

  bool get _hasCoordinates {
    final o = widget.order;
    return GeoService.point(o['store_location']) != null ||
        GeoService.point(o['delivery_location']) != null ||
        GeoService.point(o['rider_location']) != null;
  }

  // Copy is tied to backend statuses, not the animation's visual progress.
  ({String label, String title, String description}) _editorialState(
    String status,
    String storeName,
    String? riderName,
  ) {
    switch (status) {
      case 'created':
      case 'pending_store_acceptance':
        return (
          label: 'Pedido recibido',
          title: 'Esperando confirmación',
          description: 'Te avisaremos cuando $storeName confirme tu pedido.',
        );
      case 'accepted_by_store':
        return (
          label: 'Pedido confirmado',
          title: 'Tu pedido está en marcha.',
          description: '$storeName confirmó tu pedido.',
        );
      case 'preparing':
        return (
          label: 'En preparación',
          title: 'Preparando tu pedido',
          description: 'La tienda está preparando tus productos.',
        );
      case 'ready_for_pickup':
        return (
          label: 'Listo para recoger',
          title: 'Tu pedido ya está listo.',
          description: 'La tienda espera la recogida de tu pedido.',
        );
      case 'rider_assigned':
        return (
          label: 'Repartidor asignado',
          title: 'Tu repartidor va a la tienda.',
          description: riderName == null
              ? 'Se ha asignado un repartidor a tu pedido.'
              : '$riderName está asignado a tu entrega.',
        );
      case 'picked_up':
      case 'on_the_way':
        return (
          label: 'En camino',
          title: 'Tu pedido va en camino.',
          description: riderName == null
              ? 'Tu repartidor lleva el pedido hacia tu dirección.'
              : '${riderName.split(' ').first} lleva tu pedido hacia tu dirección.',
        );
      case 'failed_delivery':
        return (
          label: 'Entrega fallida',
          title: 'Hubo un problema con la entrega.',
          description:
              'Consulta el seguimiento para conocer el estado de tu pedido.',
        );
      case 'delivered':
        return (
          label: 'Entregado',
          title: '¡Pedido entregado!',
          description: 'Consulta el resumen de tu compra.',
        );
      case 'cancelled':
      case 'rejected_by_store':
      case 'returned_to_store':
        return (
          label: 'Pedido finalizado',
          title: statusLabel(status),
          description: 'Consulta los detalles de tu pedido.',
        );
      default:
        return (
          label: 'Tu pedido',
          title: status.isEmpty ? 'Estado no disponible' : statusLabel(status),
          description: 'Consulta los detalles para ver las novedades.',
        );
    }
  }

  @override
  void didUpdateWidget(covariant _ActiveOrderCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.order['id'] != widget.order['id'] ||
        oldWidget.order['status'] != widget.order['status']) {
      _liveTelemetry = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final order = widget.order;
    final status = order['status'] as String? ?? '';
    final step = trackingStep(status);
    final failed = isTerminalFailure(status);
    final retryable = isRetryableFailure(status);
    final storeName = _text(order['store_name']) ?? 'Tu pedido';
    final count = _itemCount(order);
    final rider = order['rider'] as Map?;
    final riderName = _text(rider?['name']);
    final riderPhoto = _text(rider?['photo_url'] ?? rider?['avatar_url']);
    final riderPlate = _text(rider?['vehicle_plate'] ?? rider?['plate']);
    final editorial = _editorialState(status, storeName, riderName);

    final telemetry = _liveTelemetry;
    final mapFirst = const {
      'rider_assigned',
      'picked_up',
      'on_the_way',
    }.contains(status);
    final hasLiveGps = mapFirst && telemetry != null && telemetry.isLiveGps;
    final staticEta = (order['eta_minutes'] as num?)?.toInt();
    final displayEta = hasLiveGps ? telemetry.etaMinutes : staticEta;
    final showEta =
        !failed &&
        !retryable &&
        step < 4 &&
        (hasLiveGps || (displayEta != null && displayEta > 0));
    final etaLabel = hasLiveGps && displayEta == 0
        ? (status == 'rider_assigned' ? 'Cerca de la tienda' : 'Llegando')
        : '$displayEta min';
    final etaDetail = hasLiveGps && status == 'rider_assigned'
        ? 'Hasta la tienda'
        : hasLiveGps
        ? 'Aprox. ${telemetry.formattedArrivalTime}'
        : 'Tiempo estimado';
    final ink = _statusInk(context, status);

    Widget editorialHeader({required bool compact}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!compact)
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  editorial.label,
                  style: FastGoType.text(
                    12,
                    weight: FontWeight.w600,
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
        if (!compact) const SizedBox(height: 7),
        Text(
          editorial.title,
          style: FastGoType.shopDisplay(
            compact ? 23 : 26,
            color: colors.text,
            height: 1.12,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          editorial.description,
          style: FastGoType.text(13, color: colors.textSecondary, height: 1.4),
        ),
        if (showEta) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                etaLabel,
                style: FastGoType.shopDisplay(19, color: colors.text),
              ),
              Text(
                etaDetail,
                style: FastGoType.text(12, color: colors.textSecondary),
              ),
            ],
          ),
        ],
      ],
    );

    return RepaintBoundary(
      child: FastGoPressable(
        semanticLabel: 'Seguir pedido de $storeName',
        onTap: _openDetail,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!mapFirst || !_hasCoordinates)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 14),
                child: editorialHeader(compact: false),
              ),
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: colors.surfaceRaised,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.line),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x07241B17),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_hasCoordinates && !failed)
                    SizedBox(
                      key: const ValueKey('editorial-order-map'),
                      height: mapFirst ? 210 : 150,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          LiveRoutePreview(
                            order: order,
                            showHud: false,
                            onTelemetryChanged: (next) {
                              if (!mounted || _liveTelemetry == next) return;
                              setState(() => _liveTelemetry = next);
                            },
                          ),
                          if (mapFirst)
                            Positioned(
                              left: 10,
                              right: 10,
                              bottom: 10,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.surfaceRaised,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          color: hasLiveGps
                                              ? colors.delivered
                                              : colors.accentText,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          hasLiveGps
                                              ? editorial.label
                                              : 'Esperando señal GPS',
                                          style: FastGoType.text(
                                            12,
                                            weight: FontWeight.w600,
                                            color: colors.text,
                                          ),
                                        ),
                                      ),
                                      if (hasLiveGps)
                                        Text(
                                          telemetry.formattedDistance,
                                          style: FastGoType.text(
                                            11,
                                            color: colors.textSecondary,
                                            tabular: true,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (mapFirst && _hasCoordinates) ...[
                          editorialHeader(compact: true),
                          const SizedBox(height: 14),
                        ],
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _StoreTile(order: order, size: 44, radius: 10),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    storeName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: FastGoType.text(
                                      16,
                                      weight: FontWeight.w600,
                                      color: colors.text,
                                    ),
                                  ),
                                  if (count > 0)
                                    Text(
                                      count == 1
                                          ? '1 producto'
                                          : '$count productos',
                                      style: FastGoType.text(
                                        13,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (order['total'] != null) ...[
                              const SizedBox(width: 8),
                              Text(
                                FastGoUi.money(order['total']),
                                style: FastGoType.text(
                                  15,
                                  weight: FontWeight.w700,
                                  color: colors.text,
                                  tabular: true,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (!failed) ...[
                          const SizedBox(height: 18),
                          Divider(height: 1, color: colors.line),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 18, 8, 10),
                            child: _RouteJourney(
                              fraction: _RouteJourney.fractionFor(
                                status,
                                step,
                                telemetry,
                              ),
                              storeLabel: 'Tienda',
                              homeLabel:
                                  _text(
                                    order['delivery_address'],
                                  )?.split(' · ').first ??
                                  'Tu casa',
                              reduceMotion: AppMotion.reduceMotion(context),
                              labelGap: 10,
                            ),
                          ),
                        ],
                        if (riderName != null) ...[
                          const SizedBox(height: 12),
                          Divider(height: 1, color: colors.line),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              if (riderPhoto != null)
                                FastGoImage(
                                  url: riderPhoto,
                                  width: 36,
                                  height: 36,
                                  borderRadius: BorderRadius.circular(10),
                                  semanticLabel: riderName,
                                )
                              else
                                Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: colors.background,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    FastGoUi.initials(riderName),
                                    style: FastGoType.shopDisplay(
                                      13,
                                      color: colors.text,
                                    ),
                                  ),
                                ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      riderName,
                                      style: FastGoType.text(
                                        13,
                                        weight: FontWeight.w600,
                                        color: colors.text,
                                      ),
                                    ),
                                    Text(
                                      riderPlate ?? 'Repartidor asignado',
                                      style: FastGoType.text(
                                        12,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 14),
                        _TrackOrderButton(mapFirst: mapFirst),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  final Map<String, dynamic> order;

  const _HistoryRow({required this.order});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final status = order['status'] as String? ?? '';
    final storeName = _text(order['store_name']) ?? 'Pedido';
    final meta = [
      if (_text(order['order_code']) != null) _text(order['order_code'])!,
      if (_shortDate(order['created_at']) != null)
        _shortDate(order['created_at'])!,
    ].join(' · ');

    return FastGoPressable(
      semanticLabel: 'Ver pedido de $storeName',
      onTap: () => _openOrder(context, order),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.line)),
        ),
        child: Row(
          children: [
            _StoreTile(order: order, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    storeName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FastGoType.text(
                      16,
                      weight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FastGoType.text(
                        13,
                        tabular: true,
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
                  FastGoUi.money(order['total']),
                  style: FastGoType.text(
                    15,
                    weight: FontWeight.w700,
                    tabular: true,
                    color: colors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  statusLabel(status),
                  style: FastGoType.text(
                    13,
                    weight: FontWeight.w600,
                    color: _statusInk(context, status),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────── Seguimiento ─────────────────────────────

class OrderDetailScreen extends StatefulWidget {
  final String orderId;
  final Map<String, dynamic>? initialOrder;

  const OrderDetailScreen({
    super.key,
    required this.orderId,
    this.initialOrder,
  });

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _order;
  late final ValueNotifier<Map<String, dynamic>?> _mapOrderNotifier =
      ValueNotifier<Map<String, dynamic>?>(widget.initialOrder);
  final ValueNotifier<DeliveryTelemetry?> _telemetryNotifier =
      ValueNotifier<DeliveryTelemetry?>(null);
  bool _loading = true;
  Timer? _gpsPoll;
  bool _fetchingOrder = false;
  bool _loadFailed = false;
  bool _reloadQueued = false;
  bool _cancelling = false;
  bool _fullscreenOpen = false;
  bool _routeSettled = false;
  Animation<double>? _routeAnimation;

  StreamSubscription<Map<String, dynamic>>? _orderStatusSub;
  StreamSubscription<Map<String, dynamic>>? _riderLocationSub;
  StreamSubscription<void>? _reconnectSub;

  @override
  void initState() {
    super.initState();
    if (widget.initialOrder != null) {
      _order = Map<String, dynamic>.from(widget.initialOrder!);
      _mapOrderNotifier.value = _order;
      _loading = false;
    }
    WidgetsBinding.instance.addObserver(this);
    _load();
    SocketService.instance.connect();

    // Socket events aren't replayed while disconnected, so both a targeted
    // status change and a reconnect (which may have missed events) trigger
    // a full re-fetch — rider info etc. may also have changed.
    _orderStatusSub = SocketService.instance.orderStatusChanges.listen((event) {
      if (event['order_id']?.toString() == widget.orderId.toString()) _load();
    });
    _riderLocationSub = SocketService.instance.riderLocationUpdates.listen((
      event,
    ) {
      if (event['order_id']?.toString() != widget.orderId.toString()) return;
      final current = _order;
      if (current == null || !mounted) return;
      final updated = Map<String, dynamic>.from(current);
      updated['rider_location'] = {
        'lat': event['lat'],
        'lng': event['lng'],
        'heading': event['heading'],
        'speed_kph': event['speed_kph'],
        'accuracy_meters': event['accuracy_meters'],
        'recorded_at': event['recorded_at'],
      };
      _order = updated;
      _mapOrderNotifier.value = updated;
    });
    _reconnectSub = SocketService.instance.onReconnected.listen((_) => _load());
    _startGpsPoll();
  }

  void _startGpsPoll() {
    _gpsPoll?.cancel();
    _gpsPoll = Timer.periodic(const Duration(seconds: 20), (_) {
      final isRiderPhase = const [
        'rider_assigned',
        'picked_up',
        'on_the_way',
        'failed_delivery',
      ].contains(_order?['status']);
      if (!isRiderPhase) return;
      final needsFallback =
          !SocketService.instance.isConnected ||
          _order?['rider_location'] == null;
      if (needsFallback) {
        unawaited(_load());
      }
    });
  }

  void _stopGpsPoll() {
    _gpsPoll?.cancel();
    _gpsPoll = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_load());
      _startGpsPoll();
    } else {
      _stopGpsPoll();
    }
  }

  void _handleRouteAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
      _routeAnimation = null;
      if (mounted && !_routeSettled) {
        setState(() => _routeSettled = true);
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_routeSettled) return;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.status == AnimationStatus.completed) {
      _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
      _routeAnimation = null;
      _routeSettled = true;
    } else if (!identical(_routeAnimation, animation)) {
      _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
      _routeAnimation = animation;
      animation.addStatusListener(_handleRouteAnimationStatus);
    }
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
    _routeAnimation = null;
    WidgetsBinding.instance.removeObserver(this);
    _orderStatusSub?.cancel();
    _riderLocationSub?.cancel();
    _reconnectSub?.cancel();
    _stopGpsPoll();
    _mapOrderNotifier.dispose();
    _telemetryNotifier.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_fetchingOrder) {
      _reloadQueued = true;
      return;
    }
    _fetchingOrder = true;
    try {
      final order = await OrderService.getOrder(widget.orderId);
      if (!mounted) return;
      _mapOrderNotifier.value = order;
      setState(() {
        _order = order;
        _loading = false;
        _loadFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    } finally {
      _fetchingOrder = false;
      if (mounted && _reloadQueued) {
        _reloadQueued = false;
        unawaited(_load());
      }
    }
  }

  Future<void> _confirmCancelOrder() async {
    if (_cancelling) return;
    final colors = FastGoColors.of(context);
    var rawReason = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '¿Cancelar pedido?',
          style: FastGoType.shopDisplay(22, color: colors.text),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Esta acción no se puede deshacer.',
              style: FastGoType.text(14, color: colors.textSecondary),
            ),
            const SizedBox(height: 14),
            TextField(
              onChanged: (value) => rawReason = value,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              style: FastGoType.text(15, color: colors.text),
              decoration: const InputDecoration(hintText: 'Motivo (opcional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Volver'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: colors.cancelled),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );

    final reason = rawReason.trim();
    if (confirmed != true || !mounted) return;

    setState(() => _cancelling = true);
    Map<String, dynamic> result;
    try {
      result = await OrderService.cancelOrder(
        widget.orderId,
        reason: reason.isEmpty ? null : reason,
      );
    } catch (_) {
      result = {
        'success': false,
        'message':
            'No se pudo confirmar la cancelación. Revisa el estado antes de reintentar.',
      };
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }

    if (!mounted) return;

    String message;
    if (result['success'] == true) {
      message = 'Pedido cancelado';
      // Reflect the cancellation on the "Pedidos" list too, not just this
      // detail screen.
      context.read<OrdersProvider>().load(silent: true);
    } else {
      final statusCode = result['statusCode'] as int?;
      message = (statusCode == 400 || statusCode == 409)
          ? 'El pedido ya cambió de estado'
          : (result['message'] as String? ?? 'No se pudo cancelar el pedido');
    }

    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return _buildDetail(context);
  }

  void _onTelemetryChanged(DeliveryTelemetry? telemetry) {
    if (!mounted || _telemetryNotifier.value == telemetry) return;
    _telemetryNotifier.value = telemetry;
  }

  Widget _withPassEntrance(
    Widget child, {
    required int delayMs,
    required bool reduceMotion,
  }) {
    if (reduceMotion) return child;
    final delay = Duration(milliseconds: delayMs);
    return child
        .animate()
        .fadeIn(
          delay: delay,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        )
        .slideY(
          delay: delay,
          begin: 0.04,
          end: 0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
  }

  TicketcherDecoration _buildDispatchPassDecoration({
    required BuildContext context,
    required FastGoColors colors,
    TicketStamp? stamp,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final paperColor = colors.surfaceRaised;
    final borderColor = colors.line;
    final dashColor = isDark ? colors.lineStrong : const Color(0xFFD4C4B4);

    return TicketcherDecoration(
      backgroundColor: paperColor,
      borderRadius: const TicketRadius(radius: 22, corner: TicketCorner.top),
      bottomBorderStyle: const BorderPattern(
        shape: BorderShape.wave,
        height: 6,
        width: 14,
      ),
      notchStyle: const NotchStyle.semicircle(radius: 12),
      divider: TicketDivider.dashed(
        color: dashColor,
        thickness: 1.2,
        dashWidth: 6,
        dashSpace: 5,
        padding: 6,
      ),
      border: Border.all(color: borderColor, width: 1.0),
      shadows: isDark
          ? const [
              BoxShadow(
                color: Color(0x45000000),
                blurRadius: 18,
                offset: Offset(0, 6),
              ),
            ]
          : const [
              BoxShadow(
                color: Color(0x18241B17),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
              BoxShadow(
                color: Color(0x0D241B17),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
      stamp: stamp,
    );
  }

  Widget _buildCancelOrderButton(FastGoColors colors) {
    return FastGoPressable(
      semanticLabel: 'Cancelar pedido',
      onTap: _cancelling ? null : _confirmCancelOrder,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.surfaceRaised.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.cancelled.withValues(alpha: 0.45)),
        ),
        child: Text(
          _cancelling ? 'Cancelando…' : 'Cancelar pedido',
          style: FastGoType.text(
            14,
            weight: FontWeight.w700,
            color: colors.cancelled,
          ),
        ),
      ),
    );
  }

  Widget _buildDetail(BuildContext context) {
    final padding = FastGoUi.pagePadding(context);
    if (_loading || _order == null) {
      return Scaffold(
        body: SafeArea(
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
              Expanded(
                child: _loading
                    ? const FastGoLoading()
                    : FastGoEmptyState(
                        icon: Icons.receipt_long_rounded,
                        title: _loadFailed
                            ? 'No pudimos cargar el pedido'
                            : 'No encontramos este pedido',
                        message: 'Revisa tu conexión e inténtalo otra vez.',
                        onRetry: () {
                          setState(() => _loading = true);
                          _load();
                        },
                      ),
              ),
            ],
          ),
        ),
      );
    }

    final colors = FastGoColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduceMotion = AppMotion.reduceMotion(context);
    final parchmentBg = colors.background;
    final spotlightGradient = isDark
        ? const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF332018), Color(0xFF2A1A12)],
          )
        : LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [colors.surface, colors.surfaceRaised],
          );

    final o = _order!;
    final items = (o['items'] as List? ?? []).whereType<Map>().toList();
    final rider = o['rider'] as Map?;
    final eta = (o['eta_minutes'] as num?)?.toInt();
    final status = o['status'] as String? ?? '';
    final isFailure = isTerminalFailure(status);
    final step = trackingStep(status);
    final delivered = isTerminalSuccess(status);
    final isPaid = o['payment_status'] == 'paid';
    final cancellationReason = _text(o['cancellation_reason'] ?? o['reason']);
    final code = _text(o['order_code']);
    final storeName = _text(o['store_name']);
    final branchName = _text(o['branch_name']);
    final deliveryAddress = _text(o['delivery_address']);
    final hasTransitInfo = storeName != null || deliveryAddress != null;
    final cancellable =
        status == 'pending_store_acceptance' || status == 'accepted_by_store';
    final mediaPadding = MediaQuery.paddingOf(context);
    final top = mediaPadding.top;
    final bottom = mediaPadding.bottom;
    final isFullscreen = _fullscreenOpen && !delivered && !isFailure;

    final Widget body;
    if (delivered || isFailure) {
      final stampColor = delivered
          ? const Color(0xFF207747)
          : const Color(0xFFB3261E);
      final terminalStamp = TicketStamp(
        text: delivered ? 'ENTREGADO' : 'CANCELADO',
        color: stampColor,
        shape: StampShape.roundedRectangle,
        borderStyle: delivered
            ? StampBorderStyle.double
            : StampBorderStyle.single,
        borderWidth: delivered ? 2.2 : 2.4,
        rotation: -12,
        alignment: Alignment.topRight,
        offset: const Offset(-14, 16),
        opacity: 0.22,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        textStyle: FastGoType.text(
          13,
          weight: FontWeight.w800,
          letterSpacing: 1.4,
          color: stampColor,
        ),
        inkTexture: true,
        animateIn: true,
      );

      final terminalSections = <Section>[
        Section(
          gradient: spotlightGradient,
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: _withPassEntrance(
            _TerminalOrderHeader(
              status: status,
              delivered: delivered,
              storeName: storeName,
              createdAt: _shortDate(o['created_at']),
              cancellationReason: cancellationReason,
              rider: rider,
            ),
            delayMs: 0,
            reduceMotion: reduceMotion,
          ),
        ),
        if (hasTransitInfo)
          Section(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: _withPassEntrance(
              _TransitRail(
                storeName: storeName,
                branchName: branchName,
                deliveryAddress: deliveryAddress,
              ),
              delayMs: 70,
              reduceMotion: reduceMotion,
            ),
          ),
        Section(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
          child: _withPassEntrance(
            _OrderReceipt(
              order: o,
              items: items,
              orderCode: code,
              showStubFooter: true,
            ),
            delayMs: hasTransitInfo ? 140 : 70,
            reduceMotion: reduceMotion,
          ),
        ),
      ];

      body = RefreshIndicator(
        onRefresh: _load,
        color: colors.accent,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                padding.left - 4,
                top + 8,
                padding.right,
                14,
              ),
              child: Row(
                children: [
                  const FastGoBackButton(),
                  const Spacer(),
                  if (code != null)
                    Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.surfaceRaised,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: colors.line),
                      ),
                      child: Text(
                        code,
                        style: FastGoType.text(
                          12,
                          weight: FontWeight.w600,
                          tabular: true,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_loadFailed)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: _InlineRetryNotice(onRetry: _load),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: RepaintBoundary(
                child: Ticketcher.vertical(
                  key: ValueKey(
                    'terminal_pass_${widget.orderId}_${status}_${rider != null}_${hasTransitInfo}_${items.length}',
                  ),
                  notchRadius: 12,
                  decoration: _buildDispatchPassDecoration(
                    context: context,
                    colors: colors,
                    stamp: terminalStamp,
                  ),
                  sections: terminalSections,
                ),
              ),
            ),
            if (delivered && o['can_reorder'] == true)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 18, 14, 0),
                child: FastGoPrimaryButton(
                  label: 'Volver a pedir',
                  onPressed: () => _shopAgain(context, o),
                ),
              ),
            if (delivered)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
                child: OrderReviewCard(orderId: widget.orderId),
              ),
            const SizedBox(height: 28),
          ],
        ),
      );
    } else {
      final hasMiddleStub = rider != null;
      final itemCount = _itemCount(o);
      // Plain card instead of the notched ticket: the live order is not a receipt yet.
      final activeCard = Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.surfaceRaised,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: colors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              decoration: BoxDecoration(gradient: spotlightGradient),
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: _withPassEntrance(
                _LiveDispatchStageSection(
                  status: status,
                  step: step,
                  eta: eta,
                  telemetryListenable: _telemetryNotifier,
                  rider: rider,
                  storeName: storeName,
                  deliveryAddress: deliveryAddress,
                ),
                delayMs: 0,
                reduceMotion: reduceMotion,
              ),
            ),
            if (hasMiddleStub) ...[
              Divider(height: 1, thickness: 1, color: colors.line),
              Padding(
                padding: const EdgeInsets.all(18),
                child: _withPassEntrance(
                  _CourierAndTransitStubSection(rider: rider),
                  delayMs: 70,
                  reduceMotion: reduceMotion,
                ),
              ),
            ],
            Divider(height: 1, thickness: 1, color: colors.line),
            ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              tilePadding: const EdgeInsets.fromLTRB(18, 2, 14, 2),
              childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              iconColor: colors.textSecondary,
              collapsedIconColor: colors.textSecondary,
              title: Text(
                'Tu pedido',
                style: FastGoType.text(
                  15,
                  weight: FontWeight.w700,
                  color: colors.text,
                ),
              ),
              subtitle: Text(
                [
                  if (itemCount > 0)
                    itemCount == 1 ? '1 artículo' : '$itemCount artículos',
                  FastGoUi.money(o['total'] ?? 0),
                ].join(' · '),
                style: FastGoType.text(
                  12.5,
                  weight: FontWeight.w500,
                  tabular: true,
                  color: colors.textSecondary,
                ),
              ),
              children: [
                _OrderReceipt(
                  order: o,
                  items: items,
                  orderCode: code,
                  showHeader: false,
                ),
              ],
            ),
          ],
        ),
      );

      body = LayoutBuilder(
        builder: (context, constraints) {
          final bodyHeight = constraints.maxHeight;
          final hudBottomInset = isFullscreen
              ? bottom + 18
              : math.min(
                  bodyHeight * 0.44 + 12,
                  math.max(24.0, bodyHeight - top - 160),
                );
          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: ValueListenableBuilder<Map<String, dynamic>?>(
                  valueListenable: _mapOrderNotifier,
                  builder: (context, liveOrder, _) {
                    final mapOrder = liveOrder ?? o;
                    if (!_routeSettled) {
                      return LiveRoutePreview(
                        order: mapOrder,
                        onTelemetryChanged: _onTelemetryChanged,
                        showExpandBadge: false,
                        showHud: false,
                      );
                    }
                    return RepaintBoundary(
                      child: LiveOrderMap(
                        key: ValueKey('live_map_${widget.orderId}'),
                        order: mapOrder,
                        isFullscreen: isFullscreen,
                        showHud: isFullscreen,
                        onTelemetryChanged: _onTelemetryChanged,
                        onExpandTap: _toggleFullscreen,
                        hudBottomInset: hudBottomInset,
                        controlsTopInset: isFullscreen ? top + 62 : top + 58,
                      ),
                    );
                  },
                ),
              ),
              Positioned(
                top: top + 10,
                left: padding.left - 4,
                child: FastGoBackButton(
                  floating: true,
                  onPressed: isFullscreen
                      ? () => setState(() => _fullscreenOpen = false)
                      : null,
                ),
              ),
              if (code != null)
                Positioned(
                  top: top + 14,
                  right: padding.right,
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.surfaceRaised,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.line),
                    ),
                    child: Text(
                      code,
                      style: FastGoType.text(
                        12,
                        weight: FontWeight.w600,
                        tabular: true,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              if (!isFullscreen)
                DraggableScrollableSheet(
                  initialChildSize: 0.46,
                  minChildSize: 0.24,
                  maxChildSize: 0.90,
                  snap: true,
                  snapSizes: const [0.26, 0.46, 0.90],
                  builder: (context, scrollController) {
                    return RepaintBoundary(
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: parchmentBg,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(28),
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x2E1F1410),
                              blurRadius: 14,
                              offset: Offset(0, -4),
                            ),
                          ],
                        ),
                        child: RefreshIndicator(
                          onRefresh: _load,
                          color: colors.accent,
                          backgroundColor: isDark
                              ? colors.surfaceRaised
                              : const Color(0xFFFFFCF8),
                          child: ListView(
                            controller: scrollController,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.zero,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: 10,
                                  bottom: 12,
                                ),
                                child: Center(
                                  child: Container(
                                    width: 36,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? colors.lineStrong
                                          : const Color(0xFFC8B9AD),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                              ),
                              if (_loadFailed)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    18,
                                    0,
                                    18,
                                    10,
                                  ),
                                  child: _InlineRetryNotice(onRetry: _load),
                                ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                child: activeCard,
                              ),
                              if (cancellable)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    16,
                                    14,
                                    0,
                                  ),
                                  child: _buildCancelOrderButton(colors),
                                ),
                              const SizedBox(height: 28),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          );
        },
      );
    }

    return PopScope(
      canPop: !isFullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _fullscreenOpen) {
          setState(() => _fullscreenOpen = false);
        }
      },
      child: Scaffold(
        backgroundColor: (delivered || isFailure)
            ? parchmentBg
            : colors.background,
        body: body,
        bottomNavigationBar: isFullscreen
            ? null
            : _OrderBottomBar(
                isPaid: isPaid,
                total: o['total'] ?? 0,
                horizontalPadding: padding.left,
                onViewHistory: () => _showHistory(context),
              ),
      ),
    );
  }

  void _toggleFullscreen() {
    if (!mounted) return;
    setState(() => _fullscreenOpen = !_fullscreenOpen);
  }

  void _showHistory(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _OrderHistorySheet(orderId: widget.orderId),
    );
  }
}

/// Top hero section of the active-order card featuring the status narrative,
/// live tabular ETA telemetry, and the store-to-home [_RouteJourney] track
/// with the FastGo Lottie delivery rider animation.
class _LiveDispatchStageSection extends StatelessWidget {
  const _LiveDispatchStageSection({
    required this.status,
    required this.step,
    required this.eta,
    required this.telemetryListenable,
    required this.rider,
    this.storeName,
    this.deliveryAddress,
  });

  final String status;
  final int step;
  final int? eta;
  final ValueListenable<DeliveryTelemetry?> telemetryListenable;
  final Map? rider;
  final String? storeName;
  final String? deliveryAddress;

  static const _warningInk = Color(0xFFB45309);

  String _statusSubtitleFallback() {
    switch (status) {
      case 'created':
      case 'pending_store_acceptance':
        return 'Esperando confirmación';
      case 'accepted_by_store':
        return 'Orden confirmada';
      case 'preparing':
        return 'Preparación en cocina';
      case 'ready_for_pickup':
        return 'Listo para retiro';
      case 'rider_assigned':
        return 'Repartidor en ruta al local';
      case 'picked_up':
      case 'on_the_way':
        return 'Seguimiento en vivo';
      case 'failed_delivery':
        return 'Coordinando reintento';
      default:
        return 'Seguimiento activo';
    }
  }

  String _statusNarrative(String? riderName) {
    final firstName = riderName?.split(' ').first;
    switch (status) {
      case 'created':
      case 'pending_store_acceptance':
        return 'Esperando confirmación de la tienda';
      case 'accepted_by_store':
        return 'La tienda confirmó tu pedido';
      case 'preparing':
        return 'Preparando tu pedido';
      case 'ready_for_pickup':
        return 'Tu pedido está listo para recoger';
      case 'rider_assigned':
        return firstName != null
            ? '$firstName va camino a la tienda'
            : 'Repartidor rumbo a la tienda';
      case 'picked_up':
      case 'on_the_way':
        return firstName != null
            ? '$firstName va en camino hacia tu casa'
            : 'Tu pedido va en camino hacia tu casa';
      case 'failed_delivery':
        return firstName != null
            ? '$firstName está coordinando el reintento'
            : 'Reintentando la entrega de tu pedido';
      default:
        return statusLabel(status);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduceMotion = AppMotion.reduceMotion(context);
    final isWarning = isRetryableFailure(status);
    final riderName = _text(rider?['name']);
    final homeLabel = deliveryAddress?.split(' · ').first ?? 'Tu casa';
    final riderIllustration = _RouteJourney.buildRiderIllustration(
      context,
      reduceMotion: reduceMotion,
      fallbackColor: colors.accent,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _statusNarrative(riderName),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: FastGoType.text(
            14,
            weight: FontWeight.w600,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        ValueListenableBuilder<DeliveryTelemetry?>(
          valueListenable: telemetryListenable,
          child: riderIllustration,
          builder: (context, telemetry, riderChild) {
            final hasLiveGps = telemetry != null && telemetry.isLiveGps;
            final displayEta = hasLiveGps ? telemetry.etaMinutes : eta;
            final showEta =
                hasLiveGps || (displayEta != null && displayEta > 0);

            final metaLine = !hasLiveGps
                ? _statusSubtitleFallback()
                : telemetry.remainingMeters < 50
                ? 'A pasos de tu puerta'
                : [
                    'En vivo',
                    telemetry.formattedDistance,
                    if (telemetry.formattedSpeed != null)
                      telemetry.formattedSpeed!,
                  ].join(' · ');
            final metaColor = isWarning
                ? (isDark ? const Color(0xFFFFD180) : _warningInk)
                : hasLiveGps
                ? colors.delivered
                : colors.textSecondary;

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text.rich(
                        showEta
                            ? TextSpan(
                                children: [
                                  TextSpan(
                                    text: displayEta == 0
                                        ? 'Ya llega'
                                        : '$displayEta',
                                  ),
                                  if (displayEta != 0)
                                    TextSpan(
                                      text: ' min',
                                      style: FastGoType.shopDisplay(
                                        24,
                                        color: colors.accentText,
                                        tracking: -0.02,
                                      ),
                                    ),
                                ],
                              )
                            : TextSpan(text: statusLabel(status)),
                        // Status labels such as "Confirmado por la tienda" need
                        // a second line at display size; the ETA never does.
                        maxLines: showEta ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style:
                            FastGoType.shopDisplay(
                              showEta && displayEta != 0 ? 48 : 32,
                              color: colors.text,
                              height: showEta ? 1.0 : 1.08,
                              tracking: -0.04,
                            ).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ),
                    if (hasLiveGps) ...[
                      const SizedBox(width: 10),
                      Text(
                        'llega ${telemetry.formattedArrivalTime}',
                        style: FastGoType.text(
                          13,
                          weight: FontWeight.w600,
                          tabular: true,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (hasLiveGps) ...[
                      FastGoBlinkDot(color: colors.delivered),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        metaLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: FastGoType.text(
                          12.5,
                          weight: FontWeight.w600,
                          tabular: true,
                          color: metaColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _RouteJourney(
                  fraction: _RouteJourney.fractionFor(status, step, telemetry),
                  storeLabel: storeName ?? 'Tienda',
                  homeLabel: homeLabel,
                  reduceMotion: reduceMotion,
                  riderChild: riderChild!,
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Store → home route with the rider illustration riding on it. The covered
/// stretch is a solid road; what is left is dotted.
class _RouteJourney extends StatelessWidget {
  const _RouteJourney({
    required this.fraction,
    required this.storeLabel,
    required this.homeLabel,
    required this.reduceMotion,
    this.riderChild,
    this.labelGap = 6,
  });

  final double fraction;
  final String storeLabel;
  final String homeLabel;
  final bool reduceMotion;
  final Widget? riderChild;
  final double labelGap;

  static Widget buildRiderIllustration(
    BuildContext context, {
    required bool reduceMotion,
    required Color fallbackColor,
  }) {
    return RepaintBoundary(
      child: Lottie.asset(
        'assets/animations/delivery_rider.json',
        fit: BoxFit.contain,
        frameRate: FrameRate.composition,
        renderCache: RenderCache.drawingCommands,
        animate: !reduceMotion && TickerMode.valuesOf(context).enabled,
        repeat: true,
        errorBuilder: (_, _, _) =>
            Icon(Icons.pedal_bike_rounded, size: 30, color: fallbackColor),
      ),
    );
  }

  /// Where the rider sits on the store→home route. Before pickup it waits at
  /// the store; after pickup it advances, nudged to the door when close.
  // shortcut: on-the-way position is fixed (not from GPS progress); derive it
  // from route length if the backend starts sending total route meters.
  static double fractionFor(String status, int step, DeliveryTelemetry? t) {
    if (step <= 1) return 0;
    if (step == 2) return status == 'rider_assigned' ? 0.04 : 0;
    if (step >= 4) return 1;
    if (t != null && t.isLiveGps && t.remainingMeters < 50) return 0.92;
    return 0.58;
  }

  static const _pin = 30.0;
  static const _bikeW = 74.0;
  static const _bikeH = 64.0;
  static const _pinGap = 6.0;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final labelStyle = FastGoType.text(
      12,
      weight: FontWeight.w600,
      color: colors.textSecondary,
    );

    Widget pin(IconData icon, Color bg, Color fg) => Container(
      width: _pin,
      height: _pin,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: colors.surfaceRaised, width: 2.5),
      ),
      child: Icon(icon, size: 15, color: fg),
    );

    final bikeChild =
        riderChild ??
        buildRiderIllustration(
          context,
          reduceMotion: reduceMotion,
          fallbackColor: colors.accent,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(end: fraction),
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 1100),
          curve: Curves.easeInOutCubic,
          child: bikeChild,
          builder: (context, t, child) => LayoutBuilder(
            builder: (context, c) {
              final start = _pin / 2;
              final span = math.max(0.0, c.maxWidth - _pin);
              // The rider rides between the pins, never on top of them.
              final minBikeX = _pin + _pinGap;
              final maxBikeX = math.max(
                minBikeX,
                c.maxWidth - _pin - _pinGap - _bikeW,
              );
              final bikeX = minBikeX + (maxBikeX - minBikeX) * t;
              final road = span <= 0
                  ? 0.0
                  : ((bikeX + _bikeW / 2 - start) / span).clamp(0.0, 1.0);
              return SizedBox(
                height: _bikeH + _pin / 2 + 2,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: start,
                      right: start,
                      bottom: _pin / 2 - 2,
                      height: 4,
                      child: CustomPaint(
                        painter: _RoadPainter(
                          progress: t <= 0 ? 0 : road,
                          done: colors.accent,
                          todo: colors.lineStrong,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      bottom: 0,
                      child: pin(
                        Icons.storefront_rounded,
                        colors.accent,
                        colors.onAccent,
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: pin(
                        Icons.home_rounded,
                        t >= 0.999 ? colors.accent : colors.text,
                        colors.surfaceRaised,
                      ),
                    ),
                    Positioned(
                      left: bikeX,
                      bottom: _pin / 2 + 1,
                      width: _bikeW,
                      height: _bikeH,
                      child: child!,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        SizedBox(height: labelGap),
        Row(
          children: [
            Expanded(
              child: Text(
                storeLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelStyle,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                homeLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: labelStyle,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RoadPainter extends CustomPainter {
  const _RoadPainter({
    required this.progress,
    required this.done,
    required this.todo,
  });

  final double progress;
  final Color done;
  final Color todo;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final split = size.width * progress.clamp(0.0, 1.0);
    final todoPaint = Paint()
      ..color = todo
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var x = split + 6; x < size.width; x += 9) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 3, size.width), y),
        todoPaint,
      );
    }
    if (split > 0) {
      canvas.drawLine(
        Offset(0, y),
        Offset(split, y),
        Paint()
          ..color = done
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RoadPainter old) =>
      old.progress != progress || old.done != done || old.todo != todo;
}

/// Assigned courier identity strip inside the active-order card showing the
/// courier avatar or monogram, live emerald availability dot, name, vehicle
/// plate, and rating.
class _CourierAndTransitStubSection extends StatelessWidget {
  const _CourierAndTransitStubSection({required this.rider});

  final Map rider;

  static const _ivory = Color(0xFFFFF8F2);
  static const _terracotta = Color(0xFFD3420C);
  static const _onlineGreen = Color(0xFF207747);

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final riderName = _text(rider['name']);
    final riderPhoto = _text(rider['photo_url'] ?? rider['avatar_url']);
    final riderPlate = _text(rider['vehicle_plate'] ?? rider['plate']);
    final ratingRaw = rider['rating'];
    final riderRating = ratingRaw is num
        ? ratingRaw.toDouble()
        : double.tryParse('${ratingRaw ?? ''}');

    return Row(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            riderPhoto != null
                ? FastGoImage(
                    url: riderPhoto,
                    width: 44,
                    height: 44,
                    borderRadius: BorderRadius.circular(22),
                    semanticLabel: riderName ?? 'Repartidor',
                  )
                : Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: _terracotta,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      FastGoUi.initials(riderName ?? 'Repartidor'),
                      style: FastGoType.shopDisplay(15, color: _ivory),
                    ),
                  ),
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: _onlineGreen,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark
                        ? colors.surfaceRaised
                        : const Color(0xFFFFFCF8),
                    width: 2,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                riderName ?? 'Tu repartidor',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: FastGoType.text(
                  15,
                  weight: FontWeight.w700,
                  color: colors.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  'Tu repartidor',
                  ?riderPlate,
                  if (riderRating != null && riderRating > 0)
                    '★ ${riderRating.toStringAsFixed(1)}',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: FastGoType.text(
                  12.5,
                  tabular: true,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Editorial header for terminal orders (delivered or failed) resting directly
/// on the warm paper canvas.
class _TerminalOrderHeader extends StatelessWidget {
  const _TerminalOrderHeader({
    required this.status,
    required this.delivered,
    required this.storeName,
    required this.createdAt,
    required this.cancellationReason,
    required this.rider,
  });

  final String status;
  final bool delivered;
  final String? storeName;
  final String? createdAt;
  final String? cancellationReason;
  final Map? rider;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final riderName = _text(rider?['name']);
    final riderPhoto = _text(rider?['photo_url'] ?? rider?['avatar_url']);
    final riderPlate = _text(rider?['vehicle_plate'] ?? rider?['plate']);
    final ratingRaw = rider?['rating'];
    final riderRating = ratingRaw is num
        ? ratingRaw.toDouble()
        : double.tryParse('${ratingRaw ?? ''}');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (delivered) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: colors.delivered.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 14,
                    color: colors.delivered,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    statusLabel(status),
                    style: FastGoType.text(
                      12.5,
                      weight: FontWeight.w700,
                      color: colors.delivered,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            storeName ?? 'Pedido entregado',
            style: FastGoType.shopDisplay(
              30,
              color: colors.text,
              height: 1.08,
              tracking: -0.03,
            ),
          ),
          if (createdAt != null) ...[
            const SizedBox(height: 4),
            Text(
              createdAt!,
              style: FastGoType.text(
                13,
                tabular: true,
                color: colors.textSecondary,
              ),
            ),
          ],
        ] else ...[
          _FailureBanner(
            title: statusLabel(status),
            reason: cancellationReason,
          ),
          if (createdAt != null) ...[
            const SizedBox(height: 8),
            Text(
              createdAt!,
              style: FastGoType.text(
                12.5,
                tabular: true,
                color: colors.textSecondary,
              ),
            ),
          ],
        ],
        if (rider != null && riderName != null) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              riderPhoto != null
                  ? FastGoImage(
                      url: riderPhoto,
                      width: 36,
                      height: 36,
                      borderRadius: BorderRadius.circular(18),
                      semanticLabel: riderName,
                    )
                  : Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.accent.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        FastGoUi.initials(riderName),
                        style: FastGoType.shopDisplay(
                          13,
                          color: colors.accentText,
                        ),
                      ),
                    ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      riderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FastGoType.text(
                        14,
                        weight: FontWeight.w600,
                        color: colors.text,
                      ),
                    ),
                    Text(
                      riderPlate != null
                          ? 'Repartidor · $riderPlate'
                          : 'Repartidor',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FastGoType.text(
                        12,
                        tabular: true,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (riderRating != null && riderRating > 0) ...[
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: Color(0xFFD99B00),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      riderRating.toStringAsFixed(1),
                      style: FastGoType.text(
                        13.5,
                        weight: FontWeight.w700,
                        tabular: true,
                        color: colors.text,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _InlineRetryNotice extends StatelessWidget {
  const _InlineRetryNotice({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Row(
      children: [
        Icon(Icons.sync_problem_rounded, size: 16, color: colors.accentText),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'No se pudo actualizar el estado.',
            style: FastGoType.text(13, color: colors.textSecondary),
          ),
        ),
        TextButton(
          onPressed: onRetry,
          style: TextButton.styleFrom(
            foregroundColor: colors.accentText,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            'Reintentar',
            style: FastGoType.text(
              13,
              weight: FontWeight.w700,
              color: colors.accentText,
            ),
          ),
        ),
      ],
    );
  }
}

/// Minimalist two-stop origin-to-destination rail drawn directly on warm paper.
class _TransitRail extends StatelessWidget {
  const _TransitRail({
    required this.storeName,
    required this.branchName,
    required this.deliveryAddress,
  });

  final String? storeName;
  final String? branchName;
  final String? deliveryAddress;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final hasStore = storeName != null;
    final hasAddress = deliveryAddress != null;
    final originHint =
        branchName != null &&
            storeName != null &&
            branchName!.toLowerCase() != storeName!.toLowerCase()
        ? 'Origen · $branchName'
        : 'Origen';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasStore)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 16,
                  child: Column(
                    children: [
                      const SizedBox(height: 6),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: colors.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      if (hasAddress)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: CustomPaint(
                              size: const Size(2, double.infinity),
                              painter: _DashedRailPainter(
                                color: colors.lineStrong,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: hasAddress ? 18 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          storeName!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: FastGoType.text(
                            14,
                            weight: FontWeight.w600,
                            height: 1.3,
                            color: colors.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          originHint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: FastGoType.text(
                            12,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (hasAddress)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 16,
                child: Column(
                  children: [
                    const SizedBox(height: 6),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: colors.text,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      deliveryAddress!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: FastGoType.text(
                        14,
                        weight: FontWeight.w600,
                        height: 1.3,
                        color: colors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Punto de entrega',
                      style: FastGoType.text(12, color: colors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _DashedRailPainter extends CustomPainter {
  const _DashedRailPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    const dashHeight = 3.0;
    const gap = 3.5;
    final x = size.width / 2;
    var y = 0.0;
    while (y < size.height) {
      final endY = math.min(y + dashHeight, size.height);
      canvas.drawLine(Offset(x, y), Offset(x, endY), paint);
      y += dashHeight + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRailPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Authentic itemized paper receipt rendered inside the lower section of the
/// perforated dispatch pass, finished with a subtle ticket stub barcode strip
/// right above the serrated wave bottom edge.
class _OrderReceipt extends StatelessWidget {
  const _OrderReceipt({
    required this.order,
    required this.items,
    this.orderCode,
    this.showStubFooter = false,
    this.showHeader = true,
  });

  final Map<String, dynamic> order;
  final List<Map> items;
  final String? orderCode;
  final bool showStubFooter;
  final bool showHeader;

  static double? _maybeNum(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble();
    return double.tryParse('$raw');
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final totalItemCount = _itemCount(order);
    final countLabel = totalItemCount == 1
        ? '1 artículo'
        : '$totalItemCount artículos';
    final effectiveCode = orderCode ?? _text(order['order_code']);

    final subtotal = _maybeNum(order['subtotal'] ?? order['subtotal_amount']);
    final total = _maybeNum(order['total'] ?? order['total_amount']);
    final explicitDeliveryFee = _maybeNum(
      order['delivery_fee'] ?? order['delivery_fee_amount'],
    );
    final explicitDiscount = _maybeNum(
      order['discount'] ?? order['discount_amount'],
    );

    final double? deliveryFee;
    if (explicitDeliveryFee != null) {
      deliveryFee = explicitDeliveryFee;
    } else if (subtotal != null &&
        total != null &&
        (total - subtotal) > 0.005) {
      deliveryFee = total - subtotal;
    } else {
      deliveryFee = null;
    }

    final double? discount;
    if (explicitDiscount != null && explicitDiscount > 0.005) {
      discount = explicitDiscount;
    } else if (subtotal != null &&
        total != null &&
        (deliveryFee == null || deliveryFee <= 0.005) &&
        (subtotal - total) > 0.005) {
      discount = subtotal - total;
    } else {
      discount = null;
    }

    final showBreakdown =
        (deliveryFee != null && deliveryFee > 0.005) ||
        (discount != null && discount > 0.005) ||
        (subtotal != null && total != null && (subtotal - total).abs() > 0.005);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tu pedido',
                      style: FastGoType.shopDisplay(
                        17,
                        color: colors.text,
                        tracking: -0.02,
                      ),
                    ),
                    if (effectiveCode != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '#$effectiveCode',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: FastGoType.text(
                          11.5,
                          weight: FontWeight.w600,
                          tabular: true,
                          letterSpacing: 0.4,
                          color: colors.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (totalItemCount > 0) ...[
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    countLabel,
                    style: FastGoType.text(
                      13,
                      weight: FontWeight.w500,
                      tabular: true,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
        ],
        for (var i = 0; i < items.length; i++) ...[
          _ReceiptItemRow(item: items[i]),
          if (i < items.length - 1)
            Divider(height: 1, thickness: 1, color: colors.line),
        ],
        if (showBreakdown) ...[
          Divider(height: 22, thickness: 1, color: colors.line),
          if (subtotal != null)
            _ReceiptSummaryRow(
              label: 'Subtotal',
              value: FastGoUi.money(subtotal),
            ),
          if (deliveryFee != null && deliveryFee > 0.005) ...[
            const SizedBox(height: 6),
            _ReceiptSummaryRow(
              label: 'Envío',
              value: FastGoUi.money(deliveryFee),
            ),
          ],
          if (discount != null && discount > 0.005) ...[
            const SizedBox(height: 6),
            _ReceiptSummaryRow(
              label: 'Descuento',
              value: '- ${FastGoUi.money(discount)}',
              valueColor: colors.delivered,
            ),
          ],
        ],
        Divider(height: 22, thickness: 1, color: colors.line),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              'Total',
              style: FastGoType.text(
                16,
                weight: FontWeight.w700,
                color: colors.text,
              ),
            ),
            Text(
              FastGoUi.money(order['total'] ?? 0),
              style: FastGoType.text(
                18,
                weight: FontWeight.w800,
                tabular: true,
                color: colors.accentText,
              ),
            ),
          ],
        ),
        if (showStubFooter) ...[
          const SizedBox(height: 16),
          _TicketStubBarcode(
            code: effectiveCode ?? _text(order['id']) ?? 'FASTGO',
          ),
        ],
      ],
    );
  }
}

/// Decorative tactile barcode footer strip and stub code positioned above the
/// physical serrated receipt bottom edge.
class _TicketStubBarcode extends StatelessWidget {
  const _TicketStubBarcode({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final normalized = code.toUpperCase();

    return RepaintBoundary(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 22,
            width: double.infinity,
            child: CustomPaint(
              painter: _BarcodeStubPainter(
                seedText: normalized,
                color: colors.text.withValues(alpha: 0.22),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'ORDEN · $normalized',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: FastGoType.text(
              10.5,
              weight: FontWeight.w600,
              tabular: true,
              letterSpacing: 1.4,
              color: colors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _BarcodeStubPainter extends CustomPainter {
  const _BarcodeStubPainter({required this.seedText, required this.color});

  final String seedText;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    var hash = 2166136261;
    for (final unit in seedText.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7fffffff;
    }

    const horizontalInset = 12.0;
    final usableWidth = size.width - horizontalInset * 2;
    if (usableWidth <= 0) return;

    var x = horizontalInset;
    var step = 0;
    while (x < size.width - horizontalInset - 2) {
      hash = ((hash * 1103515245) + 12345) & 0x7fffffff;
      final isEdgeGuard = step < 2 || x > size.width - horizontalInset - 10;
      final barWidth = isEdgeGuard
          ? 1.8
          : ((hash % 3) == 0 ? 2.6 : ((hash % 2) == 0 ? 1.6 : 1.0));
      final gap = ((hash >> 4) % 3) == 0 ? 3.2 : 2.1;
      final topOffset = (step % 5 == 0) ? 2.0 : 0.0;
      final barHeight = isEdgeGuard ? size.height : size.height - topOffset;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, topOffset * 0.5, barWidth, barHeight),
          const Radius.circular(0.8),
        ),
        paint,
      );
      x += barWidth + gap;
      step++;
    }
  }

  @override
  bool shouldRepaint(covariant _BarcodeStubPainter oldDelegate) =>
      oldDelegate.seedText != seedText || oldDelegate.color != color;
}

class _ReceiptItemRow extends StatelessWidget {
  const _ReceiptItemRow({required this.item});

  final Map item;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final qty = (item['qty'] as num?)?.toInt() ?? 1;
    final imageUrl = _text(item['image_url']);
    final name = _text(item['name']) ?? 'Producto';
    final variant = _text(item['variant'] ?? item['variant_name']);
    final notes = _text(item['notes']);
    final detailLine = [?variant, ?notes].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (imageUrl != null)
            FastGoImage(
              url: imageUrl,
              width: 38,
              height: 38,
              borderRadius: BorderRadius.circular(10),
              semanticLabel: name,
            )
          else
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.accent.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                '$qty×',
                style: FastGoType.text(
                  13,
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
                if (imageUrl != null)
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$qty× ',
                          style: FastGoType.text(
                            14,
                            weight: FontWeight.w700,
                            tabular: true,
                            color: colors.accentText,
                          ),
                        ),
                        TextSpan(text: name),
                      ],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: FastGoType.text(
                      14,
                      weight: FontWeight.w600,
                      height: 1.3,
                      color: colors.text,
                    ),
                  )
                else
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: FastGoType.text(
                      14,
                      weight: FontWeight.w600,
                      height: 1.3,
                      color: colors.text,
                    ),
                  ),
                if (detailLine.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    detailLine,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: FastGoType.text(
                      12.5,
                      height: 1.3,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            FastGoUi.money(item['line_total'] ?? 0),
            style: FastGoType.text(
              14,
              weight: FontWeight.w600,
              tabular: true,
              color: colors.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptSummaryRow extends StatelessWidget {
  const _ReceiptSummaryRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: FastGoType.text(13.5, color: colors.textSecondary)),
        Text(
          value,
          style: FastGoType.text(
            13.5,
            weight: FontWeight.w500,
            tabular: true,
            color: valueColor ?? colors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _OrderBottomBar extends StatelessWidget {
  const _OrderBottomBar({
    required this.isPaid,
    required this.total,
    required this.horizontalPadding,
    required this.onViewHistory,
  });

  final bool isPaid;
  final dynamic total;
  final double horizontalPadding;
  final VoidCallback onViewHistory;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final buttonBg = isDark ? colors.accent : const Color(0xFF241B17);
    const buttonFg = Color(0xFFFFF9F3);

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceRaised,
        border: Border(top: BorderSide(color: colors.line)),
      ),
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        12,
        horizontalPadding,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isPaid
                          ? Icons.check_circle_rounded
                          : Icons.payments_outlined,
                      size: 13,
                      color: isPaid ? colors.delivered : colors.textSecondary,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        isPaid ? 'Pago confirmado' : 'Pago contra entrega',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: FastGoType.text(
                          12,
                          weight: FontWeight.w600,
                          color: isPaid
                              ? colors.delivered
                              : colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  FastGoUi.money(total),
                  style: FastGoType.text(
                    17,
                    weight: FontWeight.w700,
                    tabular: true,
                    color: colors.text,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FastGoPressable(
            semanticLabel: 'Ver historial',
            onTap: onViewHistory,
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: buttonBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.history_rounded, size: 16, color: buttonFg),
                  const SizedBox(width: 7),
                  Text(
                    'Ver historial',
                    style: FastGoType.text(
                      14,
                      weight: FontWeight.w600,
                      color: buttonFg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FailureBanner extends StatelessWidget {
  final String title;
  final String? reason;

  const _FailureBanner({required this.title, required this.reason});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: colors.cancelled.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.cancelled.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.cancel_outlined,
              size: 18,
              color: colors.cancelled,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: FastGoType.text(
                    15,
                    weight: FontWeight.w700,
                    color: colors.cancelled,
                  ),
                ),
                if (reason != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    reason!,
                    style: FastGoType.text(
                      13.5,
                      height: 1.4,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderHistorySheet extends StatefulWidget {
  const _OrderHistorySheet({required this.orderId});
  final String orderId;
  @override
  State<_OrderHistorySheet> createState() => _OrderHistorySheetState();
}

class _OrderHistorySheetState extends State<_OrderHistorySheet> {
  late Future<List<Map<String, dynamic>>> _history = OrderService.getHistory(
    widget.orderId,
  );
  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .55,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Historial del pedido',
                style: FastGoType.shopDisplay(24, color: colors.text),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _history,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const FastGoLoading();
                  }
                  if (snapshot.hasError) {
                    return FastGoEmptyState(
                      icon: Icons.error_outline,
                      title: 'No se pudo cargar el historial',
                      message: 'Intenta nuevamente.',
                      onRetry: () => setState(
                        () =>
                            _history = OrderService.getHistory(widget.orderId),
                      ),
                    );
                  }
                  final events = snapshot.data ?? [];
                  if (events.isEmpty) {
                    return const FastGoEmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: 'Sin eventos registrados',
                      message: 'Aquí aparecerán los cambios de estado.',
                    );
                  }
                  return ListView.separated(
                    itemCount: events.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final event = events[events.length - index - 1];
                      final status = _text(event['new_status']) ?? '';
                      return ListTile(
                        leading: Icon(
                          statusIcon(status),
                          color: _statusInk(context, status),
                        ),
                        title: Text(statusLabel(status)),
                        subtitle: Text(_shortDate(event['created_at']) ?? ''),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Visual "Seguir pedido" affordance; the whole active order card handles taps.
class _TrackOrderButton extends StatelessWidget {
  final bool mapFirst;
  const _TrackOrderButton({required this.mapFirst});

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Container(
      key: const ValueKey('editorial-track-button'),
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: mapFirst ? colors.accent : const Color(0xFF241B17),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              mapFirst ? 'Abrir seguimiento' : 'Seguir pedido',
              style: FastGoType.text(
                14,
                weight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            mapFirst ? LucideIcons.navigation : LucideIcons.arrowRight,
            size: 20,
            color: Colors.white,
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../core/fastgo_colors.dart';
import '../../models/rider_models.dart';
import '../../providers/rider_dispatch_provider.dart';
import '../../widgets/fastgo_ui.dart';
import '../../widgets/rider/rider_widgets.dart';
import '../../widgets/rider/rider_type.dart';

/// Finished trips grouped by day, with what each day added up to.
class RiderHistoryScreen extends StatefulWidget {
  const RiderHistoryScreen({super.key});

  @override
  State<RiderHistoryScreen> createState() => _RiderHistoryScreenState();
}

class _RiderHistoryScreenState extends State<RiderHistoryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<RiderDispatchProvider>().loadHistory();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final state = context
        .select<
          RiderDispatchProvider,
          ({List<RiderTrip>? trips, bool loading})
        >((d) => (trips: d.history, loading: d.isLoadingHistory));
    final trips = state.trips;
    final pad = FastGoUi.pagePadding(context);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad.left - 6, 4, pad.right, 8),
              child: Row(
                children: [
                  const FastGoBackButton(),
                  const SizedBox(width: 8),
                  Text(
                    'Mis viajes',
                    style: RiderType.title(28, color: colors.text),
                  ),
                ],
              ),
            ),
            Expanded(
              child: trips == null
                  ? (state.loading
                        ? const FastGoLoading()
                        : FastGoEmptyState(
                            icon: LucideIcons.receiptText,
                            title: 'No pudimos cargar tu historial',
                            message: 'Revisa tu conexión e intenta de nuevo.',
                            onRetry: context
                                .read<RiderDispatchProvider>()
                                .loadHistory,
                          ))
                  : trips.isEmpty
                  ? const FastGoEmptyState(
                      icon: LucideIcons.receiptText,
                      title: 'Aún no tienes viajes',
                      message: 'Tus entregas completadas aparecerán aquí.',
                    )
                  : RefreshIndicator(
                      color: colors.accent,
                      onRefresh: context
                          .read<RiderDispatchProvider>()
                          .loadHistory,
                      child: _TripList(trips: trips),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TripList extends StatelessWidget {
  const _TripList({required this.trips});

  final List<RiderTrip> trips;

  static const _months = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  static String _dayLabel(DateTime day, DateTime today) {
    final diff = DateTime(
      today.year,
      today.month,
      today.day,
    ).difference(day).inDays;
    if (diff == 0) return 'Hoy';
    if (diff == 1) return 'Ayer';
    return '${day.day} ${_months[day.month - 1]}'
        '${day.year == today.year ? '' : ' ${day.year}'}';
  }

  @override
  Widget build(BuildContext context) {
    final groups = <DateTime, List<RiderTrip>>{};
    for (final trip in trips) {
      final at = trip.finishedAt;
      final key = at == null
          ? DateTime(0)
          : DateTime(at.year, at.month, at.day);
      groups.putIfAbsent(key, () => []).add(trip);
    }
    final today = DateTime.now();
    final pad = FastGoUi.pagePadding(context);
    final entries = groups.entries.toList();

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(pad.left, 4, pad.right, 32),
      itemCount: entries.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return _Summary(trips: trips);
        final entry = entries[index - 1];
        final total = entry.value.fold<double>(0, (s, t) => s + t.earnings);
        final delivered = entry.value.where((t) => t.delivered).length;
        return _DayCard(
          label: entry.key.year == 0
              ? 'Sin fecha'
              : _dayLabel(entry.key, today),
          total: total,
          delivered: delivered,
          trips: entry.value,
        );
      },
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.label,
    required this.total,
    required this.delivered,
    required this.trips,
  });

  final String label;
  final double total;
  final int delivered;
  final List<RiderTrip> trips;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final count = delivered == 1 ? '1 entrega' : '$delivered entregas';
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RiderSectionLabel('$label · $count', trailing: FastGoUi.money(total)),
          RiderCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < trips.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: 62,
                      color: colors.line,
                    ),
                  _TripRow(trip: trips[i]),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TripRow extends StatelessWidget {
  const _TripRow({required this.trip});

  final RiderTrip trip;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final at = trip.finishedAt;
    final time = at == null
        ? null
        : '${at.hour.toString().padLeft(2, '0')}:'
              '${at.minute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          RiderIconTile(
            icon: trip.delivered ? LucideIcons.check : LucideIcons.cornerUpLeft,
            color: trip.delivered ? colors.delivered : colors.cancelled,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trip.storeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RiderType.text(
                    15,
                    weight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
                Text(
                  [
                    ?time,
                    if (trip.dropArea != null) trip.dropArea!,
                    if (!trip.delivered) 'Devuelto',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RiderType.text(12, color: colors.textSecondary),
                ),
              ],
            ),
          ),
          Text(
            trip.delivered ? FastGoUi.money(trip.earnings) : '—',
            style: RiderType.text(
              15,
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

/// Dark headline card: what the listed trips added up to.
class _Summary extends StatelessWidget {
  const _Summary({required this.trips});

  final List<RiderTrip> trips;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final delivered = trips.where((t) => t.delivered).toList();
    final total = delivered.fold<double>(0, (sum, t) => sum + t.earnings);
    final returned = trips.length - delivered.length;
    final daily = <DateTime, double>{};
    for (final trip in delivered) {
      final at = trip.finishedAt;
      if (at == null) continue;
      final day = DateTime(at.year, at.month, at.day);
      daily.update(
        day,
        (amount) => amount + trip.earnings,
        ifAbsent: () => trip.earnings,
      );
    }
    final latest = daily.keys.toList()..sort((a, b) => b.compareTo(a));
    final chartDays = latest.take(7).toList().reversed.toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: FastGoColors.gradientBottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ganado en estos viajes',
              style: RiderType.text(
                13,
                weight: FontWeight.w600,
                color: const Color(0xB3FFFFFF),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              FastGoUi.money(total),
              style: RiderType.title(36, color: Colors.white, tabular: true),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _SummaryChip(
                  icon: LucideIcons.circleCheck,
                  text: delivered.length == 1
                      ? '1 entregado'
                      : '${delivered.length} entregados',
                  color: colors.discount,
                ),
                if (returned > 0)
                  _SummaryChip(
                    icon: LucideIcons.undo2,
                    text: returned == 1 ? '1 devuelto' : '$returned devueltos',
                    color: const Color(0xCCFFFFFF),
                  ),
              ],
            ),
            if (chartDays.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(
                'Ganancias por día registrado',
                style: RiderType.text(
                  13,
                  color: Colors.white,
                  weight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              _EarningsBars(days: chartDays, daily: daily),
            ],
          ],
        ),
      ),
    );
  }
}

/// Only dates present in the loaded history are plotted; no invented zero days.
class _EarningsBars extends StatelessWidget {
  const _EarningsBars({required this.days, required this.daily});

  final List<DateTime> days;
  final Map<DateTime, double> daily;

  @override
  Widget build(BuildContext context) {
    final peak = days.fold<double>(
      0,
      (max, day) => daily[day]! > max ? daily[day]! : max,
    );
    final colors = FastGoColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final day in days)
          Expanded(
            child: Semantics(
              label: '${day.day}/${day.month}: ${FastGoUi.money(daily[day]!)}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        FastGoUi.money(daily[day]!),
                        style: RiderType.text(
                          11,
                          color: Colors.white,
                          tabular: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    SizedBox(
                      height: 54,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          width: double.infinity,
                          height: peak == 0
                              ? 2
                              : 2 + 52 * (daily[day]! / peak).clamp(0.0, 1.0),
                          decoration: BoxDecoration(
                            color: day == days.last
                                ? colors.discount
                                : FastGoColors.light.lineStrong,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${day.day}/${day.month}',
                        style: RiderType.text(
                          11,
                          color: const Color(0xFFCCCCCC),
                          tabular: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0x1AFFFFFF),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            text,
            style: RiderType.text(12.5, weight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

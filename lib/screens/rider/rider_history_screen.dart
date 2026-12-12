import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../core/fastgo_colors.dart';
import '../../models/rider_models.dart';
import '../../providers/rider_dispatch_provider.dart';
import '../../widgets/fastgo_ui.dart';
import '../../widgets/rider/rider_type.dart';

const _months = [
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
DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);
String _date(DateTime date) =>
    '${date.day} ${_months[date.month - 1]} ${date.year}';
String _time(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
String _dayLabel(DateTime? date, DateTime now) {
  if (date == null) return 'Sin fecha';
  if (date == _day(now)) return 'Hoy';
  if (date == DateTime(now.year, now.month, now.day - 1)) return 'Ayer';
  return '${date.day} ${_months[date.month - 1]}${date.year == now.year ? '' : ' ${date.year}'}';
}

double _earnings(Iterable<RiderTrip> trips) =>
    trips.where((t) => t.delivered).fold(0.0, (sum, t) => sum + t.earnings);

enum _Period {
  seven('7 días', 7),
  thirty('30 días', 30),
  all('Todo', null);

  const _Period(this.label, this.days);
  final String label;
  final int? days;

  bool includes(RiderTrip trip, DateTime now) {
    if (days == null) return true;
    final at = trip.finishedAt;
    if (at == null) return false;
    final start = DateTime(now.year, now.month, now.day - days! + 1);
    final end = DateTime(now.year, now.month, now.day + 1);
    return !at.isBefore(start) && at.isBefore(end);
  }
}

class RiderHistoryScreen extends StatefulWidget {
  const RiderHistoryScreen({super.key});

  @override
  State<RiderHistoryScreen> createState() => _RiderHistoryScreenState();
}

class _RiderHistoryScreenState extends State<RiderHistoryScreen> {
  _Period _period = _Period.all;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<RiderDispatchProvider>().loadHistory();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    final state = context
        .select<
          RiderDispatchProvider,
          ({List<RiderTrip>? trips, bool loading})
        >((d) => (trips: d.history, loading: d.isLoadingHistory));
    final now = DateTime.now();
    final pad = FastGoUi.pagePadding(context);
    Future<void> refresh() =>
        context.read<RiderDispatchProvider>().loadHistory();
    final trips = state.trips;
    final filtered =
        (trips ?? const <RiderTrip>[])
            .where((trip) => _period.includes(trip, now))
            .toList()
          ..sort(
            (a, b) => (b.finishedAt ?? DateTime(0)).compareTo(
              a.finishedAt ?? DateTime(0),
            ),
          );
    final groups = <DateTime?, List<RiderTrip>>{};
    for (final trip in filtered) {
      final at = trip.finishedAt;
      groups.putIfAbsent(at == null ? null : _day(at), () => []).add(trip);
    }
    final entries = groups.entries.toList();

    return Scaffold(
      backgroundColor: c.surfaceRaised,
      appBar: AppBar(
        backgroundColor: c.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Atrás',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(LucideIcons.arrowLeft, size: 23),
        ),
        title: Text('Mis viajes', style: RiderType.title(22, color: c.text)),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: 'Actualizar historial',
            onPressed: state.loading ? null : refresh,
            icon: const Icon(LucideIcons.refreshCw, size: 21),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        top: false,
        child: trips == null
            ? (state.loading
                  ? const FastGoLoading()
                  : FastGoEmptyState(
                      icon: LucideIcons.receiptText,
                      title: 'No pudimos cargar tu historial',
                      message: 'Revisa tu conexión e intenta de nuevo.',
                      onRetry: refresh,
                    ))
            : RefreshIndicator(
                color: c.accent,
                onRefresh: refresh,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(pad.left, 10, pad.right, 0),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _PeriodSelector(
                              value: _period,
                              onChanged: (v) => setState(() => _period = v),
                            ),
                            const SizedBox(height: 26),
                            _Summary(
                              trips: filtered,
                              period: _period,
                              now: now,
                            ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: ColoredBox(
                        color: c.background,
                        child: const SizedBox(height: 8),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(pad.left, 22, pad.right, 8),
                      sliver: SliverToBoxAdapter(
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Actividad',
                                style: RiderType.title(23, color: c.text),
                              ),
                            ),
                            Text(
                              '${filtered.length} ${filtered.length == 1 ? 'viaje' : 'viajes'}',
                              style: RiderType.text(
                                13,
                                color: c.textSecondary,
                                tabular: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (entries.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: FastGoEmptyState(
                            icon: LucideIcons.receiptText,
                            title: 'Sin viajes en este período',
                            message:
                                'Prueba otro período o actualiza el historial.',
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.symmetric(horizontal: pad.left),
                        sliver: SliverList.builder(
                          itemCount: entries.length,
                          itemBuilder: (context, index) {
                            final entry = entries[index];
                            return _DayGroup(
                              day: entry.key,
                              now: now,
                              trips: entry.value,
                            );
                          },
                        ),
                      ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(pad.left, 18, pad.right, 24),
                      sliver: SliverToBoxAdapter(
                        child: Text(
                          'Resumen de los viajes cargados (hasta 50 registros). No representa tu saldo disponible.',
                          style: RiderType.text(
                            12,
                            color: c.textSecondary,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({required this.value, required this.onChanged});
  final _Period value;
  final ValueChanged<_Period> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    return Row(
      children: [
        for (final period in _Period.values) ...[
          if (period != _Period.values.first) const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              selected: period == value,
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => onChanged(period),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 4,
                  ),
                  decoration: BoxDecoration(
                    color: period == value ? c.text : c.background,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(
                    period.label,
                    textAlign: TextAlign.center,
                    style: RiderType.text(
                      14,
                      weight: FontWeight.w600,
                      color: period == value
                          ? c.surfaceRaised
                          : c.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.trips,
    required this.period,
    required this.now,
  });
  final List<RiderTrip> trips;
  final _Period period;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    final delivered = trips.where((t) => t.delivered).toList();
    final total = _earnings(delivered);
    final daily = <DateTime, double>{};
    for (final trip in delivered) {
      final at = trip.finishedAt;
      if (at != null) {
        daily.update(
          _day(at),
          (v) => v + trip.earnings,
          ifAbsent: () => trip.earnings,
        );
      }
    }
    final dates = daily.keys.toList()..sort();
    final shown = dates.reversed.take(7).toList().reversed.toList();
    final periodLabel = period.days == null
        ? 'Todos los viajes cargados'
        : '${_date(DateTime(now.year, now.month, now.day - period.days! + 1))} – ${_date(now)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ganancias por entregas',
          style: RiderType.text(
            14,
            color: c.textSecondary,
            weight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 5),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            FastGoUi.money(total),
            style: RiderType.title(44, color: c.text, tabular: true),
          ),
        ),
        const SizedBox(height: 5),
        Text(periodLabel, style: RiderType.text(12, color: c.textSecondary)),
        const SizedBox(height: 22),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _Metric(
                label: 'Entregas',
                value: '${delivered.length}',
                icon: LucideIcons.package,
              ),
            ),
            Container(width: 1, height: 50, color: c.line),
            const SizedBox(width: 18),
            Expanded(
              child: _Metric(
                label: 'Promedio por entrega',
                value: delivered.isEmpty
                    ? '—'
                    : FastGoUi.money(total / delivered.length),
                icon: LucideIcons.wallet,
              ),
            ),
          ],
        ),
        if (trips.length > delivered.length) ...[
          const SizedBox(height: 10),
          Text(
            '${trips.length - delivered.length} sin entrega completada',
            style: RiderType.text(12, color: c.textSecondary),
          ),
        ],
        if (shown.isNotEmpty) ...[
          const SizedBox(height: 22),
          Divider(color: c.line, height: 1),
          const SizedBox(height: 18),
          _EarningsChart(
            key: ValueKey(shown.join('|')),
            dates: shown,
            daily: daily,
          ),
        ],
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: c.accentText, size: 17),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: RiderType.text(12, color: c.textSecondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Text(value, style: RiderType.title(22, color: c.text, tabular: true)),
      ],
    );
  }
}

/// Interactive bars represent observed dates, not a continuous calendar.
class _EarningsChart extends StatefulWidget {
  const _EarningsChart({super.key, required this.dates, required this.daily});
  final List<DateTime> dates;
  final Map<DateTime, double> daily;
  @override
  State<_EarningsChart> createState() => _EarningsChartState();
}

class _EarningsChartState extends State<_EarningsChart> {
  DateTime? _selected;
  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    final dates = widget.dates;
    final selected = dates.contains(_selected) ? _selected! : dates.last;
    final peak = dates.fold<double>(
      0,
      (v, d) => widget.daily[d]! > v ? widget.daily[d]! : v,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ganancias por día registrado',
          style: RiderType.title(16, color: c.text),
        ),
        const SizedBox(height: 3),
        Text(
          'Últimas ${dates.length} fechas con entregas',
          style: RiderType.text(12, color: c.textSecondary),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              FastGoUi.money(widget.daily[selected]),
              style: RiderType.title(23, color: c.accentText, tabular: true),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _date(selected),
                textAlign: TextAlign.end,
                style: RiderType.text(12, color: c.textSecondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Stack(
          children: [
            Positioned.fill(
              bottom: 28,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < 3; i++) Divider(color: c.line, height: 1),
                ],
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final day in dates)
                  Expanded(
                    child: Semantics(
                      label:
                          '${_date(day)}: ${FastGoUi.money(widget.daily[day])}',
                      selected: day == selected,
                      button: true,
                      excludeSemantics: true,
                      onTap: () => setState(() => _selected = day),
                      child: InkWell(
                        onTap: () => setState(() => _selected = day),
                        child: Column(
                          children: [
                            SizedBox(
                              height: 98,
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  widthFactor: .53,
                                  child: Container(
                                    height: peak <= 0
                                        ? 1
                                        : (98 * widget.daily[day]! / peak)
                                              .clamp(1.0, 98.0)
                                              .toDouble(),
                                    decoration: BoxDecoration(
                                      color: day == selected
                                          ? c.accent
                                          : c.accent.withValues(alpha: .22),
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(5),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 9),
                            SizedBox(
                              height: 19,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${day.day}/${day.month}',
                                  style: RiderType.text(
                                    11,
                                    weight: day == selected
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color: day == selected
                                        ? c.accentText
                                        : c.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _DayGroup extends StatelessWidget {
  const _DayGroup({required this.day, required this.now, required this.trips});
  final DateTime? day;
  final DateTime now;
  final List<RiderTrip> trips;
  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 17, bottom: 9),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _dayLabel(day, now),
                  style: RiderType.title(15, color: c.text),
                ),
              ),
              Text(
                FastGoUi.money(_earnings(trips)),
                style: RiderType.text(
                  13,
                  color: c.textSecondary,
                  weight: FontWeight.w600,
                  tabular: true,
                ),
              ),
            ],
          ),
        ),
        for (final trip in trips) ...[
          _TripRow(trip: trip),
          Divider(color: c.line, height: 1, indent: 48),
        ],
      ],
    );
  }
}

class _TripRow extends StatelessWidget {
  const _TripRow({required this.trip});
  final RiderTrip trip;
  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    final at = trip.finishedAt;
    final completed = trip.delivered;
    final ink = completed ? c.delivered : c.cancelled;
    return InkWell(
      onTap: () => _showTrip(context, trip),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 15),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.background,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                completed ? LucideIcons.package : LucideIcons.undo2,
                size: 20,
                color: c.text,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trip.storeName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: RiderType.text(
                      15,
                      weight: FontWeight.w600,
                      color: c.text,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (at != null) _time(at),
                      if (trip.dropArea != null) trip.dropArea!,
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: RiderType.text(
                      12,
                      color: c.textSecondary,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(
                        completed
                            ? LucideIcons.check
                            : LucideIcons.cornerUpLeft,
                        color: ink,
                        size: 13,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          completed ? 'Entregado' : 'No completado',
                          style: RiderType.text(
                            11,
                            color: ink,
                            weight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  completed ? FastGoUi.money(trip.earnings) : '—',
                  style: RiderType.title(16, color: c.text, tabular: true),
                ),
                const SizedBox(height: 9),
                Icon(LucideIcons.chevronRight, size: 17, color: c.textTertiary),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

void _showTrip(BuildContext context, RiderTrip trip) {
  final c = FastGoColors.of(context);
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: c.surfaceRaised,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              trip.delivered ? 'Entrega completada' : 'Viaje no completado',
              style: RiderType.text(
                13,
                color: trip.delivered ? c.delivered : c.cancelled,
                weight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(trip.storeName, style: RiderType.title(25, color: c.text)),
            const SizedBox(height: 20),
            Text(
              'Ganancia de la entrega',
              style: RiderType.text(13, color: c.textSecondary),
            ),
            const SizedBox(height: 5),
            Text(
              FastGoUi.money(trip.delivered ? trip.earnings : 0),
              style: RiderType.title(34, color: c.text, tabular: true),
            ),
            const SizedBox(height: 20),
            Divider(color: c.line),
            if (trip.code.isNotEmpty)
              _DetailLine(label: 'Pedido', value: trip.code),
            if (trip.finishedAt != null)
              _DetailLine(
                label: 'Fecha y hora',
                value:
                    '${_date(trip.finishedAt!)} · ${_time(trip.finishedAt!)}',
              ),
            if (trip.dropArea != null)
              _DetailLine(label: 'Zona de entrega', value: trip.dropArea!),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cerrar'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: RiderType.text(14, color: c.textSecondary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: RiderType.text(14, color: c.text, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

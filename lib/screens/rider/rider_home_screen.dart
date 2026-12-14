import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/fastgo_colors.dart';
import '../../models/rider_models.dart';
import '../../providers/rider_dispatch_provider.dart';
import '../../providers/rider_session_provider.dart';
import '../../services/delivery_eta_calculator.dart';
import '../../services/rider_location_tracker.dart';
import '../../utils/rider_flow.dart';
import '../../widgets/fastgo_ui.dart';
import '../../widgets/auth_gate.dart';
import '../../widgets/legal_sheets.dart';
import '../../widgets/rider/rider_home_map.dart';
import '../../widgets/rider/rider_search_motion.dart';
import '../../widgets/rider/rider_type.dart';
import '../../widgets/rider/rider_widgets.dart';
import 'rider_delivery_screen.dart';
import 'rider_history_screen.dart';

/// High-contrast ink for map controls and active deliveries.
const Color _ink = FastGoColors.gradientBottom;

// Keep the actual city visible while there is no work to display.
double _waitingPanelHeight(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  final safe = MediaQuery.paddingOf(context);
  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
  final preferred = 306.0 + safe.bottom + 125 * math.max(0.0, scale - 1);
  return math.min(preferred, math.max(160.0, size.height - safe.top - 92));
}

/// Rider console home, laid out like a driver app: the city map fills the
/// screen, today's earnings float on top, and the bottom swaps between a
/// big "Conectarse" button (off shift) and a live sheet with deliveries in
/// progress and incoming offers (on shift).
class RiderHomeScreen extends StatelessWidget {
  const RiderHomeScreen({super.key, this.showMap = true});

  /// Widget tests run without the native map.
  final bool showMap;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: colors.background,
        body: Stack(
          children: [
            Positioned.fill(
              child: showMap
                  ? const _HomeMap()
                  : ColoredBox(color: colors.background),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: top + 110,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        colors.background.withValues(alpha: .92),
                        colors.background.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const Positioned.fill(child: _BottomArea()),
            const Positioned(
              top: 0,
              left: 0,
              child: _RiderGpsPromptListener(),
            ),
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [_TopBar(), _ErrorStrip()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Map ─────────────────────────────────────────────────────────────────

class _HomeMap extends StatelessWidget {
  const _HomeMap();

  static bool _samePool(List<RiderOrder> a, List<RiderOrder> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final dispatch = context.read<RiderDispatchProvider>();
    final live = context.select<RiderDispatchProvider, bool>((d) => d.isOnline);
    final waiting = context.select<RiderDispatchProvider, bool>(
      (d) => d.activeOrders.isEmpty && d.pool.isEmpty,
    );
    final size = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top;
    // Mirrors the bottom overlay: the sheet opens at half height, the
    // offline panel is about a third of the screen.
    final bottom = live
        ? (waiting
              ? _waitingPanelHeight(context)
              : size.height * _OnlineSheet.initialSize)
        : 310.0;
    return Selector<RiderDispatchProvider, List<RiderOrder>>(
      selector: (_, d) => d.pool,
      shouldRebuild: (a, b) => !_samePool(a, b),
      builder: (context, pool, _) => RiderHomeMap(
        fix: dispatch.tracker.fix,
        live: live,
        pickups: [for (final order in pool) ?order.pickupPoint],
        obscured: EdgeInsets.only(top: top + 72, bottom: bottom),
      ),
    );
  }
}

// ── Top bar ─────────────────────────────────────────────────────────────

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    final name = context.select<RiderDispatchProvider, String?>(
      (d) => d.profile?.firstName,
    );
    final session = context.read<RiderSessionProvider>();
    final display = name ?? '${session.user?['first_name'] ?? ''}'.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          _FloatingCircle(
            semanticLabel: 'Mi perfil',
            onTap: () => _showProfileSheet(context),
            child: Text(
              FastGoUi.initials(display.isEmpty ? 'FastGo' : display),
              style: RiderType.text(
                15,
                weight: FontWeight.w800,
                color: FastGoColors.of(context).accentText,
              ),
            ),
          ),
          const Expanded(child: Center(child: _EarningsPill())),
          const _RefreshButton(),
        ],
      ),
    );
  }
}

class _FloatingCircle extends StatelessWidget {
  const _FloatingCircle({
    required this.semanticLabel,
    required this.onTap,
    required this.child,
  });

  final String semanticLabel;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return FastGoPressable(
      semanticLabel: semanticLabel,
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.surfaceRaised,
          boxShadow: const [
            BoxShadow(
              color: Color(0x20000000),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: ExcludeSemantics(child: child),
      ),
    );
  }
}

/// Today's take, counting up whenever it changes. Opens the trip history.
class _EarningsPill extends StatelessWidget {
  const _EarningsPill();

  @override
  Widget build(BuildContext context) {
    final earnings = context.select<RiderDispatchProvider, double?>(
      (d) => d.profile?.todayEarnings,
    );
    final reduce = AppMotion.reduceMotion(context);
    final label = earnings == null ? '—' : FastGoUi.money(earnings);
    return FastGoPressable(
      semanticLabel: 'Ganado hoy $label. Ver mis viajes',
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const RiderHistoryScreen()),
      ),
      child: Container(
        height: 48,
        padding: const EdgeInsets.fromLTRB(18, 0, 14, 0),
        decoration: BoxDecoration(
          color: _ink,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x24000000),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Hoy',
                style: RiderType.text(
                  12,
                  weight: FontWeight.w600,
                  color: const Color(0x99FFFFFF),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: earnings == null
                    ? Text(label, style: _pillAmount)
                    : TweenAnimationBuilder<double>(
                        tween: Tween(end: earnings),
                        duration: reduce
                            ? Duration.zero
                            : const Duration(milliseconds: 700),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) => Text(
                          FastGoUi.money(value),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _pillAmount,
                        ),
                      ),
              ),
              const SizedBox(width: 4),
              const Icon(
                LucideIcons.chevronRight,
                size: 18,
                color: Color(0x99FFFFFF),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static final TextStyle _pillAmount = RiderType.title(
    18,
    color: Colors.white,
    tabular: true,
  );
}

class _RefreshButton extends StatelessWidget {
  const _RefreshButton();

  @override
  Widget build(BuildContext context) {
    final loading = context.select<RiderDispatchProvider, bool>(
      (d) => d.isLoading,
    );
    final colors = FastGoColors.of(context);
    return _FloatingCircle(
      semanticLabel: 'Actualizar pedidos',
      onTap: loading ? null : context.read<RiderDispatchProvider>().refresh,
      child: loading
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.accent,
              ),
            )
          : Icon(LucideIcons.refreshCw, color: colors.text, size: 22),
    );
  }
}

class _ErrorStrip extends StatelessWidget {
  const _ErrorStrip();

  @override
  Widget build(BuildContext context) {
    final error = context.select<RiderDispatchProvider, String?>(
      (d) => d.error,
    );
    if (error == null) return const SizedBox.shrink();
    final colors = FastGoColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
          decoration: BoxDecoration(
            color: colors.surfaceRaised,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.cancelled.withValues(alpha: .35)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x18000000),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(LucideIcons.circleAlert, color: colors.cancelled, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  error,
                  style: RiderType.text(
                    13,
                    weight: FontWeight.w600,
                    color: colors.cancelled,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Cerrar aviso',
                onPressed: context.read<RiderDispatchProvider>().clearError,
                icon: Icon(LucideIcons.x, size: 18, color: colors.cancelled),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Bottom area: offline panel ⇄ online sheet ───────────────────────────

class _BottomArea extends StatelessWidget {
  const _BottomArea();

  @override
  Widget build(BuildContext context) {
    final state = context
        .select<
          RiderDispatchProvider,
          ({bool online, bool ready, bool waiting})
        >(
          (d) => (
            online: d.isOnline,
            ready: d.profile != null,
            waiting: d.activeOrders.isEmpty && d.pool.isEmpty,
          ),
        );
    final reduce = AppMotion.reduceMotion(context);
    final Widget child;
    if (!state.ready) {
      child = const Align(
        key: ValueKey('loading'),
        alignment: Alignment.bottomCenter,
        child: _LoadingPanel(),
      );
    } else if (state.online) {
      child = state.waiting
          ? const Align(
              key: ValueKey('waiting'),
              alignment: Alignment.bottomCenter,
              child: _WaitingPanel(),
            )
          : const _OnlineSheet(key: ValueKey('online'));
    } else {
      // Scrolls only when a small phone with large text can't fit it.
      child = const Align(
        key: ValueKey('offline'),
        alignment: Alignment.bottomCenter,
        child: SingleChildScrollView(
          clipBehavior: Clip.none,
          child: _OfflinePanel(),
        ),
      );
    }
    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => SlideTransition(
        position: Tween(
          begin: const Offset(0, .35),
          end: Offset.zero,
        ).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      child: child,
    );
  }
}

/// Rounded white panel that rises from the bottom edge.
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      width: double.infinity,
      padding:
          padding ?? EdgeInsets.fromLTRB(20, 20, 20, math.max(bottom, 16) + 8),
      decoration: BoxDecoration(
        color: colors.surfaceRaised,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 30,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _LoadingPanel extends StatelessWidget {
  const _LoadingPanel();

  @override
  Widget build(BuildContext context) {
    return const _Panel(
      child: SizedBox(height: 120, child: Center(child: FastGoLoading())),
    );
  }
}

class _OfflinePanel extends StatelessWidget {
  const _OfflinePanel();

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final state = context
        .select<RiderDispatchProvider, ({RiderProfile? profile, bool busy})>(
          (d) => (profile: d.profile, busy: d.isTogglingShift),
        );
    final profile = state.profile;
    final dispatch = context.read<RiderDispatchProvider>();
    final bottom = MediaQuery.paddingOf(context).bottom;

    return _Panel(
      padding: EdgeInsets.fromLTRB(20, 4, 20, math.max(bottom, 16) + 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Handle(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: colors.textTertiary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Estás desconectado',
                  style: RiderType.title(26, color: colors.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Conéctate para recibir pedidos listos cerca de ti.',
            style: RiderType.text(14, color: colors.textSecondary, height: 1.4),
          ),
          if (profile != null) ...[
            const SizedBox(height: 16),
            Divider(height: 1, color: colors.line),
            const SizedBox(height: 16),
            _IdentityRow(profile: profile),
            const SizedBox(height: 12),
            _StatsRow(profile: profile),
          ],
          const SizedBox(height: 16),
          RiderButton(
            label: 'Conectarse',
            icon: LucideIcons.power,
            highlighted: true,
            loading: state.busy,
            onPressed: profile == null
                ? null
                : () {
                    unawaited(HapticFeedback.mediumImpact());
                    unawaited(dispatch.setOnline(true));
                  },
          ),
        ],
      ),
    );
  }
}

class _IdentityRow extends StatelessWidget {
  const _IdentityRow({required this.profile});

  final RiderProfile profile;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final vehicle = [profile.vehicleLabel, ?profile.vehiclePlate].join(' · ');
    final rating = profile.ratingAvg;
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: colors.accent.withValues(alpha: .1),
          ),
          child: Icon(
            Icons.two_wheeler_rounded,
            color: colors.accentText,
            size: 22,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hola, ${profile.firstName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RiderType.text(
                  16,
                  weight: FontWeight.w800,
                  color: colors.text,
                ),
              ),
              Text(
                vehicle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RiderType.text(13, color: colors.textSecondary),
              ),
            ],
          ),
        ),
        if (rating != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: colors.discount.withValues(alpha: .22),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.star, size: 16, color: colors.text),
                const SizedBox(width: 3),
                Text(
                  rating.toStringAsFixed(1),
                  semanticsLabel: 'Calificación ${rating.toStringAsFixed(1)}',
                  style: RiderType.text(
                    13,
                    weight: FontWeight.w800,
                    tabular: true,
                    color: colors.text,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.profile});

  final RiderProfile profile;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _StatTile(value: '${profile.todayDeliveries}', label: 'Entregas hoy'),
        const SizedBox(width: 8),
        _StatTile(
          value: FastGoUi.money(profile.todayTips),
          label: 'Propinas hoy',
        ),
        const SizedBox(width: 8),
        _StatTile(value: '${profile.totalDeliveries}', label: 'En total'),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Expanded(
      child: Semantics(
        label: '$label: $value',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: RiderType.title(19, color: colors.text, tabular: true),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RiderType.text(11.5, color: colors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Online sheet ────────────────────────────────────────────────────────

/// Search Live: a compact state display over the actual city map.
class _WaitingPanel extends StatelessWidget {
  const _WaitingPanel();

  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    final dispatch = context.read<RiderDispatchProvider>();
    final state = context
        .select<
          RiderDispatchProvider,
          ({int today, double? rating, bool busy, bool healthy})
        >(
          (d) => (
            today: d.profile?.todayDeliveries ?? 0,
            rating: d.profile?.ratingAvg,
            busy: d.isTogglingShift,
            healthy: d.error == null,
          ),
        );
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: _waitingPanelHeight(context)),
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: c.surfaceRaised,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: c.text.withValues(alpha: .08),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 9, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    key: const ValueKey('rider-search-handle'),
                    width: 28,
                    height: 4,
                    decoration: BoxDecoration(
                      color: c.lineStrong,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
                const SizedBox(height: 17),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: c.delivered,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'En línea',
                        style: RiderType.text(
                          12,
                          weight: FontWeight.w600,
                          color: c.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _WaitingGps(dispatch: dispatch),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Flexible(
                  child: SingleChildScrollView(
                    primary: false,
                    child: RiderSearchMotion(
                      active: state.healthy && !state.busy,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Divider(height: 1, color: c.line),
                const SizedBox(height: 9),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 3,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${state.today}',
                            style: RiderType.text(
                              14,
                              color: c.text,
                              weight: FontWeight.w700,
                              tabular: true,
                            ),
                          ),
                          TextSpan(
                            text: state.today == 1
                                ? ' entrega hoy'
                                : ' entregas hoy',
                          ),
                        ],
                      ),
                      style: RiderType.text(12, color: c.textSecondary),
                    ),
                    if (state.rating != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.star, size: 16, color: c.accentText),
                          const SizedBox(width: 5),
                          Text(
                            state.rating!.toStringAsFixed(1),
                            semanticsLabel:
                                'Calificación ${state.rating!.toStringAsFixed(1)} de 5',
                            style: RiderType.text(
                              14,
                              weight: FontWeight.w700,
                              color: c.text,
                              tabular: true,
                            ),
                          ),
                        ],
                      ),
                    TextButton(
                      onPressed: state.busy
                          ? null
                          : () => unawaited(dispatch.setOnline(false)),
                      style: TextButton.styleFrom(
                        foregroundColor: c.accentText,
                        backgroundColor: c.background,
                        minimumSize: const Size(76, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: state.busy
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(LucideIcons.power, size: 16),
                                const SizedBox(width: 5),
                                Text(
                                  'Salir',
                                  style: RiderType.text(
                                    13,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WaitingGps extends StatelessWidget {
  const _WaitingGps({required this.dispatch});
  final RiderDispatchProvider dispatch;

  @override
  Widget build(BuildContext context) {
    final c = FastGoColors.of(context);
    return ValueListenableBuilder<RiderGpsState>(
      valueListenable: dispatch.tracker.state,
      builder: (context, gps, _) {
        final (icon, label, color, retry) = switch (gps) {
          RiderGpsState.live => (
            LucideIcons.locateFixed,
            'GPS activo',
            c.delivered,
            false,
          ),
          RiderGpsState.searching => (
            LucideIcons.locate,
            'Buscando GPS…',
            c.textSecondary,
            false,
          ),
          RiderGpsState.denied => (
            LucideIcons.locateOff,
            'Permitir GPS',
            c.cancelled,
            true,
          ),
          RiderGpsState.serviceDisabled => (
            LucideIcons.mapPinOff,
            'Activar GPS',
            c.cancelled,
            true,
          ),
          RiderGpsState.off => (
            LucideIcons.locate,
            'GPS en pausa',
            c.textTertiary,
            false,
          ),
        };
        final row = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 15),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.end,
                style: RiderType.text(
                  11,
                  color: color,
                  weight: FontWeight.w500,
                ),
              ),
            ),
          ],
        );
        return retry
            ? InkWell(
                onTap: dispatch.tracker.retry,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: row,
                ),
              )
            : row;
      },
    );
  }
}

class _OnlineSheet extends StatelessWidget {
  const _OnlineSheet({super.key});

  static const double initialSize = .5;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final height = MediaQuery.sizeOf(context).height;
    // Fully open, the sheet stops under the floating top bar.
    final maxSize = height <= 0
        ? .9
        : (1 - (MediaQuery.paddingOf(context).top + 72) / height).clamp(
            initialSize + .05,
            .92,
          );
    return DraggableScrollableSheet(
      initialChildSize: initialSize,
      minChildSize: .24,
      maxChildSize: maxSize,
      snap: true,
      snapSizes: const [initialSize],
      builder: (context, controller) => DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceRaised,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000),
              blurRadius: 30,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: CustomScrollView(
            controller: controller,
            slivers: [
              const SliverToBoxAdapter(child: _Handle()),
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(20, 4, 20, 0),
                sliver: SliverToBoxAdapter(child: _OnlineHeader()),
              ),
              const _ActiveSection(),
              const _PoolSection(),
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(20, 24, 20, 0),
                sliver: SliverToBoxAdapter(child: _ShiftInfo()),
              ),
              SliverToBoxAdapter(child: SizedBox(height: bottom + 24)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 5,
        margin: const EdgeInsets.only(top: 10, bottom: 12),
        decoration: BoxDecoration(
          color: FastGoColors.of(context).lineStrong,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}

class _OnlineHeader extends StatelessWidget {
  const _OnlineHeader();

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final dispatch = context.read<RiderDispatchProvider>();
    final state = context
        .select<RiderDispatchProvider, ({int active, int pool, bool busy})>(
          (d) => (
            active: d.activeOrders.length,
            pool: d.pool.length,
            busy: d.isTogglingShift,
          ),
        );
    final subtitle = state.active > 0
        ? (state.active == 1
              ? 'Tienes 1 entrega en curso'
              : 'Tienes ${state.active} entregas en curso')
        : state.pool == 0
        ? 'Buscando pedidos cerca de ti'
        : (state.pool == 1
              ? '1 pedido listo para recoger'
              : '${state.pool} pedidos listos para recoger');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _Pulse(
              color: colors.delivered,
              rings: 1,
              extent: 30,
              innerFraction: .34,
              active: true,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: colors.delivered,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.surfaceRaised, width: 2),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Estás en línea',
                    style: RiderType.title(24, color: colors.text),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RiderType.text(13.5, color: colors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _DisconnectButton(
              busy: state.busy,
              onTap: () => unawaited(dispatch.setOnline(false)),
            ),
          ],
        ),
        if (state.active == 0 && state.pool == 0) ...[
          const SizedBox(height: 14),
          const _ScanBar(),
        ],
      ],
    );
  }
}

/// GPS status and today's numbers, under the work in the sheet.
class _ShiftInfo extends StatelessWidget {
  const _ShiftInfo();

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final dispatch = context.read<RiderDispatchProvider>();
    final state = context
        .select<
          RiderDispatchProvider,
          ({bool sharing, int today, double? rating})
        >(
          (d) => (
            sharing: d.hasActiveDeliveries,
            today: d.profile?.todayDeliveries ?? 0,
            rating: d.profile?.ratingAvg,
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          RiderGpsIndicator(
            state: dispatch.tracker.state,
            sharing: state.sharing,
            onFix: dispatch.tracker.retry,
          ),
          Divider(
            height: 1,
            thickness: 1,
            indent: 16,
            endIndent: 16,
            color: colors.line,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: _InlineStat(
                    icon: LucideIcons.circleCheck,
                    text: state.today == 1
                        ? '1 entrega hoy'
                        : '${state.today} entregas hoy',
                  ),
                ),
                if (state.rating != null) ...[
                  const SizedBox(width: 12),
                  _InlineStat(
                    icon: LucideIcons.star,
                    text: '${state.rating!.toStringAsFixed(1)} de 5',
                    shrinks: false,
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

class _InlineStat extends StatelessWidget {
  const _InlineStat({
    required this.icon,
    required this.text,
    this.shrinks = true,
  });

  final IconData icon;
  final String text;

  /// Ellipsizes inside a bounded parent; off for intrinsic-width use.
  final bool shrinks;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final label = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: RiderType.text(
        13,
        weight: FontWeight.w700,
        tabular: true,
        color: colors.text,
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: colors.accent),
        const SizedBox(width: 8),
        if (shrinks) Flexible(child: label) else label,
      ],
    );
  }
}

class _DisconnectButton extends StatelessWidget {
  const _DisconnectButton({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return FastGoPressable(
      semanticLabel: 'Desconectarse',
      onTap: busy ? null : onTap,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _ink,
          borderRadius: BorderRadius.circular(20),
        ),
        child: busy
            ? const Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.power, size: 16, color: colors.discount),
                  const SizedBox(width: 6),
                  Text(
                    'Salir',
                    style: RiderType.text(
                      13,
                      weight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ── Active deliveries ───────────────────────────────────────────────────

class _ActiveSection extends StatelessWidget {
  const _ActiveSection();

  @override
  Widget build(BuildContext context) {
    final active = context.select<RiderDispatchProvider, List<RiderOrder>>(
      (d) => d.activeOrders,
    );
    if (active.isEmpty) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      sliver: SliverList.list(
        children: [
          RiderSectionLabel(
            active.length == 1 ? 'Entrega en curso' : 'Entregas en curso',
            trailing: active.length == 1 ? null : '${active.length}',
          ),
          for (var i = 0; i < active.length; i++)
            Padding(
              key: ValueKey('active_${active[i].id}'),
              padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
              child: _Entrance(
                index: i,
                child: _ActiveDeliveryCard(order: active[i]),
              ),
            ),
        ],
      ),
    );
  }
}

/// The trip in progress, on the dark brand surface so it reads first.
class _ActiveDeliveryCard extends StatelessWidget {
  const _ActiveDeliveryCard({required this.order});

  final RiderOrder order;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final toStore = order.headsToStore;
    final place = toStore
        ? (order.branchName ?? order.storeName)
        : (order.customerName ?? 'Cliente');
    final address = toStore
        ? order.pickupAddress
        : [
            order.dropAddress,
            order.dropDistrict,
          ].whereType<String>().join(', ');
    final warn = order.status == 'failed_delivery';
    void open() => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RiderDeliveryScreen(orderId: order.id),
      ),
    );

    return FastGoPressable(
      semanticLabel: '${riderLegTitle(order.status)}: $place',
      onTap: open,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: _ink,
          border: warn ? Border.all(color: colors.cancelled, width: 1.5) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '#${order.code}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: RiderType.text(
                11.5,
                weight: FontWeight.w700,
                tabular: true,
                letterSpacing: .3,
                color: const Color(0x99FFFFFF),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              riderLegTitle(order.status),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: RiderType.title(23, color: Colors.white),
            ),
            const SizedBox(height: 14),
            RiderStageTrack(status: order.status, onDark: true),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors.discount,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    toStore ? LucideIcons.store : LucideIcons.mapPin,
                    color: colors.onDiscount,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        place,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RiderType.text(
                          16,
                          weight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      if (address != null && address.isNotEmpty)
                        Text(
                          address,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: RiderType.text(
                            13,
                            color: const Color(0xB3FFFFFF),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (order.collectsCash) ...[
              const SizedBox(height: 14),
              _DarkChip(
                icon: LucideIcons.banknote,
                text: 'Cobra ${FastGoUi.money(order.totalAmount)} en efectivo',
                color: colors.discount,
              ),
            ],
            const SizedBox(height: 16),
            ExcludeSemantics(
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(LucideIcons.navigation, size: 18, color: _ink),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Ver ruta y detalles',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RiderType.text(
                          14,
                          weight: FontWeight.w800,
                          color: _ink,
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
    );
  }
}

class _DarkChip extends StatelessWidget {
  const _DarkChip({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RiderType.text(
                  13,
                  weight: FontWeight.w700,
                  tabular: true,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Pool ────────────────────────────────────────────────────────────────

class _PoolSection extends StatelessWidget {
  const _PoolSection();

  @override
  Widget build(BuildContext context) {
    final pool = context.select<RiderDispatchProvider, List<RiderOrder>>(
      (d) => d.pool,
    );
    if (pool.isEmpty) {
      return const SliverPadding(
        padding: EdgeInsets.fromLTRB(20, 28, 20, 0),
        sliver: SliverToBoxAdapter(child: _Searching()),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      sliver: SliverList.list(
        children: [
          RiderSectionLabel('Pedidos disponibles', trailing: '${pool.length}'),
          for (var i = 0; i < pool.length; i++)
            Padding(
              key: ValueKey('offer_${pool[i].id}'),
              padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
              child: _Entrance(
                index: i,
                child: _OfferCard(order: pool[i]),
              ),
            ),
        ],
      ),
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.order});

  final RiderOrder order;

  Future<void> _accept(BuildContext context) async {
    final dispatch = context.read<RiderDispatchProvider>();
    final navigator = Navigator.of(context);
    final accepted = await dispatch.accept(order);
    if (accepted == null) return;
    unawaited(HapticFeedback.heavyImpact());
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => RiderDeliveryScreen(orderId: accepted.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final dispatch = context.read<RiderDispatchProvider>();
    final busy = context.select<RiderDispatchProvider, bool>(
      (d) => d.isBusy(order.id),
    );
    final readyMinutes = order.readyAt == null
        ? null
        : DateTime.now().difference(order.readyAt!).inMinutes;
    final route = order.distanceKm == null
        ? null
        : '${order.distanceKm!.toStringAsFixed(1)} km de recorrido'
              '${order.estimatedMinutes == null ? '' : ' · ~${order.estimatedMinutes} min'}';
    final items = order.itemsCount == 1
        ? '1 producto'
        : '${order.itemsCount} productos';

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: colors.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ganancia',
                      style: RiderType.text(
                        12,
                        weight: FontWeight.w600,
                        color: colors.textSecondary,
                      ),
                    ),
                    Text(
                      FastGoUi.money(order.tripEarnings),
                      style: RiderType.title(
                        34,
                        color: colors.text,
                        tabular: true,
                      ),
                    ),
                    if (order.tip > 0)
                      Text(
                        'Incluye propina ${FastGoUi.money(order.tip)}',
                        style: RiderType.text(
                          12.5,
                          weight: FontWeight.w700,
                          color: colors.delivered,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _DistanceToPickup(order: order),
            ],
          ),
          const SizedBox(height: 16),
          _RouteTimeline(
            pickupTitle: order.storeName,
            pickupSubtitle: [
              order.branchName,
              order.pickupAddress,
            ].whereType<String>().toSet().join(' · '),
            dropTitle: order.dropArea.isEmpty
                ? 'Entrega'
                : 'Entrega en ${order.dropArea}',
            dropSubtitle: route,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              RiderTag(icon: LucideIcons.shoppingBag, text: items),
              if (readyMinutes != null)
                RiderTag(
                  icon: LucideIcons.clock,
                  text: readyMinutes < 1
                      ? 'Listo ahora'
                      : 'Listo hace $readyMinutes min',
                ),
              if (order.collectsCash)
                CashBadge(
                  amount: FastGoUi.money(order.totalAmount),
                  compact: true,
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Tooltip(
                message: 'Ocultar este pedido',
                child: FastGoPressable(
                  semanticLabel: 'Ocultar este pedido',
                  onTap: busy ? null : () => dispatch.skip(order.id),
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: colors.line),
                    ),
                    child: Icon(LucideIcons.x, color: colors.textSecondary),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: RiderButton(
                  label: 'Aceptar pedido',
                  icon: LucideIcons.check,
                  highlighted: true,
                  loading: busy,
                  onPressed: busy ? null : () => _accept(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Pickup → drop-off as two stops joined by a dashed line.
class _RouteTimeline extends StatelessWidget {
  const _RouteTimeline({
    required this.pickupTitle,
    required this.pickupSubtitle,
    required this.dropTitle,
    required this.dropSubtitle,
  });

  final String pickupTitle;
  final String pickupSubtitle;
  final String dropTitle;
  final String? dropSubtitle;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    Widget stop({
      required Widget marker,
      required String title,
      required String? subtitle,
    }) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 20, height: 20, child: Center(child: marker)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RiderType.text(
                    15,
                    weight: FontWeight.w700,
                    color: colors.text,
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: RiderType.text(13, color: colors.textSecondary),
                  ),
              ],
            ),
          ),
        ],
      );
    }

    return Stack(
      children: [
        Positioned(
          left: 9,
          top: 16,
          bottom: 16,
          child: CustomPaint(
            size: const Size(2, double.infinity),
            painter: _DashPainter(colors.lineStrong),
          ),
        ),
        Column(
          children: [
            stop(
              marker: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.surfaceRaised,
                  border: Border.all(color: colors.accent, width: 4),
                ),
              ),
              title: pickupTitle,
              subtitle: pickupSubtitle,
            ),
            const SizedBox(height: 14),
            stop(
              marker: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: _ink,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              title: dropTitle,
              subtitle: dropSubtitle,
            ),
          ],
        ),
      ],
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const dash = 4.0;
    const gap = 4.0;
    for (var y = 0.0; y < size.height; y += dash + gap) {
      canvas.drawLine(
        Offset(1, y),
        Offset(1, math.min(y + dash, size.height)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashPainter oldDelegate) => oldDelegate.color != color;
}

/// Straight-line distance from the rider to the pickup, rebuilt only by GPS.
class _DistanceToPickup extends StatelessWidget {
  const _DistanceToPickup({required this.order});

  final RiderOrder order;

  @override
  Widget build(BuildContext context) {
    final pickup = order.pickupPoint;
    if (pickup == null) return const SizedBox.shrink();
    final tracker = context.read<RiderDispatchProvider>().tracker;
    final colors = FastGoColors.of(context);
    return ValueListenableBuilder<RiderFix?>(
      valueListenable: tracker.fix,
      builder: (context, fix, _) {
        if (fix == null) return const SizedBox.shrink();
        final meters = DeliveryEtaCalculator.haversineMeters(
          fix.lat,
          fix.lng,
          pickup.lat,
          pickup.lng,
        );
        final text = meters < 1000
            ? '${(meters / 10).round() * 10} m'
            : '${(meters / 1000).toStringAsFixed(1)} km';
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: colors.accent.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.navigation, size: 14, color: colors.accentText),
              const SizedBox(width: 4),
              Text(
                'a $text',
                semanticsLabel: 'Tienda a $text',
                style: RiderType.text(
                  12.5,
                  weight: FontWeight.w800,
                  tabular: true,
                  color: colors.accentText,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Empty pool while on shift: a radar sweeping around the rider.
class _Searching extends StatelessWidget {
  const _Searching();

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Column(
      children: [
        _Pulse(
          color: colors.accent,
          rings: 3,
          extent: 150,
          innerFraction: .36,
          active: true,
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.accent,
              border: Border.all(color: colors.surfaceRaised, width: 4),
            ),
            child: const Icon(
              Icons.two_wheeler_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Buscando pedidos…',
          textAlign: TextAlign.center,
          style: RiderType.title(19, color: colors.text),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Cuando una tienda tenga un pedido listo aparecerá aquí y tu '
            'teléfono vibrará.',
            textAlign: TextAlign.center,
            style: RiderType.text(14, color: colors.textSecondary, height: 1.4),
          ),
        ),
      ],
    );
  }
}

// ── Motion ──────────────────────────────────────────────────────────────

/// Slide-and-fade entrance for cards arriving in the sheet.
class _Entrance extends StatelessWidget {
  const _Entrance({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduceMotion(context)) return child;
    return child
        .animate(delay: Duration(milliseconds: 70 * math.min(index, 4)))
        .fadeIn(duration: 320.ms, curve: Curves.easeOut)
        .slideY(
          begin: .12,
          end: 0,
          duration: 420.ms,
          curve: Curves.easeOutCubic,
        );
  }
}

/// Sweeping brand line under the "en línea" header while waiting for work.
class _ScanBar extends StatefulWidget {
  const _ScanBar();

  @override
  State<_ScanBar> createState() => _ScanBarState();
}

class _ScanBarState extends State<_ScanBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final run =
        TickerMode.valuesOf(context).enabled &&
        !AppMotion.reduceMotion(context);
    if (run && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!run) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return RepaintBoundary(
      child: SizedBox(
        height: 4,
        width: double.infinity,
        child: CustomPaint(
          painter: _ScanPainter(
            progress: _controller,
            track: colors.line,
            color: colors.accent,
          ),
        ),
      ),
    );
  }
}

class _ScanPainter extends CustomPainter {
  _ScanPainter({
    required this.progress,
    required this.track,
    required this.color,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, radius),
      Paint()..color = track,
    );
    final segment = size.width * .32;
    final t = Curves.easeInOut.transform(progress.value);
    final left = -segment + (size.width + segment) * t;
    final rect = Rect.fromLTWH(left, 0, segment, size.height);
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(Offset.zero & size, radius))
      ..drawRRect(
        RRect.fromRectAndRadius(rect, radius),
        Paint()
          ..shader = LinearGradient(
            colors: [
              color.withValues(alpha: 0),
              color,
              color.withValues(alpha: 0),
            ],
          ).createShader(rect),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ScanPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.track != track;
}

/// Expanding rings behind [child]. Painted on its own layer and paused when
/// the route is hidden or the OS asks for reduced motion.
class _Pulse extends StatefulWidget {
  const _Pulse({
    required this.color,
    required this.rings,
    required this.extent,
    required this.innerFraction,
    required this.active,
    required this.child,
  });

  final Color color;
  final int rings;

  /// Square side the rings grow into.
  final double extent;

  /// Ring start radius as a fraction of [extent] / 2.
  final double innerFraction;
  final bool active;
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  void _sync() {
    final run =
        widget.active &&
        TickerMode.valuesOf(context).enabled &&
        !AppMotion.reduceMotion(context);
    if (run && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!run && _controller.isAnimating) {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _Pulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.extent,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _RingsPainter(
                  progress: _controller,
                  color: widget.color,
                  rings: widget.rings,
                  innerFraction: widget.innerFraction,
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter({
    required this.progress,
    required this.color,
    required this.rings,
    required this.innerFraction,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final int rings;
  final double innerFraction;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress.value == 0 && progress.status != AnimationStatus.forward) {
      return;
    }
    final center = size.center(Offset.zero);
    final maxRadius = size.shortestSide / 2;
    final minRadius = maxRadius * innerFraction;
    for (var i = 0; i < rings; i++) {
      final t = (progress.value + i / rings) % 1;
      final eased = Curves.easeOut.transform(t);
      final radius = minRadius + (maxRadius - minRadius) * eased;
      final alpha = (1 - eased) * .32;
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = color.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.rings != rings ||
      oldDelegate.innerFraction != innerFraction;
}

// ── Profile sheet ───────────────────────────────────────────────────────

Future<void> _showProfileSheet(BuildContext context) {
  final colors = FastGoColors.of(context);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: colors.surfaceRaised,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => const _ProfileSheet(),
  );
}

class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet();

  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  bool _signingOut = false;
  bool _deleting = false;

  Future<void> _deleteAccount() async {
    if (_signingOut || _deleting) return;
    final dispatch = context.read<RiderDispatchProvider>();
    final session = context.read<RiderSessionProvider>();
    final messenger = ScaffoldMessenger.of(context);
    if (dispatch.hasActiveDeliveries) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Completa o reasigna tus entregas en curso antes de eliminar tu cuenta.',
          ),
        ),
      );
      return;
    }

    final confirmed = await confirmDeleteAccountDialog(context);
    if (!confirmed || !mounted) return;

    setState(() => _deleting = true);
    final navigator = Navigator.of(context);
    try {
      await dispatch.endShiftForSignOut();
      await session.deleteAccount();
      if (navigator.mounted) navigator.popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) setState(() => _deleting = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  Future<void> _signOut() async {
    final dispatch = context.read<RiderDispatchProvider>();
    final session = context.read<RiderSessionProvider>();
    if (dispatch.hasActiveDeliveries) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Tienes entregas en curso'),
          content: const Text(
            'Si cierras sesión dejarás de compartir tu ubicación con el '
            'cliente. Las entregas seguirán asignadas a ti.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Quedarme'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Cerrar sesión'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }
    setState(() => _signingOut = true);
    final navigator = Navigator.of(context);
    await dispatch.endShiftForSignOut();
    await session.signOut();
    if (navigator.mounted) navigator.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final profile = context.select<RiderDispatchProvider, RiderProfile?>(
      (d) => d.profile,
    );
    final rows = <(IconData, String, String)>[
      if (profile?.email != null) (LucideIcons.mail, 'Correo', profile!.email!),
      if (profile?.phone != null)
        (LucideIcons.phone, 'Teléfono', profile!.phone!),
      if (profile != null)
        (Icons.two_wheeler_rounded, 'Vehículo', profile.vehicleLabel),
      if (profile?.vehiclePlate != null)
        (LucideIcons.hash, 'Placa', profile!.vehiclePlate!),
      if (profile != null)
        (
          LucideIcons.badgeCheck,
          'Entregas totales',
          '${profile.totalDeliveries}',
        ),
    ];
    return SafeArea(
      top: false,
      child: Padding(
        padding: FastGoUi.pagePadding(
          context,
        ).add(const EdgeInsets.only(bottom: 16)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              profile?.fullName ?? 'Mi perfil',
              style: RiderType.title(24, color: colors.text),
            ),
            const SizedBox(height: 12),
            for (final (icon, label, value) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Icon(icon, size: 18, color: colors.textTertiary),
                    const SizedBox(width: 12),
                    Text(
                      label,
                      style: RiderType.text(14, color: colors.textSecondary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        value,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RiderType.text(
                          14,
                          weight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 18),
            FastGoOutlineButton(
              label: 'Cerrar sesión',
              expand: true,
              loading: _signingOut,
              onPressed: _signingOut || _deleting ? null : _signOut,
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton(
                  onPressed: () => LegalSheets.showPrivacy(context),
                  child: Text(
                    'Privacidad',
                    style: RiderType.text(13, color: colors.textSecondary),
                  ),
                ),
                TextButton(
                  onPressed: () => LegalSheets.showSupport(context),
                  child: Text(
                    'Soporte',
                    style: RiderType.text(13, color: colors.textSecondary),
                  ),
                ),
                TextButton(
                  onPressed: _signingOut || _deleting ? null : _deleteAccount,
                  child: Text(
                    _deleting ? 'Eliminando...' : 'Eliminar cuenta',
                    style: RiderType.text(13, color: colors.cancelled),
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

/// Automatically prompts the rider when OS location services are off or
/// location permission is missing, and dismisses itself as soon as GPS comes
/// back online. Stays completely silent once GPS is active.
class _RiderGpsPromptListener extends StatefulWidget {
  const _RiderGpsPromptListener();

  @override
  State<_RiderGpsPromptListener> createState() =>
      _RiderGpsPromptListenerState();
}

class _RiderGpsPromptListenerState extends State<_RiderGpsPromptListener> {
  RiderDispatchProvider? _dispatch;
  bool _dialogOpen = false;
  RiderGpsState? _promptedState;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.read<RiderDispatchProvider>();
    if (identical(_dispatch, next)) return;
    _dispatch?.tracker.state.removeListener(_onGpsChanged);
    _dispatch = next;
    next.tracker.state.addListener(_onGpsChanged);
    _onGpsChanged();
  }

  @override
  void dispose() {
    _dispatch?.tracker.state.removeListener(_onGpsChanged);
    super.dispose();
  }

  void _onGpsChanged() {
    final gps = _dispatch?.tracker.state.value;
    if (gps == null) return;

    if (gps != RiderGpsState.serviceDisabled && gps != RiderGpsState.denied) {
      _promptedState = null;
      if (_dialogOpen && mounted) {
        Navigator.of(context, rootNavigator: true).maybePop();
      }
      return;
    }

    if (_dialogOpen || _promptedState == gps) return;
    _promptedState = gps;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _dialogOpen) return;
      final current = _dispatch?.tracker.state.value;
      if (current != RiderGpsState.serviceDisabled &&
          current != RiderGpsState.denied) {
        return;
      }
      unawaited(_showPrompt(current!));
    });
  }

  Future<void> _showPrompt(RiderGpsState gps) async {
    _dialogOpen = true;
    final c = FastGoColors.of(context);
    final isServiceOff = gps == RiderGpsState.serviceDisabled;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: c.surfaceRaised,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          icon: Icon(
            isServiceOff ? LucideIcons.mapPinOff : LucideIcons.locateOff,
            color: c.accent,
            size: 32,
          ),
          title: Text(
            isServiceOff ? 'Activa tu ubicación' : 'Permiso de ubicación',
            style: RiderType.title(18, weight: FontWeight.w700, color: c.text),
          ),
          content: Text(
            isServiceOff
                ? 'Enciende el GPS del teléfono para recibir pedidos y compartir tu ruta en tiempo real.'
                : 'FastGo necesita acceso a tu ubicación para recibir pedidos y mostrar tu ruta.',
            textAlign: TextAlign.center,
            style: RiderType.text(13.5, color: c.textSecondary),
          ),
          actionsAlignment: MainAxisAlignment.end,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(
                'Ahora no',
                style: RiderType.text(13.5, color: c.textSecondary),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: c.accent,
                foregroundColor: c.onAccent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(_dispatch?.tracker.retry());
              },
              child: Text(
                isServiceOff ? 'Encender GPS' : 'Habilitar ubicación',
                style: RiderType.text(
                  13.5,
                  weight: FontWeight.w700,
                  color: c.onAccent,
                ),
              ),
            ),
          ],
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

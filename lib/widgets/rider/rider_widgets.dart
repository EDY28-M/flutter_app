import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/fastgo_colors.dart';
import '../../services/rider_location_tracker.dart';
import '../../utils/rider_flow.dart';
import '../fastgo_ui.dart';
import 'rider_type.dart';

/// Building blocks of the rider console: high-contrast mobility surfaces,
/// set in Inter ([RiderType]).

/// Uppercase section label, same as the "MI CUENTA" headers in Cuenta.
class RiderSectionLabel extends StatelessWidget {
  const RiderSectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final style = RiderType.text(
      12,
      weight: FontWeight.w700,
      color: colors.textSecondary,
    );
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 10),
        child: Row(
          children: [
            Expanded(child: Text(text.toUpperCase(), style: style)),
            if (trailing != null) Text(trailing!, style: style),
          ],
        ),
      ),
    );
  }
}

/// White card with the hairline border used by every grouped list.
class RiderCard extends StatelessWidget {
  const RiderCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: padding,
      decoration: BoxDecoration(
        color: colors.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor ?? colors.line),
      ),
      child: child,
    );
  }
}

/// 34px rounded square with a faint brand tint behind an icon.
class RiderIconTile extends StatelessWidget {
  const RiderIconTile({
    super.key,
    required this.icon,
    this.color,
    this.size = 34,
  });

  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final tint = color ?? colors.accent;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(size / 2),
      ),
      child: Icon(
        icon,
        size: size * 0.53,
        color: color ?? colors.textSecondary,
      ),
    );
  }
}

/// Four-leg trip progress as a quiet segmented bar:
/// Asignado → Recogido → En camino → Entregado.
class RiderStageTrack extends StatelessWidget {
  const RiderStageTrack({super.key, required this.status, this.onDark = false});

  final String status;

  /// Drawn on the dark active-delivery card.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final reached = riderStageIndex(status);
    final warn = status == 'failed_delivery';
    final fill = warn
        ? (onDark ? const Color(0xFFFFB4AB) : colors.cancelled)
        : (onDark ? colors.discount : colors.delivered);
    final caption = warn
        ? 'Entrega fallida · paso ${reached + 1} de ${riderStageLabels.length}'
        : '${riderStageLabels[reached]} · paso ${reached + 1} de '
              '${riderStageLabels.length}';

    return Semantics(
      label: 'Progreso: $caption',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 0; i < riderStageLabels.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= reached
                          ? fill
                          : (onDark ? const Color(0x29FFFFFF) : colors.line),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            caption,
            style: RiderType.text(
              12,
              weight: FontWeight.w600,
              color: warn
                  ? fill
                  : (onDark ? const Color(0xB3FFFFFF) : colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Cobra S/ 42.50 en efectivo" for cash-on-delivery orders.
class CashBadge extends StatelessWidget {
  const CashBadge({super.key, required this.amount, this.compact = false});

  final String amount;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final ink = colors.delivered;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 4 : 10,
      ),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(compact ? 8 : 12),
        border: Border.all(color: ink.withValues(alpha: .22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.banknote, size: compact ? 14 : 18, color: ink),
          SizedBox(width: compact ? 4 : 8),
          Flexible(
            child: Text(
              compact ? 'Efectivo $amount' : 'Cobra $amount en efectivo',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: RiderType.text(
                compact ? 12 : 14,
                weight: FontWeight.w700,
                tabular: true,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small neutral tag ("3 productos", "Listo hace 4 min").
class RiderTag extends StatelessWidget {
  const RiderTag({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colors.textSecondary),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: RiderType.text(
                12,
                weight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Live GPS status row, rebuilt only by the tracker's own notifier.
class RiderGpsIndicator extends StatelessWidget {
  const RiderGpsIndicator({
    super.key,
    required this.state,
    required this.sharing,
    this.onFix,
  });

  final ValueListenable<RiderGpsState> state;
  final bool sharing;

  /// Retries permission when GPS is denied or switched off.
  final VoidCallback? onFix;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return ValueListenableBuilder<RiderGpsState>(
      valueListenable: state,
      builder: (context, gps, _) {
        final (icon, text, color, actionable) = switch (gps) {
          RiderGpsState.live => (
            LucideIcons.locateFixed,
            sharing ? 'El cliente ve tu ubicación' : 'Ubicación activa',
            colors.delivered,
            false,
          ),
          RiderGpsState.searching => (
            LucideIcons.locate,
            'Buscando señal GPS…',
            colors.textSecondary,
            false,
          ),
          RiderGpsState.denied => (
            LucideIcons.locateOff,
            'Permite la ubicación para compartir tu ruta',
            colors.cancelled,
            true,
          ),
          RiderGpsState.serviceDisabled => (
            LucideIcons.mapPinOff,
            'Activa el GPS del teléfono',
            colors.cancelled,
            true,
          ),
          RiderGpsState.off => (
            LucideIcons.locate,
            'Ubicación en pausa',
            colors.textTertiary,
            false,
          ),
        };
        final canFix = actionable && onFix != null;
        final row = Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              SizedBox(width: 34, child: Icon(icon, size: 18, color: color)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: RiderType.text(
                    13,
                    weight: FontWeight.w600,
                    color: canFix ? colors.cancelled : colors.textSecondary,
                  ),
                ),
              ),
              if (canFix) ...[
                const SizedBox(width: 8),
                Text(
                  'Activar',
                  style: RiderType.text(
                    13,
                    weight: FontWeight.w700,
                    color: colors.accentText,
                  ),
                ),
              ],
            ],
          ),
        );
        if (!canFix) {
          return Semantics(label: text, excludeSemantics: true, child: row);
        }
        return FastGoPressable(
          onTap: onFix,
          semanticLabel: '$text. Activar',
          child: row,
        );
      },
    );
  }
}

/// Full-width call to action of the rider console: solid fill, clear
/// label, press feedback from [FastGoPressable] and a real disabled state.
class RiderButton extends StatelessWidget {
  const RiderButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.height = 56,
    this.highlighted = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final double height;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    final enabled = onPressed != null && !loading;
    final fill = highlighted ? colors.accent : colors.accentText;
    final ink = enabled || loading ? colors.onAccent : colors.textSecondary;
    return FastGoPressable(
      onTap: enabled ? onPressed : null,
      semanticLabel: label,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: enabled || loading ? fill : colors.line,
        ),
        child: loading
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: ink),
              )
            : ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, color: ink, size: 20),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RiderType.text(
                          16,
                          weight: FontWeight.w600,
                          color: ink,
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

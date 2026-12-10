import 'package:flutter/material.dart';
import '../core/fastgo_colors.dart';
import '../core/fastgo_type.dart';

/// Yellow "−20%" badge shown on discounted products, same yellow as
/// "GRATIS" on the login screen. The sizing knobs are kept for the existing
/// call sites; [iconSize], [gap] and the shadow values are ignored because
/// the badge no longer draws an icon or a glow.
class DiscountBadge extends StatelessWidget {
  final int percent;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final double iconSize;
  final double fontSize;
  final double gap;
  final double shadowBlurRadius;
  final Offset shadowOffset;
  final double shadowOpacity;

  const DiscountBadge({
    super.key,
    required this.percent,
    this.borderRadius = 6,
    this.padding = const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    this.iconSize = 13,
    this.fontSize = 12,
    this.gap = 6,
    this.shadowBlurRadius = 0,
    this.shadowOffset = Offset.zero,
    this.shadowOpacity = 0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: colors.discount,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Text(
        '−$percent%',
        style: FastGoType.text(
          fontSize,
          weight: FontWeight.w700,
          color: colors.onDiscount,
        ),
      ),
    );
  }
}

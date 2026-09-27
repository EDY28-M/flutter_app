import 'package:flutter/material.dart';
import '../core/app_theme.dart';

/// The "🔥 X% OFF" gradient badge shown on discounted products.
///
/// Visual output is identical to the inline `Container` it replaces on the
/// home rail card, the offers list card, and the product detail sheet.
/// Those three call sites differ slightly in size (icon/font/padding and
/// corner radius), so those knobs are exposed as optional parameters —
/// the defaults match the majority (home rail / offers list) usage.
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
    this.borderRadius = AppTheme.radiusSm,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    this.iconSize = 13,
    this.fontSize = 11,
    this.gap = 6,
    this.shadowBlurRadius = 8,
    this.shadowOffset = const Offset(0, 2),
    this.shadowOpacity = 0.3,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE11D48), Color(0xFFF97316)],
        ),
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF9F1239).withValues(alpha: shadowOpacity),
            blurRadius: shadowBlurRadius,
            offset: shadowOffset,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.local_fire_department_rounded,
            size: iconSize,
            color: Colors.white,
          ),
          SizedBox(width: gap),
          Text(
            '$percent% OFF',
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

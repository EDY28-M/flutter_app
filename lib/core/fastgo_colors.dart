import 'package:flutter/material.dart';

/// Noche mate palette tokens for FastGo.
///
/// This is the single source of truth for the redesign's color tokens.
/// Screens should read these via `FastGoColors.of(context)` (a
/// [ThemeExtension]) instead of hardcoding hex values or reaching for the
/// deprecated `AppColors`.
@immutable
class FastGoColors extends ThemeExtension<FastGoColors> {
  const FastGoColors({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.line,
    required this.lineStrong,
    required this.text,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.onAccent,
    required this.accentText,
    required this.navIsland,
    required this.navIslandBorder,
    required this.discount,
    required this.onDiscount,
    required this.delivered,
    required this.cancelled,
  });

  /// Base scaffold background.
  final Color background;

  /// Card / surface background sitting on top of [background].
  final Color surface;

  /// Raised surface (sheets, dialogs, popovers).
  final Color surfaceRaised;

  /// Hairline dividers and borders on [background]/[surface].
  final Color line;

  /// Stronger hairline for emphasis (e.g. focused input border).
  final Color lineStrong;

  /// Primary text color.
  final Color text;

  /// Secondary text (subtitles, metadata).
  final Color textSecondary;

  /// Tertiary text (least emphasis, still must pass contrast).
  final Color textTertiary;

  /// Brand accent fill (terracotta), used for primary actions.
  final Color accent;

  /// Text/icon color drawn on top of [accent].
  final Color onAccent;

  /// Accent used for text and links (lighter than [accent] for legibility
  /// on dark surfaces).
  final Color accentText;

  /// Fill for the floating bottom-nav "island". Opaque and clearly
  /// lighter/warmer than [background] and [surfaceRaised] so the bar
  /// reads as a distinct, elevated shape instead of blending into the
  /// backdrop — no blur, no gradient.
  final Color navIsland;

  /// Hairline border for the floating bottom-nav island.
  final Color navIslandBorder;

  /// Discount / promo badge fill.
  final Color discount;

  /// Text/icon color drawn on top of [discount].
  final Color onDiscount;

  /// Delivered / success status color.
  final Color delivered;

  /// Cancelled / error status color.
  final Color cancelled;

  /// Palette tuned to sit on top of the login gradient
  /// (#EC5B13 → #9A3412 → #221610). Surfaces are translucent brown so the
  /// gradient shows through; text is white and the accent for text/links is
  /// the same yellow as "GRATIS" on the login screen.
  static const FastGoColors dark = FastGoColors(
    background: Color(0xFF221610),
    surface: Color(0x9E221610),
    surfaceRaised: Color(0xFF2A1A12),
    line: Color(0x1FFFFFFF),
    lineStrong: Color(0x47FFFFFF),
    text: Color(0xFFFFFFFF),
    textSecondary: Color(0xCCFFFFFF),
    textTertiary: Color(0x9EFFFFFF),
    accent: Color(0xFFEC5B13),
    onAccent: Color(0xFFFFFFFF),
    accentText: Color(0xFFFFD700),
    navIsland: Color(0xFF3A2419),
    navIslandBorder: Color(0x33EC5B13),
    discount: Color(0xFFFFD700),
    onDiscount: Color(0xFF221610),
    delivered: Color(0xFF7EE3A0),
    cancelled: Color(0xFFFFB4A6),
  );

  /// Warm, quiet surfaces for the shopping experience.
  static const FastGoColors light = FastGoColors(
    background: Color(0xFFFAF5EF),
    surface: Color(0xFFFFFCF9),
    surfaceRaised: Color(0xFFFFFFFF),
    line: Color(0xFFE8DED5),
    lineStrong: Color(0xFFC8B9AD),
    text: Color(0xFF241B17),
    textSecondary: Color(0xFF655A54),
    textTertiary: Color(0xFF766960),
    accent: Color(0xFFD3420C),
    onAccent: Color(0xFFFFFFFF),
    accentText: Color(0xFFC23A0B),
    navIsland: Color(0xFFFFFCF9),
    navIslandBorder: Color(0xFFE8DED5),
    discount: Color(0xFFFFD735),
    onDiscount: Color(0xFF241B17),
    delivered: Color(0xFF207747),
    cancelled: Color(0xFFB3261E),
  );

  /// Rider layout and typography remain independent, but share the brand palette.
  static const FastGoColors rider = light;

  /// Login gradient stops, shared by every screen background.
  static const Color gradientTop = Color(0xFFEC5B13);
  static const Color gradientMiddle = Color(0xFF9A3412);
  static const Color gradientBottom = Color(0xFF221610);

  /// Empty photo slot (shown while an image loads or when there is none).
  static const Color photoSlot = Color(0x38000000);

  /// Convenience accessor: `FastGoColors.of(context)`.
  static FastGoColors of(BuildContext context) {
    return Theme.of(context).extension<FastGoColors>() ?? FastGoColors.dark;
  }

  @override
  FastGoColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceRaised,
    Color? line,
    Color? lineStrong,
    Color? text,
    Color? textSecondary,
    Color? textTertiary,
    Color? accent,
    Color? onAccent,
    Color? accentText,
    Color? navIsland,
    Color? navIslandBorder,
    Color? discount,
    Color? onDiscount,
    Color? delivered,
    Color? cancelled,
  }) {
    return FastGoColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      line: line ?? this.line,
      lineStrong: lineStrong ?? this.lineStrong,
      text: text ?? this.text,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentText: accentText ?? this.accentText,
      navIsland: navIsland ?? this.navIsland,
      navIslandBorder: navIslandBorder ?? this.navIslandBorder,
      discount: discount ?? this.discount,
      onDiscount: onDiscount ?? this.onDiscount,
      delivered: delivered ?? this.delivered,
      cancelled: cancelled ?? this.cancelled,
    );
  }

  @override
  FastGoColors lerp(ThemeExtension<FastGoColors>? other, double t) {
    if (other is! FastGoColors) return this;
    return FastGoColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      line: Color.lerp(line, other.line, t)!,
      lineStrong: Color.lerp(lineStrong, other.lineStrong, t)!,
      text: Color.lerp(text, other.text, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentText: Color.lerp(accentText, other.accentText, t)!,
      navIsland: Color.lerp(navIsland, other.navIsland, t)!,
      navIslandBorder: Color.lerp(navIslandBorder, other.navIslandBorder, t)!,
      discount: Color.lerp(discount, other.discount, t)!,
      onDiscount: Color.lerp(onDiscount, other.onDiscount, t)!,
      delivered: Color.lerp(delivered, other.delivered, t)!,
      cancelled: Color.lerp(cancelled, other.cancelled, t)!,
    );
  }
}

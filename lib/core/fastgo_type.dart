import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Typography of the redesign: Bricolage Grotesque for titles and
/// amounts, Onest for everything else.
///
/// Build weighted text through [display] and [text] instead of
/// `TextStyle(fontWeight: …)` on top of the theme. google_fonts registers
/// every weight as its own family, so a bare weight override on the
/// regular face makes Flutter synthesize a blurry fake bold.
class FastGoType {
  FastGoType._();

  // Customer commerce typography scale, in logical pixels.
  static const double shopTitleSize = 28;
  static const double shopSectionSize = 20;
  static const double shopItemSize = 16;
  static const double shopBodySize = 15;
  static const double shopSupportingSize = 14;
  static const double shopMetaSize = 13;
  static const double shopNavSize = 12;

  /// `flutter test` runs without network, so tests keep the default
  /// family instead of letting google_fonts try (and fail) to download.
  static final bool _runtimeFonts =
      kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST');

  static final Map<(FontWeight, FontStyle), TextStyle> _displayBaseCache = {};
  static final Map<(FontWeight, FontStyle), TextStyle> _textBaseCache = {};
  static final Map<(FontWeight, FontStyle), TextStyle> _publicSansBaseCache =
      {};

  @visibleForTesting
  static TextStyle Function(FontWeight weight, FontStyle fontStyle)?
  displayLoaderOverride;

  @visibleForTesting
  static TextStyle Function(FontWeight weight, FontStyle fontStyle)?
  textLoaderOverride;

  @visibleForTesting
  static void clearCacheForTest() {
    _displayBaseCache.clear();
    _textBaseCache.clear();
    _publicSansBaseCache.clear();
  }

  static TextStyle _cachedDisplayBase(
    FontWeight weight, [
    FontStyle fontStyle = FontStyle.normal,
  ]) {
    return _displayBaseCache.putIfAbsent((weight, fontStyle), () {
      final override = displayLoaderOverride;
      if (override != null) return override(weight, fontStyle);
      return GoogleFonts.bricolageGrotesque(
        fontWeight: weight,
        fontStyle: fontStyle,
      );
    });
  }

  static TextStyle _cachedTextBase(FontWeight weight, FontStyle fontStyle) {
    return _textBaseCache.putIfAbsent((weight, fontStyle), () {
      final override = textLoaderOverride;
      if (override != null) return override(weight, fontStyle);
      return GoogleFonts.onest(fontWeight: weight, fontStyle: fontStyle);
    });
  }

  /// Bricolage Grotesque, tight tracking. Titles, amounts, tabs.
  static TextStyle display(
    double size, {
    FontWeight weight = FontWeight.w700,
    Color? color,
    double height = 1.05,
    double tracking = -0.03,
  }) {
    if (!_runtimeFonts && displayLoaderOverride == null) {
      return TextStyle(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: size * tracking,
      );
    }
    return _cachedDisplayBase(weight).copyWith(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: size * tracking,
    );
  }

  /// Shopping headings use the same neutral sans-serif as the body.
  /// The original display face remains available for the legacy orders UI.
  static TextStyle shopDisplay(
    double size, {
    FontWeight weight = FontWeight.w700,
    Color? color,
    double height = 1.15,
    double tracking = -0.025,
  }) => text(
    size,
    weight: weight,
    color: color,
    height: height,
    letterSpacing: size * tracking,
  );

  /// Onest at a real weight. Body copy, labels, buttons, prices.
  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w400,
    bool tabular = false,
    Color? color,
    double? height,
    TextDecoration? decoration,
    Color? decorationColor,
    FontStyle? fontStyle,
    double? letterSpacing,
  }) {
    if (!_runtimeFonts && textLoaderOverride == null) {
      return TextStyle(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        decoration: decoration,
        decorationColor: decorationColor,
        fontStyle: fontStyle,
        letterSpacing: letterSpacing,
        fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
      );
    }
    final base = _cachedTextBase(weight, fontStyle ?? FontStyle.normal);
    return base.copyWith(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      decoration: decoration,
      decorationColor: decorationColor,
      fontStyle: fontStyle,
      letterSpacing: letterSpacing,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );
  }

  static TextStyle _cachedPublicSansBase(
    FontWeight weight,
    FontStyle fontStyle,
  ) {
    return _publicSansBaseCache.putIfAbsent((weight, fontStyle), () {
      return GoogleFonts.publicSans(fontWeight: weight, fontStyle: fontStyle);
    });
  }

  /// Cached Public Sans style for auth & onboarding screens.
  static TextStyle publicSans({
    double? fontSize,
    FontWeight fontWeight = FontWeight.w400,
    Color? color,
    double? height,
    double? letterSpacing,
    TextDecoration? decoration,
    Color? decorationColor,
    FontStyle fontStyle = FontStyle.normal,
  }) {
    if (!_runtimeFonts) {
      return TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
        decoration: decoration,
        decorationColor: decorationColor,
        fontStyle: fontStyle,
      );
    }
    return _cachedPublicSansBase(fontWeight, fontStyle).copyWith(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      decorationColor: decorationColor,
      fontStyle: fontStyle,
    );
  }

  /// Family name of the regular body face, for [ThemeData.fontFamily].
  static String? get bodyFamily => (_runtimeFonts || textLoaderOverride != null)
      ? _cachedTextBase(FontWeight.w400, FontStyle.normal).fontFamily
      : null;
}

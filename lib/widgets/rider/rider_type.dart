import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Rider console typography: Inter — clear, tightly
/// tracked titles and amounts, calm body text, tabular figures for money.
///
/// Every weight is its own google_fonts family, so styles are built here at
/// a real weight instead of overriding `fontWeight` on a regular face.
class RiderType {
  RiderType._();

  /// `flutter test` has no network; tests keep the default family.
  static final bool _runtimeFonts =
      kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST');

  static final Map<FontWeight, TextStyle> _cache = {};

  static TextStyle _base(FontWeight weight) => _cache.putIfAbsent(
    weight,
    () => _runtimeFonts
        ? GoogleFonts.inter(fontWeight: weight)
        : TextStyle(fontWeight: weight),
  );

  /// Titles, greetings and big amounts.
  static TextStyle title(
    double size, {
    Color? color,
    FontWeight weight = FontWeight.w700,
    double height = 1.08,
    bool tabular = false,
  }) => _base(weight).copyWith(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: size * -0.025,
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );

  /// Body copy, labels and buttons.
  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? height,
    bool tabular = false,
    double? letterSpacing,
  }) => _base(weight).copyWith(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing ?? size * -0.01,
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );
}

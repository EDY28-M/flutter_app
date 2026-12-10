import 'package:flutter/material.dart';
import 'fastgo_type.dart';
import 'fastgo_colors.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import '../widgets/fastgo_backdrop.dart';
import '../widgets/rider/rider_type.dart';

/// Corner radius tokens for the "Noche mate" redesign.
class AppRadius {
  AppRadius._();

  static const double sm = 12;
  static const double md = 14;
  static const double lg = 18;
}

/// Motion tokens for the "Noche mate" redesign.
///
/// Every animated widget in the redesign should read its duration/curve
/// from here instead of hardcoding values, and check [reduceMotion] to
/// skip non-essential motion for users who requested it at the OS level.
class AppMotion {
  AppMotion._();

  static const Duration entrance = Duration(milliseconds: 350);
  static const Curve entranceCurve = Curves.easeOutCubic;
  static const double pressScale = 0.97;
  static const Duration imageFade = Duration(milliseconds: 200);

  /// Whether the user asked the OS to reduce/disable non-essential
  /// animations. Widgets should render their end state immediately when
  /// this is true instead of skipping the animation abruptly mid-flight.
  static bool reduceMotion(BuildContext context) {
    return MediaQuery.disableAnimationsOf(context);
  }
}

/// App-wide [ThemeData] for the "Noche mate" redesign.
class AppTheme {
  AppTheme._();

  static ThemeData dark() => _build(FastGoColors.dark, Brightness.dark);

  static ThemeData light() => _build(FastGoColors.light, Brightness.light);

  static final ThemeData _riderTheme = _build(
    FastGoColors.rider,
    Brightness.light,
    rider: true,
  );

  static ThemeData rider() => _riderTheme;

  static ThemeData _build(
    FastGoColors colors,
    Brightness brightness, {
    bool rider = false,
  }) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.accent,
      onPrimary: colors.onAccent,
      secondary: colors.accentText,
      onSecondary: colors.onAccent,
      error: colors.cancelled,
      onError: colors.background,
      surface: colors.surface,
      onSurface: colors.text,
      surfaceContainerHighest: colors.surfaceRaised,
      onSurfaceVariant: colors.textSecondary,
      outline: colors.line,
      outlineVariant: colors.lineStrong,
    );

    // Each style asks google_fonts for its own weight so no text is
    // rendered with a synthesized bold (see FastGoType).
    TextStyle display(double size, FontWeight weight, double emTracking) {
      if (rider) {
        return RiderType.title(
          size,
          weight: weight,
          color: colors.text,
          height: 1.15,
        );
      }
      final face = brightness == Brightness.dark
          ? FastGoType.display
          : FastGoType.shopDisplay;
      return face(
        size,
        weight: weight,
        tracking: emTracking,
        color: colors.text,
        height: 1.15,
      );
    }

    TextStyle body(double size, FontWeight weight, {Color? color}) {
      if (rider) {
        return RiderType.text(
          size,
          weight: weight,
          color: color ?? colors.text,
          height: 1.35,
        );
      }
      return FastGoType.text(
        size,
        weight: weight,
        color: color ?? colors.text,
        height: 1.35,
      );
    }

    final textTheme = TextTheme(
      displayLarge: display(57, FontWeight.w700, -0.03),
      displayMedium: display(45, FontWeight.w700, -0.03),
      displaySmall: display(36, FontWeight.w700, -0.03),
      headlineLarge: display(32, FontWeight.w700, -0.025),
      headlineMedium: display(28, FontWeight.w700, -0.025),
      headlineSmall: display(24, FontWeight.w600, -0.025),
      titleLarge: display(22, FontWeight.w600, -0.02),
      titleMedium: display(16, FontWeight.w600, -0.02),
      titleSmall: display(14, FontWeight.w600, -0.02),
      bodyLarge: body(16, FontWeight.w400),
      bodyMedium: body(14, FontWeight.w400),
      bodySmall: body(12, FontWeight.w400, color: colors.textSecondary),
      labelLarge: body(14, FontWeight.w600),
      labelMedium: body(12, FontWeight.w500),
      labelSmall: body(11, FontWeight.w500, color: colors.textSecondary),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      // Screens are transparent: every route is painted on the login
      // gradient by FastGoPageTransitionsBuilder.
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: colors.background,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FastGoPageTransitionsBuilder(
            ZoomPageTransitionsBuilder(),
          ),
          TargetPlatform.iOS: FastGoPageTransitionsBuilder(
            CupertinoPageTransitionsBuilder(),
          ),
          TargetPlatform.macOS: FastGoPageTransitionsBuilder(
            CupertinoPageTransitionsBuilder(),
          ),
          TargetPlatform.linux: FastGoPageTransitionsBuilder(
            ZoomPageTransitionsBuilder(),
          ),
          TargetPlatform.windows: FastGoPageTransitionsBuilder(
            ZoomPageTransitionsBuilder(),
          ),
          TargetPlatform.fuchsia: FastGoPageTransitionsBuilder(
            ZoomPageTransitionsBuilder(),
          ),
        },
      ),
      colorScheme: colorScheme,
      textTheme: textTheme,
      fontFamily: rider ? null : FastGoType.bodyFamily,
      extensions: [colors],
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        foregroundColor: colors.text,
        titleTextStyle: textTheme.titleMedium,
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(color: colors.line),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.line,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.accent,
          foregroundColor: colors.onAccent,
          disabledBackgroundColor: colors.surfaceRaised,
          disabledForegroundColor: colors.textTertiary,
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: textTheme.labelLarge,
          elevation: 0,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.accentText,
          minimumSize: const Size(44, 44),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.text,
          side: BorderSide(color: colors.line),
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        hintStyle: textTheme.bodyMedium?.copyWith(color: colors.textTertiary),
        labelStyle: textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: colors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: colors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: colors.lineStrong, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: colors.cancelled),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.lg),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.surfaceRaised,
        contentTextStyle: textTheme.bodyMedium,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
      ),
    );
  }
}

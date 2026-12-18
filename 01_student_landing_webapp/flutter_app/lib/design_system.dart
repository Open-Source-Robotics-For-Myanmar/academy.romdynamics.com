// Design tokens and the shared Material 3 theme for the landing app.

import 'package:flutter/material.dart';

abstract final class AppColors {
  static const Color seed = Color(0xFF0056D2);
  static const Color ink = Color(0xFF142748);
  static const Color mint = Color(0xFF0B7A55);
  static const Color amber = Color(0xFFFFD166);
  static const Color canvas = Color(0xFFFFFFFF);
}

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
  static const double section = 64;
}

abstract final class AppRadii {
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
  static const double pill = 999;
}

abstract final class AppBreakpoints {
  static const double compact = 500;
  static const double mobile = 600;
  static const double tablet = 760;
  static const double desktop = 920;
  static const double sidebar = 1000;
  static double sidebarWidth(double width) => (width * .16).clamp(216, 252);

  static const double contentMaxWidth = 1360;
  static const double authMaxWidth = 1080;
  static const double detailMaxWidth = 1160;
  static const double coverAspectRatio = 16 / 9;
  static const double coverMaxHeight = 300;

  static double gutter(double width) => (width * .035).clamp(12, 40);

  // Text zoom needs wider columns, even when the window hasn't resized.
  static double readingScale(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1, 2);

  static int columns(BuildContext context, double width) {
    final minimum = 264 * readingScale(context);
    return ((width + AppSpacing.md) / (minimum + AppSpacing.md)).floor().clamp(
      1,
      4,
    );
  }
}

abstract final class AppMotion {
  static Duration duration(BuildContext context, [int milliseconds = 180]) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : Duration(milliseconds: milliseconds);
}

abstract final class AppTypography {
  static const TextStyle displayLarge = TextStyle(
    fontSize: 40,
    height: 1.1,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.2,
  );

  static const TextStyle headlineLarge = TextStyle(
    fontSize: 32,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
  );

  static const TextStyle titleLarge = TextStyle(
    fontSize: 22,
    height: 1.3,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w400,
  );

  static const TextStyle labelLarge = TextStyle(
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.1,
  );
}

abstract final class AppTheme {
  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.seed,
      brightness: Brightness.light,
      primary: AppColors.seed,
      onSurface: AppColors.ink,
      surface: AppColors.canvas,
      onSurfaceVariant: const Color(0xFF4C607A),
      outlineVariant: const Color(0xFFD9E2F0),
    );
    final baseTheme = ThemeData(colorScheme: scheme, useMaterial3: true);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.sm),
    );
    return baseTheme.copyWith(
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: shape,
          minimumSize: const Size(64, 44),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: shape,
          minimumSize: const Size(64, 44),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      cardTheme: CardThemeData(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      scaffoldBackgroundColor: scheme.surface,
      textTheme: baseTheme.textTheme.copyWith(
        displayLarge: AppTypography.displayLarge,
        headlineLarge: AppTypography.headlineLarge,
        titleLarge: AppTypography.titleLarge,
        bodyMedium: AppTypography.bodyMedium,
        labelLarge: AppTypography.labelLarge,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        toolbarHeight: 60,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        errorMaxLines: 3,
        fillColor: scheme.surfaceContainerLowest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: scheme.primary, width: 1.8),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
      ),
    );
  }
}

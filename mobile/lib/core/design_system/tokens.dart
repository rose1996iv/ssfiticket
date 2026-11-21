// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Centralized Hybrid Design System color palette:
/// Deep navy primary + clean neutral surfaces + restrained violet accent +
/// WCAG-accessible semantic status tones for both Light and Dark themes.
abstract final class AppColors {
  // Brand & Primary (Deep Navy)
  static const Color navy900 = Color(0xFF0A1628);
  static const Color navy800 = Color(0xFF0F213E);
  static const Color navy700 = Color(0xFF1A335C);
  static const Color navy600 = Color(0xFF28487A);
  static const Color navy100 = Color(0xFFE6ECF5);
  static const Color navy50 = Color(0xFFF1F5FA);

  // Restrained Violet Accent
  static const Color violet600 = Color(0xFF5B4FE9);
  static const Color violet500 = Color(0xFF6D63FF);
  static const Color violet300 = Color(0xFFA7A0FF);
  static const Color violet100 = Color(0xFFEEECFF);
  static const Color violet900 = Color(0xFF231D66);

  // Neutrals (Light)
  static const Color lightCanvas = Color(0xFFF5F7FB);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceSubtle = Color(0xFFEEF2F7);
  static const Color lightBorder = Color(0xFFDDE3EE);
  static const Color slate900 = Color(0xFF0F172A);
  static const Color slate600 = Color(0xFF475569);

  // Neutrals (Dark)
  static const Color darkCanvas = Color(0xFF0B1220);
  static const Color darkSurface = Color(0xFF131D31);
  static const Color darkSurfaceSubtle = Color(0xFF1B2840);
  static const Color darkBorder = Color(0xFF2A3A57);
  static const Color slate100 = Color(0xFFF1F5F9);
  static const Color slate300 = Color(0xFFCBD5E1);

  // Semantic Success
  static const Color successLight = Color(0xFF157347);
  static const Color successContainerLight = Color(0xFFE7F6EE);
  static const Color onSuccessContainerLight = Color(0xFF0C4A2C);
  static const Color successDark = Color(0xFF4ADE80);
  static const Color successContainerDark = Color(0xFF113524);
  static const Color onSuccessContainerDark = Color(0xFFBBF7D0);

  // Semantic Warning
  static const Color warningLight = Color(0xFFB45309);
  static const Color warningContainerLight = Color(0xFFFEF3C7);
  static const Color onWarningContainerLight = Color(0xFF78350F);
  static const Color warningDark = Color(0xFFFBBF24);
  static const Color warningContainerDark = Color(0xFF3B280A);
  static const Color onWarningContainerDark = Color(0xFFFDE68A);

  // Semantic Error
  static const Color errorLight = Color(0xFFB91C1C);
  static const Color errorContainerLight = Color(0xFFFEE2E2);
  static const Color onErrorContainerLight = Color(0xFF7F1D1D);
  static const Color errorDark = Color(0xFFF87171);
  static const Color errorContainerDark = Color(0xFF3F1518);
  static const Color onErrorContainerDark = Color(0xFFFECACA);
}

/// 4/8-point spacing scale.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Consistent shape radii.
abstract final class AppRadii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double pill = 999;
}

/// Consistent icon sizes.
abstract final class AppIconSizes {
  static const double sm = 16;
  static const double md = 20;
  static const double lg = 24;
  static const double xl = 36;
}

/// Responsive layout breakpoints.
enum ScreenSizeClass { compact, medium, expanded }

abstract final class AppBreakpoints {
  static const double compactMax = 599;
  static const double mediumMax = 1023;
  static const double maxContentWidth = 1120;

  static ScreenSizeClass ofWidth(double width) {
    if (width <= compactMax) return ScreenSizeClass.compact;
    if (width <= mediumMax) return ScreenSizeClass.medium;
    return ScreenSizeClass.expanded;
  }
}

/// Typography helpers with tabular numeric styles for financial/KPI values.
abstract final class AppTypography {
  static TextTheme buildTextTheme(TextTheme base, Color primaryText, Color mutedText) {
    return base.copyWith(
      displaySmall: base.displaySmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        color: primaryText,
        height: 1.15,
      ),
      headlineSmall: base.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: primaryText,
        height: 1.2,
      ),
      titleLarge: base.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: primaryText,
        height: 1.25,
      ),
      titleMedium: base.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: primaryText,
        height: 1.3,
      ),
      titleSmall: base.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
        color: primaryText,
        height: 1.3,
      ),
      bodyLarge: base.bodyLarge?.copyWith(
        color: primaryText,
        height: 1.45,
      ),
      bodyMedium: base.bodyMedium?.copyWith(
        color: primaryText,
        height: 1.45,
      ),
      bodySmall: base.bodySmall?.copyWith(
        color: mutedText,
        height: 1.4,
      ),
      labelLarge: base.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
      labelMedium: base.labelMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
      labelSmall: base.labelSmall?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.25,
        color: mutedText,
      ),
    );
  }

  static TextStyle kpiValue(BuildContext context) {
    final base = Theme.of(context).textTheme.headlineSmall ??
        const TextStyle(fontSize: 22);
    return base.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}

/// ThemeExtension providing semantic status & surface tokens in Light & Dark mode.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.success,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.error,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.accent,
    required this.accentContainer,
    required this.onAccentContainer,
    required this.borderSubtle,
    required this.surfaceSubtle,
    required this.navyHeader,
    required this.onNavyHeader,
  });

  final Color success;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color warning;
  final Color warningContainer;
  final Color onWarningContainer;
  final Color error;
  final Color errorContainer;
  final Color onErrorContainer;
  final Color accent;
  final Color accentContainer;
  final Color onAccentContainer;
  final Color borderSubtle;
  final Color surfaceSubtle;
  final Color navyHeader;
  final Color onNavyHeader;

  static const light = AppSemanticColors(
    success: AppColors.successLight,
    successContainer: AppColors.successContainerLight,
    onSuccessContainer: AppColors.onSuccessContainerLight,
    warning: AppColors.warningLight,
    warningContainer: AppColors.warningContainerLight,
    onWarningContainer: AppColors.onWarningContainerLight,
    error: AppColors.errorLight,
    errorContainer: AppColors.errorContainerLight,
    onErrorContainer: AppColors.onErrorContainerLight,
    accent: AppColors.violet600,
    accentContainer: AppColors.violet100,
    onAccentContainer: AppColors.violet900,
    borderSubtle: AppColors.lightBorder,
    surfaceSubtle: AppColors.lightSurfaceSubtle,
    navyHeader: AppColors.navy800,
    onNavyHeader: Colors.white,
  );

  static const dark = AppSemanticColors(
    success: AppColors.successDark,
    successContainer: AppColors.successContainerDark,
    onSuccessContainer: AppColors.onSuccessContainerDark,
    warning: AppColors.warningDark,
    warningContainer: AppColors.warningContainerDark,
    onWarningContainer: AppColors.onWarningContainerDark,
    error: AppColors.errorDark,
    errorContainer: AppColors.errorContainerDark,
    onErrorContainer: AppColors.onErrorContainerDark,
    accent: AppColors.violet300,
    accentContainer: AppColors.violet900,
    onAccentContainer: AppColors.violet100,
    borderSubtle: AppColors.darkBorder,
    surfaceSubtle: AppColors.darkSurfaceSubtle,
    navyHeader: AppColors.navy900,
    onNavyHeader: AppColors.slate100,
  );

  static AppSemanticColors of(BuildContext context) {
    final ext = Theme.of(context).extension<AppSemanticColors>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  AppSemanticColors copyWith({
    Color? success,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warning,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? error,
    Color? errorContainer,
    Color? onErrorContainer,
    Color? accent,
    Color? accentContainer,
    Color? onAccentContainer,
    Color? borderSubtle,
    Color? surfaceSubtle,
    Color? navyHeader,
    Color? onNavyHeader,
  }) {
    return AppSemanticColors(
      success: success ?? this.success,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      error: error ?? this.error,
      errorContainer: errorContainer ?? this.errorContainer,
      onErrorContainer: onErrorContainer ?? this.onErrorContainer,
      accent: accent ?? this.accent,
      accentContainer: accentContainer ?? this.accentContainer,
      onAccentContainer: onAccentContainer ?? this.onAccentContainer,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      navyHeader: navyHeader ?? this.navyHeader,
      onNavyHeader: onNavyHeader ?? this.onNavyHeader,
    );
  }

  @override
  AppSemanticColors lerp(ThemeExtension<AppSemanticColors>? other, double t) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      success: Color.lerp(success, other.success, t)!,
      successContainer: Color.lerp(successContainer, other.successContainer, t)!,
      onSuccessContainer:
          Color.lerp(onSuccessContainer, other.onSuccessContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer: Color.lerp(warningContainer, other.warningContainer, t)!,
      onWarningContainer:
          Color.lerp(onWarningContainer, other.onWarningContainer, t)!,
      error: Color.lerp(error, other.error, t)!,
      errorContainer: Color.lerp(errorContainer, other.errorContainer, t)!,
      onErrorContainer: Color.lerp(onErrorContainer, other.onErrorContainer, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentContainer: Color.lerp(accentContainer, other.accentContainer, t)!,
      onAccentContainer:
          Color.lerp(onAccentContainer, other.onAccentContainer, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      navyHeader: Color.lerp(navyHeader, other.navyHeader, t)!,
      onNavyHeader: Color.lerp(onNavyHeader, other.onNavyHeader, t)!,
    );
  }
}

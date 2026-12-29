import 'package:flutter/material.dart';

import '../../domain/models/accessibility_settings.dart';
import 'app_tokens.dart';
import 'app_typography.dart';

/// Builds DayBook's pure OLED theme honoring Part 25 reading comfort,
/// high-contrast mode (thicker borders + brighter lime `#D4FF00`),
/// large-touch targets (`60 dp`), and visible external keyboard focus rings.
class AccessibleTheme {
  static const Color highContrastLime = Color(0xFFD4FF00);
  static const Color highContrastBorder = Color(0xFF8C8C8C);
  static const Color highContrastSecondary = Color(0xFFE5E5E5);

  static Color accentFor(AccessibilitySettings settings) =>
      settings.highContrast ? highContrastLime : AppColors.accentLime;

  static Color borderFor(AccessibilitySettings settings) =>
      settings.highContrast ? highContrastBorder : AppColors.border;

  static double borderWidthFor(AccessibilitySettings settings) =>
      settings.highContrast ? 2.0 : 1.0;

  static Color secondaryTextFor(AccessibilitySettings settings) =>
      settings.highContrast ? highContrastSecondary : AppColors.textSecondary;

  static ThemeData buildTheme(AccessibilitySettings settings) {
    final lime = accentFor(settings);
    final borderColor = borderFor(settings);
    final borderWidth = borderWidthFor(settings);
    final secondaryText = secondaryTextFor(settings);
    final minTouch = settings.minTouchTargetDp;
    final focusRingColor = settings.highContrast ? AppColors.textPrimary : lime;

    WidgetStateProperty<BorderSide?> focusSide(BorderSide base) =>
        WidgetStateProperty.resolveWith((states) {
          if (settings.keyboardFocusRings && states.contains(WidgetState.focused)) {
            return BorderSide(color: focusRingColor, width: settings.highContrast ? 3.0 : 2.5);
          }
          return base;
        });

    WidgetStateProperty<Color?> focusOverlay() =>
        WidgetStateProperty.resolveWith((states) {
          if (settings.keyboardFocusRings && states.contains(WidgetState.focused)) {
            return lime.withValues(alpha: 0.22);
          }
          return null;
        });

    final baseText = Typography.material2021().white.apply(
          bodyColor: AppColors.textPrimary,
          displayColor: AppColors.textPrimary,
        );
    final tunedText = TextTheme(
      displayLarge: baseText.displayLarge?.copyWith(height: settings.lineHeightMultiplier, letterSpacing: settings.letterSpacing),
      headlineMedium: baseText.headlineMedium?.copyWith(height: settings.lineHeightMultiplier, letterSpacing: settings.letterSpacing),
      titleLarge: baseText.titleLarge?.copyWith(height: settings.lineHeightMultiplier, letterSpacing: settings.letterSpacing),
      titleMedium: baseText.titleMedium?.copyWith(height: settings.lineHeightMultiplier, letterSpacing: settings.letterSpacing),
      bodyLarge: baseText.bodyLarge?.copyWith(height: settings.lineHeightMultiplier, letterSpacing: settings.letterSpacing),
      bodyMedium: baseText.bodyMedium?.copyWith(height: settings.lineHeightMultiplier, letterSpacing: settings.letterSpacing),
      bodySmall: baseText.bodySmall?.copyWith(color: secondaryText, height: settings.lineHeightMultiplier, letterSpacing: settings.letterSpacing),
      labelLarge: baseText.labelLarge?.copyWith(letterSpacing: settings.letterSpacing),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.bg,
      canvasColor: AppColors.bg,
      cardColor: AppColors.surface1,
      focusColor: settings.keyboardFocusRings ? lime.withValues(alpha: 0.25) : Colors.transparent,
      visualDensity: settings.largeTouchMode ? VisualDensity.comfortable : VisualDensity.standard,
      textTheme: tunedText,
      colorScheme: ColorScheme.dark(
        primary: lime,
        onPrimary: AppColors.textOnLime,
        surface: AppColors.surface1,
        onSurface: AppColors.textPrimary,
        secondary: lime,
        onSecondary: AppColors.textOnLime,
        outline: borderColor,
        error: AppColors.errorRed,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: AppTypography.screenTitle.copyWith(
          color: lime,
          letterSpacing: settings.letterSpacing,
        ),
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),
      dividerTheme: DividerThemeData(
        color: borderColor,
        thickness: borderWidth,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: borderColor, width: borderWidth),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(lime),
          foregroundColor: const WidgetStatePropertyAll(AppColors.textOnLime),
          minimumSize: WidgetStatePropertyAll(Size(minTouch, minTouch)),
          overlayColor: focusOverlay(),
          side: focusSide(BorderSide(color: lime, width: borderWidth)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: const WidgetStatePropertyAll(AppColors.textPrimary),
          minimumSize: WidgetStatePropertyAll(Size(minTouch, minTouch)),
          overlayColor: focusOverlay(),
          side: focusSide(BorderSide(color: borderColor, width: borderWidth)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(lime),
          minimumSize: WidgetStatePropertyAll(Size(minTouch, minTouch)),
          overlayColor: focusOverlay(),
          side: focusSide(BorderSide.none),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(minTouch, minTouch)),
          overlayColor: focusOverlay(),
          side: focusSide(BorderSide.none),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: borderColor, width: borderWidth),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: settings.keyboardFocusRings ? focusRingColor : lime,
            width: settings.highContrast ? 3.0 : 2.0,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface1,
        height: settings.largeTouchMode ? 88 : 80,
        indicatorColor: lime.withValues(alpha: settings.highContrast ? 0.28 : 0.15),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              color: lime,
              fontWeight: FontWeight.bold,
              fontSize: 11,
              letterSpacing: settings.letterSpacing,
            );
          }
          return TextStyle(
            color: secondaryText,
            fontSize: 11,
            letterSpacing: settings.letterSpacing,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: lime);
          }
          return IconThemeData(color: secondaryText);
        }),
      ),
    );
  }
}

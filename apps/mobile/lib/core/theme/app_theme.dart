import 'package:flutter/material.dart';

import '../design_system/tokens.dart';

/// Semantic color aliases kept for existing call sites; values now resolve
/// to the Editorial Commerce tokens in `core/design_system/tokens.dart`.
class AppColors {
  AppColors._();

  static const Color background = VColors.canvas;
  static const Color primary = VColors.primary;
  static const Color primaryDark = VColors.primaryHover;
  static const Color accent = VColors.clay;
  static const Color amber = VColors.warning;
  static const Color charcoal = VColors.text;
  static const Color muted = VColors.muted;
  static const Color border = VColors.border;
  static const Color imageBackground = VColors.surfaceAlt;
  static const Color surface = VColors.surface;
  static const Color success = VColors.success;
  static const Color error = VColors.error;
  static const Color softGreen = VColors.successBg;
  static const Color softAmber = VColors.clayTint;

  // Direct token accessors for new code.
  static const Color ink = VColors.ink;
  static const Color canvas = VColors.canvas;
  static const Color mineral = VColors.mineral;
  static const Color clay = VColors.clay;
  static const Color clayDark = VColors.clayDark;
  static const Color clayTint = VColors.clayTint;
  static const Color mineralTint = VColors.mineralTint;
}

class AppTheme {
  AppTheme._();

  static ThemeData build(Locale locale) {
    final bool isArabic = locale.languageCode == 'ar';
    // Bundled local fonts only: Inter (en/fr), IBM Plex Sans Arabic (ar),
    // each with the other as fallback.
    final String fontFamily = isArabic ? 'IBM Plex Sans Arabic' : 'Inter';

    const ColorScheme scheme = ColorScheme.light(
      primary: VColors.primary,
      onPrimary: Colors.white,
      primaryContainer: VColors.primaryLight,
      onPrimaryContainer: VColors.ink,
      secondary: VColors.clay,
      onSecondary: Colors.white,
      surface: VColors.surface,
      onSurface: VColors.text,
      error: VColors.error,
      outline: VColors.border,
    );

    final RoundedRectangleBorder cardBorder = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(VRadius.card),
      side: const BorderSide(color: VColors.border),
    );

    final OutlineInputBorder inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(VRadius.input),
      borderSide: const BorderSide(color: VColors.border),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: VColors.canvas,
      fontFamily: fontFamily,
      fontFamilyFallback: <String>[
        if (isArabic) 'Inter' else 'IBM Plex Sans Arabic',
      ],
      textTheme: VType.textTheme(fontFamily, arabic: isArabic),
      appBarTheme: AppBarTheme(
        backgroundColor: VColors.canvas,
        foregroundColor: VColors.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          height: 1.3,
          color: VColors.text,
        ),
        iconTheme: const IconThemeData(color: VColors.text, size: 24),
      ),
      cardTheme: CardTheme(
        color: VColors.surface,
        elevation: 0,
        shape: cardBorder,
        margin: EdgeInsets.zero,
      ),
      dividerTheme: const DividerThemeData(color: VColors.border, thickness: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: VColors.surface,
        prefixIconColor: VColors.mineral,
        suffixIconColor: VColors.mineral,
        hintStyle: TextStyle(
            fontFamily: fontFamily, color: VColors.muted, fontSize: 14),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(VRadius.input),
          borderSide: const BorderSide(color: VColors.primary, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(VRadius.input),
          borderSide: const BorderSide(color: VColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(VRadius.input),
          borderSide: const BorderSide(color: VColors.error, width: 1.4),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: VColors.ink,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 50),
          textStyle: TextStyle(
              fontFamily: fontFamily,
              fontSize: 15,
              fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(VRadius.button),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: VColors.ink,
          foregroundColor: Colors.white,
          elevation: 0,
          textStyle: TextStyle(
              fontFamily: fontFamily,
              fontSize: 15,
              fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(VRadius.button),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: VColors.ink,
          side: const BorderSide(color: VColors.border),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(VRadius.button),
          ),
          minimumSize: const Size(0, 48),
          textStyle: TextStyle(
              fontFamily: fontFamily,
              fontSize: 14,
              fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: VColors.ink,
          textStyle: TextStyle(
              fontFamily: fontFamily,
              fontSize: 14,
              fontWeight: FontWeight.w600),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: VColors.surface,
        selectedColor: VColors.primaryLight,
        side: const BorderSide(color: VColors.border),
        labelStyle: TextStyle(
            fontFamily: fontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: VColors.text),
        secondaryLabelStyle: TextStyle(
            fontFamily: fontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: VColors.text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: VColors.surface,
        indicatorColor: VColors.primaryLight,
        elevation: 0,
        height: 64,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => TextStyle(
            fontFamily: fontFamily,
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? VColors.ink
                : VColors.muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? VColors.primary
                : VColors.muted,
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => Colors.white,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? VColors.primary
              : VColors.subtleSurface,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => VColors.border,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? VColors.primary
              : Colors.transparent,
        ),
        checkColor: WidgetStateProperty.all(Colors.white),
        side: const BorderSide(color: VColors.mineral),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? VColors.primary
              : VColors.mineral,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: VColors.ink,
        contentTextStyle: TextStyle(
            fontFamily: fontFamily, color: Colors.white, fontSize: 14),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(VRadius.card)),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: VColors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(VRadius.card)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: VColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(VRadius.sheet)),
        ),
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: VColors.primary),
    );
  }
}

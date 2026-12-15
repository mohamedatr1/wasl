import 'package:flutter/material.dart';

/// Editorial Commerce design tokens. See docs/DESIGN_SYSTEM.md and
/// docs/REDESIGN_DECISIONS.md for rationale + contrast measurements.
class VColors {
  VColors._();

  // WASL palette (Royal Cobalt, white-first). See docs/BRAND_IDENTITY.md.
  static const Color primary = Color(0xFF2457D6);
  static const Color primaryHover = Color(0xFF1D48B5);
  static const Color primaryLight = Color(0xFFEEF3FF);
  static const Color ink = Color(0xFF152238);
  static const Color inkDeep = Color(0xFF0B1526);
  static const Color canvas = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceAlt = Color(0xFFF6F8FB);
  static const Color secondaryBg = Color(0xFFF6F8FB);
  static const Color subtleSurface = Color(0xFFF1F4F8);
  static const Color mineral = Color(0xFF98A2B3);
  static const Color mineralTint = Color(0xFFEEF3FF);
  static const Color clay = Color(0xFFF0795A);
  static const Color clayDark = Color(0xFFB84A2B);
  static const Color clayTint = Color(0xFFFFF1EB);
  static const Color coral = Color(0xFFF0795A);
  static const Color coralLight = Color(0xFFFFF1EB);
  static const Color text = Color(0xFF101828);
  static const Color muted = Color(0xFF667085);
  static const Color tertiary = Color(0xFF98A2B3);
  static const Color disabledText = Color(0xFFB0B8C5);
  static const Color border = Color(0xFFE6EAF0);
  static const Color borderStrong = Color(0xFFD5DCE6);
  static const Color divider = Color(0xFFEDF0F4);
  static const Color success = Color(0xFF16865A);
  static const Color successBg = Color(0xFFEAF7F0);
  static const Color warning = Color(0xFFB7791F);
  static const Color warningBg = Color(0xFFFFF6E5);
  static const Color warningText = Color(0xFF8A5A12);
  static const Color error = Color(0xFFD64545);
  static const Color errorBg = Color(0xFFFFF0F0);
}

class VSpacing {
  VSpacing._();
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

class VRadius {
  VRadius._();
  static const double card = 14;
  static const double sheet = 20;
  static const double button = 12;
  static const double input = 12;
  static const double image = 12;
  static const double chip = 8;
}

class VMotion {
  VMotion._();
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration base = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 280);
  static const Curve curve = Curves.easeOutCubic;
}

/// Typography scale. Arabic uses taller line heights (≥1.5 for body).
class VType {
  VType._();

  static TextTheme textTheme(String fontFamily, {required bool arabic}) {
    final double bodyHeight = arabic ? 1.55 : 1.45;
    TextStyle style(double size, FontWeight weight, Color color,
            {double? height}) =>
        TextStyle(
          fontFamily: fontFamily,
          fontSize: size,
          fontWeight: weight,
          color: color,
          height: height,
        );
    return TextTheme(
      displaySmall: style(30, FontWeight.w800, VColors.text, height: 1.15),
      headlineSmall: style(24, FontWeight.w700, VColors.text, height: 1.2),
      titleLarge: style(20, FontWeight.w700, VColors.text, height: 1.3),
      titleMedium: style(15, FontWeight.w600, VColors.text, height: 1.35),
      titleSmall:
          style(14, FontWeight.w600, VColors.text, height: arabic ? 1.5 : 1.35),
      bodyLarge: style(16, FontWeight.w400, VColors.text, height: bodyHeight),
      bodyMedium: style(14, FontWeight.w400, VColors.text, height: bodyHeight),
      bodySmall: style(12.5, FontWeight.w400, VColors.muted,
          height: arabic ? 1.5 : 1.4),
      labelLarge: style(14, FontWeight.w600, VColors.text, height: 1.3),
      labelMedium: style(12.5, FontWeight.w600, VColors.text, height: 1.3),
      labelSmall: style(11, FontWeight.w600, VColors.muted, height: 1.3),
    );
  }

  // Semantic roles used by components.
  static TextStyle productName(String family) => TextStyle(
        fontFamily: family,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: VColors.text,
      );

  static TextStyle price(String family) => TextStyle(
        fontFamily: family,
        fontSize: 17,
        fontWeight: FontWeight.w800,
        height: 1.3,
        color: VColors.ink,
      );

  static TextStyle meta(String family) => TextStyle(
        fontFamily: family,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.35,
        color: VColors.muted,
      );

  static TextStyle kicker(String family) => TextStyle(
        fontFamily: family,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        height: 1.3,
        letterSpacing: 1.2,
        color: VColors.clayDark,
      );
}

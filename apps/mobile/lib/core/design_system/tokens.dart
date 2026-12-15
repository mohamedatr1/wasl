import 'package:flutter/material.dart';

/// Editorial Commerce design tokens. See docs/DESIGN_SYSTEM.md and
/// docs/REDESIGN_DECISIONS.md for rationale + contrast measurements.
class VColors {
  VColors._();

  static const Color ink = Color(0xFF182B3A);
  static const Color inkDeep = Color(0xFF0F1F2A);
  static const Color canvas = Color(0xFFF4F1E8);
  static const Color surface = Color(0xFFFFFDF8);
  static const Color surfaceAlt = Color(0xFFECE7DA);
  static const Color mineral = Color(0xFF718B8F);
  static const Color mineralTint = Color(0xFFE4EBEB);
  static const Color clay = Color(0xFFC86A4A);
  static const Color clayDark = Color(0xFF9A4A2E);
  static const Color clayTint = Color(0xFFF6E4D8);
  static const Color text = Color(0xFF20282C);

  /// Adjusted from #68716F (4.45:1 on canvas) to pass 4.5:1 (5.27:1).
  static const Color muted = Color(0xFF5B6663);
  static const Color border = Color(0xFFDFDBD1);
  static const Color success = Color(0xFF347454);
  static const Color warning = Color(0xFFA86D32);
  static const Color warningText = Color(0xFF8A5A24);
  static const Color error = Color(0xFFB64C46);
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
  static const double card = 12;
  static const double sheet = 20;
  static const double button = 10;
  static const double input = 10;
  static const double image = 12;
  static const double chip = 999;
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
      displaySmall: style(28, FontWeight.w800, VColors.text, height: 1.15),
      headlineSmall: style(22, FontWeight.w700, VColors.text, height: 1.2),
      titleLarge: style(18, FontWeight.w700, VColors.text, height: 1.3),
      titleMedium: style(15, FontWeight.w600, VColors.text, height: 1.35),
      titleSmall: style(14, FontWeight.w600, VColors.text, height: arabic ? 1.5 : 1.35),
      bodyLarge: style(16, FontWeight.w400, VColors.text, height: bodyHeight),
      bodyMedium: style(14, FontWeight.w400, VColors.text, height: bodyHeight),
      bodySmall: style(12.5, FontWeight.w400, VColors.muted, height: arabic ? 1.5 : 1.4),
      labelLarge: style(14, FontWeight.w600, VColors.text, height: 1.3),
      labelMedium: style(12.5, FontWeight.w600, VColors.text, height: 1.3),
      labelSmall: style(11, FontWeight.w600, VColors.muted, height: 1.3),
    );
  }

  // Semantic roles used by components.
  static TextStyle productName(String family) => TextStyle(
        fontFamily: family,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: VColors.text,
      );

  static TextStyle price(String family) => TextStyle(
        fontFamily: family,
        fontSize: 16,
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

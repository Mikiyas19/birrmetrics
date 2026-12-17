import 'package:flutter/material.dart';

abstract final class AppColors {
  static const Color primary = Color(0xFF0B6B57);
  static const Color primaryLight = Color(0xFF2C8B75);
  static const Color primaryDark = Color(0xFF064D41);
  static const Color accent = Color(0xFF985700);
  static const Color accentDark = Color(0xFFFFC36E);
  static const Color accentSoft = Color(0xFFFFEDCC);

  static const Color success = Color(0xFF18794E);
  static const Color successDark = Color(0xFF75D6A2);
  static const Color warning = Color(0xFF9A5B00);
  static const Color warningDark = Color(0xFFFFC36E);
  static const Color danger = Color(0xFFB3261E);
  static const Color dangerDark = Color(0xFFFFB4AB);
  static const Color info = Color(0xFF3669A3);

  static const Color bg = Color(0xFFF6F8F6);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceAlt = Color(0xFFEEF3F0);
  static const Color border = Color(0xFFDCE5E0);

  static const Color textPrimary = Color(0xFF17221E);
  static const Color textSecondary = Color(0xFF46564F);
  static const Color textMuted = Color(0xFF5C6B64);

  static const Color darkBg = Color(0xFF101715);
  static const Color darkSurface = Color(0xFF171F1C);
  static const Color darkSurface2 = Color(0xFF202B27);
  static const Color darkBorder = Color(0xFF34413B);

  static const Color darkText = Color(0xFFE7F0EC);
  static const Color darkMuted = Color(0xFFB4C3BC);

  static Color accentFor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? accentDark : accent;

  static Color successFor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? successDark : success;

  static Color warningFor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? warningDark : warning;

  static Color dangerFor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dangerDark : danger;

  static const List<Color> categoryPalette = <Color>[
    Color(0xFF087F68),
    Color(0xFF3569B0),
    Color(0xFF96520B),
    Color(0xFF7655A8),
    Color(0xFF983C62),
    Color(0xFF806000),
    Color(0xFF0F706F),
    Color(0xFFB7463C),
    Color(0xFF565CB4),
    Color(0xFF5B7D26),
  ];
}

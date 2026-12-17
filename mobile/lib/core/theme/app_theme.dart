import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/cupertino.dart';
import 'package:birrmetrics/core/theme/app_colors.dart';
import 'package:birrmetrics/core/theme/app_radius.dart';
import 'package:birrmetrics/core/theme/app_spacing.dart';
import 'package:birrmetrics/core/theme/app_typography.dart';

abstract final class AppTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final bool isDark = brightness == Brightness.dark;
    final ColorScheme scheme = isDark
        ? const ColorScheme.dark(
            primary: Color(0xFF8DD9C5),
            onPrimary: Color(0xFF00382D),
            secondary: AppColors.accentDark,
            onSecondary: Color(0xFF402500),
            primaryContainer: Color(0xFF005143),
            onPrimaryContainer: Color(0xFFB7F1E2),
            secondaryContainer: Color(0xFF5C3A10),
            onSecondaryContainer: Color(0xFFFFDDB0),
            tertiary: Color(0xFFAAC7FF),
            onTertiary: Color(0xFF1F345B),
            tertiaryContainer: Color(0xFF334B73),
            onTertiaryContainer: Color(0xFFDCE6FF),
            surface: AppColors.darkSurface,
            onSurface: AppColors.darkText,
            error: AppColors.dangerDark,
            onError: Color(0xFF690005),
            outline: AppColors.darkBorder)
        : const ColorScheme.light(
            primary: AppColors.primary,
            onPrimary: Colors.white,
            secondary: AppColors.accent,
            onSecondary: Colors.white,
            primaryContainer: Color(0xFFD8F1EB),
            onPrimaryContainer: Color(0xFF00211A),
            secondaryContainer: AppColors.accentSoft,
            onSecondaryContainer: Color(0xFF2D1600),
            tertiary: Color(0xFF435F91),
            onTertiary: Colors.white,
            tertiaryContainer: Color(0xFFE0E7F5),
            onTertiaryContainer: Color(0xFF15223D),
            surface: AppColors.surface,
            onSurface: AppColors.textPrimary,
            error: AppColors.danger,
            onError: Colors.white,
            outline: AppColors.border);

    final TextTheme textTheme = AppTypography.buildTextTheme(brightness);
    final Color bg = isDark ? AppColors.darkBg : AppColors.bg;
    final Color surface = isDark ? AppColors.darkSurface : AppColors.surface;
    final Color border = isDark ? AppColors.darkBorder : AppColors.border;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        systemOverlayStyle: isDark
            ? const SystemUiOverlayStyle(
                statusBarBrightness: Brightness.dark,
                statusBarIconBrightness: Brightness.light)
            : const SystemUiOverlayStyle(
                statusBarBrightness: Brightness.light,
                statusBarIconBrightness: Brightness.dark),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
            borderRadius: AppRadius.allLg, side: BorderSide(color: border)),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.darkSurface2 : AppColors.surfaceAlt,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.md),
        hintStyle: textTheme.bodyMedium?.copyWith(
            color: isDark ? AppColors.darkMuted : AppColors.textMuted),
        labelStyle: textTheme.bodyMedium?.copyWith(
            color: isDark ? AppColors.darkMuted : AppColors.textSecondary),
        // We use const for the parts that don't change
        border: OutlineInputBorder(
          borderRadius: AppRadius.allMd,
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.allMd,
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
            borderRadius: AppRadius.allMd,
            borderSide: BorderSide(color: scheme.primary, width: 1.5)),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.allMd,
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.allMd,
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size.fromHeight(52),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.allMd),
          textStyle: textTheme.labelLarge,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          minimumSize: const Size.fromHeight(52),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.allMd),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
            foregroundColor: scheme.primary, textStyle: textTheme.labelLarge),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.allMd),
          side: BorderSide(color: border),
          textStyle: textTheme.labelLarge,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? AppColors.darkSurface2 : AppColors.surfaceAlt,
        selectedColor: scheme.primary.withValues(alpha: 0.12),
        labelStyle: textTheme.labelMedium,
        side: BorderSide(color: border),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.allPill),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: scheme.secondary.withValues(alpha: 0.12),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelSmall?.copyWith(
              color: selected
                  ? scheme.secondary
                  : (isDark ? AppColors.darkMuted : AppColors.textMuted),
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
              color: selected
                  ? scheme.secondary
                  : (isDark ? AppColors.darkMuted : AppColors.textMuted),
              size: 24);
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isDark ? AppColors.darkSurface2 : AppColors.textPrimary,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.allMd),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        constraints: const BoxConstraints(maxWidth: 560),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.allXl),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        constraints: const BoxConstraints(maxWidth: 720),
        showDragHandle: true,
        dragHandleColor: border,
        shape: const RoundedRectangleBorder(
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(AppRadius.xl))),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:birrmetrics/core/theme/app_colors.dart';
import 'package:birrmetrics/core/theme/app_theme.dart';
import 'package:birrmetrics/core/theme/app_typography.dart';

void main() {
  testWidgets('light and dark semantic color pairs remain readable',
      (tester) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final scheme = theme.colorScheme;

      expect(_contrast(scheme.primary, scheme.onPrimary),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(scheme.secondary, scheme.onSecondary),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(scheme.tertiary, scheme.onTertiary),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(scheme.surface, scheme.onSurface),
          greaterThanOrEqualTo(4.5));
      expect(
        _contrast(scheme.primaryContainer, scheme.onPrimaryContainer),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(scheme.secondaryContainer, scheme.onSecondaryContainer),
        greaterThanOrEqualTo(4.5),
      );
    }

    for (final color in AppColors.categoryPalette) {
      expect(
        _contrast(Colors.white, color),
        greaterThanOrEqualTo(4.5),
        reason: 'Pie-chart labels must contrast with $color',
      );
    }

    for (final color in [
      AppColors.success,
      AppColors.warning,
      AppColors.danger,
    ]) {
      expect(_contrast(color, Colors.white), greaterThanOrEqualTo(4.5));
    }
    for (final color in [
      AppColors.successDark,
      AppColors.warningDark,
      AppColors.dangerDark,
    ]) {
      expect(
        _contrast(color, AppColors.darkSurface),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  test('all dark-mode text styles remain readable on dark surfaces', () {
    final textTheme = AppTypography.buildTextTheme(Brightness.dark);
    final styles = [
      textTheme.displayLarge,
      textTheme.displayMedium,
      textTheme.displaySmall,
      textTheme.headlineLarge,
      textTheme.headlineMedium,
      textTheme.headlineSmall,
      textTheme.titleLarge,
      textTheme.titleMedium,
      textTheme.titleSmall,
      textTheme.bodyLarge,
      textTheme.bodyMedium,
      textTheme.bodySmall,
      textTheme.labelLarge,
      textTheme.labelMedium,
      textTheme.labelSmall,
    ];

    for (final style in styles) {
      expect(style?.color, isNotNull);
      expect(
        _contrast(style!.color!, AppColors.darkSurface),
        greaterThanOrEqualTo(4.5),
        reason: 'Dark-mode text style $style must contrast with dark surfaces',
      );
    }
  });
}

double _contrast(Color foreground, Color background) {
  final first = foreground.computeLuminance();
  final second = background.computeLuminance();
  final lighter = first > second ? first : second;
  final darker = first > second ? second : first;
  return (lighter + 0.05) / (darker + 0.05);
}

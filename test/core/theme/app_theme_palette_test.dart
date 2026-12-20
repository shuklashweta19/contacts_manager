import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:contacts_manager/core/theme/app_theme.dart';

void main() {
  test('light and dark palettes retain accessible foreground contrast', () {
    final themes = [AppTheme.light(), AppTheme.dark()];
    const expectedPalettes = [
      (
        primary: Color(0xFF6A5ACD),
        secondary: Color(0xFFA67CBA),
        tertiary: Color(0xFFFFD700),
      ),
      (
        primary: Color(0xFFB8AEFF),
        secondary: Color(0xFFD0A9DE),
        tertiary: Color(0xFFFFD700),
      ),
    ];

    for (var index = 0; index < themes.length; index++) {
      final theme = themes[index];
      final scheme = theme.colorScheme;
      final expected = expectedPalettes[index];

      expect(scheme.primary, expected.primary);
      expect(scheme.secondary, expected.secondary);
      expect(scheme.tertiary, expected.tertiary);
      expect(
        _contrastRatio(scheme.onPrimary, scheme.primary),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(scheme.onTertiary, scheme.tertiary),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(scheme.onSurface, scheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(scheme.onSurfaceVariant, theme.cardTheme.color!),
        greaterThanOrEqualTo(4.5),
        reason: 'list tile subtitle contrast',
      );
      expect(
        _contrastRatio(scheme.primary, scheme.surface),
        greaterThanOrEqualTo(3),
        reason: 'section header and input focus contrast',
      );
      expect(
        _contrastRatio(scheme.onSecondary, scheme.secondary),
        greaterThanOrEqualTo(4.5),
        reason:
            'onSecondary=${scheme.onSecondary}, secondary=${scheme.secondary}',
      );
      expect(
        _contrastRatio(scheme.onSecondaryContainer, scheme.secondaryContainer),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(scheme.onTertiaryContainer, scheme.tertiaryContainer),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(
          theme.chipTheme.labelStyle!.color!,
          theme.chipTheme.backgroundColor!,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(scheme.error, theme.cardTheme.color!),
        greaterThanOrEqualTo(3),
        reason: 'failed sync icon contrast',
      );
      expect(
        _contrastRatio(scheme.onErrorContainer, scheme.errorContainer),
        greaterThanOrEqualTo(4.5),
        reason: 'error banner text contrast',
      );
      expect(
        _contrastRatio(
          theme.textButtonTheme.style!.foregroundColor!.resolve(const {})!,
          scheme.tertiaryContainer,
        ),
        greaterThanOrEqualTo(4.5),
        reason: 'info banner action contrast',
      );
      expect(
        _contrastRatio(
          theme.outlinedButtonTheme.style!.foregroundColor!.resolve(const {})!,
          scheme.surface,
        ),
        greaterThanOrEqualTo(4.5),
        reason: 'outlined button label contrast',
      );
      expect(
        _contrastRatio(
          theme.floatingActionButtonTheme.foregroundColor!,
          theme.floatingActionButtonTheme.backgroundColor!,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(
          theme.snackBarTheme.contentTextStyle!.color!,
          theme.snackBarTheme.backgroundColor!,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(
          theme.snackBarTheme.actionTextColor!,
          theme.snackBarTheme.backgroundColor!,
        ),
        greaterThanOrEqualTo(4.5),
      );
    }
  });
}

double _contrastRatio(Color foreground, Color background) {
  final first = _relativeLuminance(foreground);
  final second = _relativeLuminance(background);
  final lighter = first > second ? first : second;
  final darker = first > second ? second : first;
  return (lighter + 0.05) / (darker + 0.05);
}

double _relativeLuminance(Color color) {
  final argb = color.toARGB32();

  double linearize(int channel) {
    final value = channel / 255;
    return value <= 0.04045
        ? value / 12.92
        : ((value + 0.055) / 1.055) *
              ((value + 0.055) / 1.055) *
              ((value + 0.055) / 1.055);
  }

  return 0.2126 * linearize((argb >> 16) & 0xFF) +
      0.7152 * linearize((argb >> 8) & 0xFF) +
      0.0722 * linearize(argb & 0xFF);
}

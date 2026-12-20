import 'package:flutter/material.dart';

class AppTheme {
  const AppTheme._();

  static const Color _slateBlue = Color(0xFF6A5ACD);
  static const Color _orchid = Color(0xFFA67CBA);
  static const Color _gold = Color(0xFFFFD700);
  static const Color _lavender = Color(0xFFE6E6FA);
  static const Color _khaki = Color(0xFFF0E68C);
  static const Color _deepInk = Color(0xFF211B35);
  static const Color _accessibleSlate = Color(0xFF5141B5);

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: _slateBlue,
          brightness: brightness,
        ).copyWith(
          primary: isDark ? const Color(0xFFB8AEFF) : _slateBlue,
          onPrimary: isDark ? _deepInk : Colors.white,
          primaryContainer: isDark
              ? const Color(0xFF332D58)
              : const Color(0xFFDCD6FF),
          onPrimaryContainer: isDark
              ? const Color(0xFFE8E3FF)
              : const Color(0xFF211A4B),
          secondary: isDark ? const Color(0xFFD0A9DE) : _orchid,
          onSecondary: isDark ? _deepInk : const Color(0xFF160D20),
          secondaryContainer: isDark
              ? const Color(0xFF402F49)
              : const Color(0xFFEADCF0),
          onSecondaryContainer: isDark
              ? const Color(0xFFF0DFF5)
              : const Color(0xFF271A32),
          tertiary: _gold,
          onTertiary: _deepInk,
          tertiaryContainer: isDark ? const Color(0xFF5A5018) : _khaki,
          onTertiaryContainer: isDark
              ? const Color(0xFFF7F0C0)
              : const Color(0xFF242000),
          surface: isDark ? const Color(0xFF14121F) : _lavender,
          onSurface: isDark ? const Color(0xFFE9E5F5) : const Color(0xFF201D2D),
          surfaceTint: isDark ? const Color(0xFFB8AEFF) : _lavender,
          surfaceContainerLowest: isDark
              ? const Color(0xFF100E19)
              : const Color(0xFFFAF9FF),
          surfaceContainerLow: isDark
              ? const Color(0xFF191725)
              : const Color(0xFFF4F2FC),
          surfaceContainer: isDark
              ? const Color(0xFF1E1B2B)
              : const Color(0xFFF0EEF9),
          surfaceContainerHigh: isDark
              ? const Color(0xFF252233)
              : const Color(0xFFECEAF6),
          surfaceContainerHighest: isDark
              ? const Color(0xFF302D40)
              : const Color(0xFFE5E2F0),
        );
    final outlineSubtle = colorScheme.outlineVariant.withValues(
      alpha: isDark ? 0.55 : 0.65,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.surface,
      iconTheme: const IconThemeData(size: 22),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 1,
        titleTextStyle: TextStyle(
          color: colorScheme.onSurface,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: isDark ? colorScheme.primary : _accessibleSlate,
          side: BorderSide(color: colorScheme.primary),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: isDark ? colorScheme.primary : _accessibleSlate,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: isDark ? const Color(0xFF1E1B2B) : const Color(0xFFFAF9FF),
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: outlineSubtle),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: outlineSubtle,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        minLeadingWidth: 40,
        minVerticalPadding: 10,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? colorScheme.surfaceContainerHigh : _lavender,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: outlineSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: outlineSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: _gold,
        foregroundColor: _deepInk,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: colorScheme.onSurface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: outlineSubtle),
        ),
      ),
      dialogTheme: DialogThemeData(
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: colorScheme.onSurface,
          fontSize: 24,
          fontWeight: FontWeight.w500,
        ),
        contentTextStyle: TextStyle(color: colorScheme.onSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colorScheme.secondaryContainer,
        labelStyle: TextStyle(color: colorScheme.onSecondaryContainer),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide(color: outlineSubtle),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark
            ? colorScheme.surfaceContainerHighest
            : const Color(0xFF302D40),
        actionTextColor: isDark
            ? colorScheme.primary
            : colorScheme.primaryContainer,
        contentTextStyle: const TextStyle(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../domain/analysis.dart';

/// Large type and large tap targets: the app is used at a cold-room door,
/// often in gloves.
class AppTheme {
  AppTheme._();

  /// Cold-chain teal. The one brand colour.
  static const Color accent = Color(0xFF0E7490);

  static const Color failInk = Color(0xFFB42318);
  static const Color passInk = Color(0xFF15803D);
  static const Color checkInk = Color(0xFF9A5B00);

  static const double tapTarget = 56;

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: base.textTheme.copyWith(
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontSize: 28,
          fontWeight: FontWeight.w700,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontSize: 21,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 16),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 15),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(tapTarget),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, tapTarget),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide.none,
        ),
      ),
      listTileTheme: const ListTileThemeData(minVerticalPadding: 12),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static Color _ink(int level, ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    return switch (level) {
      0 => dark ? const Color(0xFF7BDCA0) : passInk,
      1 => dark ? const Color(0xFFFFC870) : checkInk,
      _ => dark ? const Color(0xFFFF8A80) : failInk,
    };
  }

  static Color verdictColor(Verdict v, ColorScheme scheme) =>
      _ink(v.index, scheme);

  static Color statusColor(StatusKind s, ColorScheme scheme) => switch (s) {
    StatusKind.ok => _ink(0, scheme),
    StatusKind.alarm => _ink(2, scheme),
    StatusKind.noData || StatusKind.overdue => _ink(1, scheme),
  };

  static Color outColor(ColorScheme scheme) => _ink(2, scheme);
}

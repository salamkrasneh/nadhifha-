import 'package:flutter/material.dart';

class AppTheme {
  const AppTheme._();

  static const background = Color(0xFFF5EFE4);
  static const foreground = Color(0xFF1B2A2F);
  static const card = Color(0xFFFFFAF1);
  static const primary = Color(0xFF0B5D63);
  static const primarySoft = Color(0xFFDCEDEC);
  static const primaryForeground = Color(0xFFFFF8EC);
  static const secondary = Color(0xFFEADFCB);
  static const muted = Color(0xFFECE3D3);
  static const mutedForeground = Color(0xFF6E6A60);
  static const accent = Color(0xFFF2B33D);
  static const destructive = Color(0xFFC2412D);
  static const dirty = Color(0xFFD9472B);
  static const dirtySoft = Color(0xFFF8DCD3);
  static const clean = Color(0xFF2E8B57);
  static const cleanSoft = Color(0xFFD6EEDD);
  static const inProgress = Color(0xFFD49A14);
  static const inProgressSoft = Color(0xFFF9EBC0);
  static const border = Color(0xFFDFD3BE);

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
      surface: card,
      error: destructive,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      fontFamily: 'IBM Plex Sans Arabic',
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: foreground,
        centerTitle: false,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
      ),
    );
  }
}

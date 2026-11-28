import 'package:flutter/material.dart';

class AppTheme {
  // Brand & Trading Colors
  static const Color background = Color(0xFF090D14);
  static const Color surface = Color(0xFF131823);
  static const Color surfaceLight = Color(0xFF1C2333);
  static const Color border = Color(0xFF263045);
  
  static const Color primary = Color(0xFF00E699); // Neon Trading Green (Buy)
  static const Color danger = Color(0xFFFF3B56);  // Neon Trading Red (Sell)
  static const Color warning = Color(0xFFFFB020); // Amber / Neutral
  static const Color accent = Color(0xFF3875FF);  // Electric Blue
  
  static const Color textPrimary = Color(0xFFF3F5F9);
  static const Color textSecondary = Color(0xFF8B98AD);
  static const Color textMuted = Color(0xFF536077);

  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      primaryColor: primary,
      colorScheme: const ColorScheme.dark(
        primary: primary,
        secondary: accent,
        surface: surface,
        error: danger,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: textPrimary),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: border, width: 1),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: primary,
        unselectedItemColor: textMuted,
        type: BottomNavigationBarType.fixed,
        elevation: 10,
        selectedLabelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        unselectedLabelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
      ),
    );
  }
}

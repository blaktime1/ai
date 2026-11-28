import 'package:flutter/material.dart';

class AppTheme {
  // Exact Colors from Screenshots
  static const Color background = Color(0xFF000000); // Pure Black
  static const Color surface = Color(0xFF0E0E0E);    // Card Surface
  static const Color surfaceLight = Color(0xFF181818); // Elevated Card
  static const Color border = Color(0xFF262626);      // Neutral Border
  static const Color goldBorder = Color(0xFFD49B00);  // Gold Card Border
  
  // Brand Gold/Amber Accent
  static const Color gold = Color(0xFFFFB703);        // Primary Yellow-Gold
  static const Color goldDark = Color(0xFFD49B00);
  static const Color primary = Color(0xFFFFB703);     // Gold as primary accent
  
  // Trading Action Colors
  static const Color buyGreen = Color(0xFF00E699);   // Trading Green
  static const Color sellRed = Color(0xFFFF3B56);    // Trading Red
  static const Color success = buyGreen;
  static const Color danger = sellRed;
  static const Color warning = Color(0xFFFFB703);
  
  // Typography
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFB0B0B0);
  static const Color textMuted = Color(0xFF6B6B6B);

  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      primaryColor: gold,
      colorScheme: const ColorScheme.dark(
        primary: gold,
        secondary: goldDark,
        surface: surface,
        error: sellRed,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
        iconTheme: IconThemeData(color: gold),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: border, width: 1),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Color(0xFF0A0A0A),
        selectedItemColor: gold,
        unselectedItemColor: textMuted,
        type: BottomNavigationBarType.fixed,
        elevation: 12,
        selectedLabelStyle: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
        unselectedLabelStyle: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500),
      ),
    );
  }
}

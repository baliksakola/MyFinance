import 'package:flutter/material.dart';

const emerald = Color(0xFF047857);
const deepGreen = Color(0xFF064E3B);
const offWhite = Color(0xFFF8FAF7);
const charcoal = Color(0xFF121614);

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(seedColor: emerald, brightness: brightness).copyWith(
        primary: dark ? const Color(0xFF34D399) : emerald,
        onPrimary: dark ? const Color(0xFF00281A) : Colors.white,
        secondary: dark ? const Color(0xFF6EE7B7) : deepGreen,
        surface: dark ? charcoal : offWhite,
      );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    fontFamily: 'PlusJakartaSans',
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: dark ? const Color(0xFF1C221F) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}

import 'package:fintrack_data/fintrack_data.dart';
import 'package:flutter/material.dart';

/// Ikon garis yang bisa dipilih. Yang disimpan adalah kuncinya.
const categoryIcons = <String, IconData>{
  'food': Icons.restaurant_outlined,
  'transport': Icons.directions_bus_outlined,
  'bike': Icons.directions_bike_outlined,
  'shopping': Icons.shopping_bag_outlined,
  'bills': Icons.receipt_long_outlined,
  'home': Icons.home_outlined,
  'health': Icons.medical_services_outlined,
  'education': Icons.school_outlined,
  'fun': Icons.movie_outlined,
  'gift': Icons.card_giftcard_outlined,
  'work': Icons.work_outline,
  'money': Icons.payments_outlined,
};

/// Cukup kontras pada tema terang maupun gelap. Yang disimpan indeksnya,
/// jadi urutan tidak boleh diubah.
const categoryColors = <Color>[
  Color(0xFF059669),
  Color(0xFF2563EB),
  Color(0xFF7C3AED),
  Color(0xFFDB2777),
  Color(0xFFDC2626),
  Color(0xFFD97706),
  Color(0xFF0891B2),
  Color(0xFF64748B),
];

IconData categoryIcon(CategoryRow? category, IconData fallback) =>
    categoryIcons[category?.icon] ?? fallback;

Color? categoryColor(CategoryRow? category) {
  final index = category?.color;
  return index == null || index < 0 || index >= categoryColors.length
      ? null
      : categoryColors[index];
}

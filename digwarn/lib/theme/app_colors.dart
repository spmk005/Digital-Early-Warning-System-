import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Colors.white;
  static const Color border = Color(0xFFE2DDD9);
  static const Color borderSubtle = Color(0xFFE2E8F0);

  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textMuted = Color(0xFF64748B);

  static const Color teal = Color(0xFF0A6675);
  static const Color tealDark = Color(0xFF084F5B);
  static const Color skyPill = Color(0xFFA5E6FA);
  static const Color skyPillText = Color(0xFF0F4C5C);

  static const Color crimson = Color(0xFF9F120A);
  static const Color alertRed = Color(0xFFDC2626);
  static const Color alertRedSoft = Color(0xFFFEE2E2);
  static const Color alertRedText = Color(0xFF991B1B);

  static const Color amber = Color(0xFFD97706);
  static const Color amberSoft = Color(0xFFFDE6D2);
  static const Color amberText = Color(0xFF9A3412);

  static const Color greenSoft = Color(0xFF99F6B4);
  static const Color greenText = Color(0xFF065F46);
  static const Color clearGreen = Color(0xFF059669);

  static const Color segmentBg = Color(0xFFEEF3FC);
  static const Color roadBlue = Color(0xFFDCE9FB);
  static const Color roadShoulder = Color(0xFFBBD4F5);

  // Dark Civilian Mode palette
  static const Color darkBg = Color(0xFF0F172A);
  static const Color darkSurface = Color(0xFF1E293B);
  static const Color darkSurfaceRaised = Color(0xFF273449);
  static const Color darkBorder = Color(0xFF334155);
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkGreenBg = Color(0xFF0F2D27);
  static const Color darkGreenIconBg = Color(0xFF144839);
  static const Color darkGreenBorder = Color(0xFF1E6B52);
  static const Color darkGreenAccent = Color(0xFF10B981);
  static const Color darkAmberBg = Color(0xFF2E271E);
  static const Color darkAmberAccent = Color(0xFFF59E0B);
  static const Color darkBlueDot = Color(0xFF3B82F6);
  static const Color darkBlueText = Color(0xFF60A5FA);
  static const Color darkInfoBg = Color(0xFF121E36);
  static const Color darkInfoBorder = Color(0xFF223558);

  // ClearLane semantic colors
  static const Color clGreen = Color(0xFF10B981);
  static const Color clAmber = Color(0xFFF59E0B);
  static const Color clRed = Color(0xFFEF4444);
  static const Color clRedDark = Color(0xFFB91C1C);
}

class ClearLanePalette {
  const ClearLanePalette({required this.isDark});

  final bool isDark;

  Color get bg => isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
  Color get surface => isDark ? const Color(0xFF1E293B) : Colors.white;
  Color get surfaceElevated =>
      isDark ? const Color(0xFF273449) : const Color(0xFFF8FAFC);
  Color get border =>
      isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
  Color get textPrimary =>
      isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
  Color get textSecondary =>
      isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
  Color get textMuted =>
      isDark ? const Color(0xFF64748B) : const Color(0xFF64748B);
  Color get navBar => isDark ? const Color(0xFF0B1220) : Colors.white;
  Color get hudSurface => isDark
      ? const Color(0xFF0F172A).withValues(alpha: 0.92)
      : Colors.white.withValues(alpha: 0.95);
}

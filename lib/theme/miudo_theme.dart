import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Miúdo Visual Identity — "Folha & Areia" (Warm Editorial Fintech).
/// Light mode is the default: warm alabaster canvas, crisp white cards,
/// deep sage emerald accents, and high-legibility charcoal typography.
class MiudoColors {
  const MiudoColors._();

  // Refined Single-Accent Palette (Minimalist Clean Finance)
  static const Color emerald = Color(0xFF176B55);
  static const Color emeraldBright = Color(0xFF57B894);
  static const Color emeraldDeep = Color(0xFF124E40);
  static const Color forestDark = Color(0xFF16352D);

  // Light Mode Surfaces (Ultra-Clean Off-White & Pure White)
  static const Color slateSurface = Color(0xFFF6F7F5);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color inputLight = Color(0xFFF2F4F1);
  static const Color borderLight = Color(0xFFE4E8E3);

  // Dark Mode Surfaces (Clean Neutral Charcoal)
  static const Color obsidian = Color(0xFF121715);
  static const Color cardDark = Color(0xFF1A211E);
  static const Color inputDark = Color(0xFF222B27);
  static const Color borderDark = Color(0xFF303A35);

  // Typography
  static const Color textPrimaryLight = Color(0xFF1D2823);
  static const Color textSecondaryLight = Color(0xFF748078);
  static const Color textPrimaryDark = Color(0xFFF2F4F1);
  static const Color textSecondaryDark = Color(0xFF9CA3AF);

  // Semantic Accents
  static const Color goldAccent = Color(0xFFB78843);
  static const Color billBlue = Color(0xFF547C9C);
}

class MiudoTheme {
  const MiudoTheme._();

  static TextTheme _buildTextTheme(TextTheme base, Color primary, Color muted) {
    final fontFamily = GoogleFonts.plusJakartaSans().fontFamily;
    final themed = base.apply(
      fontFamily: fontFamily,
      bodyColor: primary,
      displayColor: primary,
    );
    return themed.copyWith(
      headlineLarge: themed.headlineLarge?.copyWith(
        color: primary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.8,
      ),
      headlineMedium: themed.headlineMedium?.copyWith(
        color: primary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
      ),
      headlineSmall: themed.headlineSmall?.copyWith(
        color: primary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
      titleLarge: themed.titleLarge?.copyWith(
        color: primary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      titleMedium: themed.titleMedium?.copyWith(
        color: primary,
        fontWeight: FontWeight.w700,
      ),
      titleSmall: themed.titleSmall?.copyWith(
        color: primary,
        fontWeight: FontWeight.w700,
      ),
      bodyLarge: themed.bodyLarge?.copyWith(color: primary),
      bodyMedium: themed.bodyMedium?.copyWith(color: primary),
      bodySmall: themed.bodySmall?.copyWith(color: muted),
      labelLarge: themed.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    );
  }

  static ThemeData get light {
    final base = ThemeData(useMaterial3: true, brightness: Brightness.light);
    final colorScheme = ColorScheme.fromSeed(
      seedColor: MiudoColors.emerald,
      brightness: Brightness.light,
      primary: MiudoColors.emerald,
      secondary: MiudoColors.emeraldBright,
      surface: MiudoColors.cardLight,
      onSurface: MiudoColors.textPrimaryLight,
    );

    return base.copyWith(
      colorScheme: colorScheme,
      scaffoldBackgroundColor: MiudoColors.slateSurface,
      textTheme: _buildTextTheme(
        base.textTheme,
        MiudoColors.textPrimaryLight,
        MiudoColors.textSecondaryLight,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: MiudoColors.slateSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: MiudoColors.textPrimaryLight,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: MiudoColors.cardLight,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: MiudoColors.cardLight,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: MiudoColors.emerald.withValues(alpha: 0.09),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? MiudoColors.emerald : const Color(0xFF9CA3AF),
            size: 23,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return GoogleFonts.plusJakartaSans(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? MiudoColors.emerald : const Color(0xFF9CA3AF),
          );
        }),
      ),
      dividerTheme: const DividerThemeData(
        color: MiudoColors.borderLight,
        thickness: 1,
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: MiudoColors.inputLight,
        selectedColor: MiudoColors.emerald.withValues(alpha: 0.14),
        side: const BorderSide(color: MiudoColors.borderLight),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: GoogleFonts.plusJakartaSans(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: MiudoColors.textPrimaryLight,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: MiudoColors.inputLight,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        hintStyle: const TextStyle(color: Color(0xFF8C9691), fontSize: 14.5),
        labelStyle: const TextStyle(
          color: MiudoColors.textSecondaryLight,
          fontWeight: FontWeight.w600,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: MiudoColors.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: MiudoColors.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: MiudoColors.emerald, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.error, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.error, width: 1.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: MiudoColors.emerald,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(54),
          elevation: 0,
          textStyle: GoogleFonts.plusJakartaSans(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: MiudoColors.textPrimaryLight,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: MiudoColors.borderLight),
          textStyle: GoogleFonts.plusJakartaSans(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: MiudoColors.forestDark,
        contentTextStyle: GoogleFonts.plusJakartaSans(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  static ThemeData get dark {
    final base = ThemeData(useMaterial3: true, brightness: Brightness.dark);
    final colorScheme = ColorScheme.fromSeed(
      seedColor: MiudoColors.emeraldBright,
      brightness: Brightness.dark,
      primary: MiudoColors.emeraldBright,
      secondary: MiudoColors.emerald,
      surface: MiudoColors.cardDark,
      onSurface: MiudoColors.textPrimaryDark,
    );

    return base.copyWith(
      colorScheme: colorScheme,
      scaffoldBackgroundColor: MiudoColors.obsidian,
      textTheme: _buildTextTheme(
        base.textTheme,
        MiudoColors.textPrimaryDark,
        MiudoColors.textSecondaryDark,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: MiudoColors.obsidian,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: MiudoColors.textPrimaryDark,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: MiudoColors.cardDark,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: MiudoColors.cardDark,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: MiudoColors.emeraldBright.withValues(alpha: 0.14),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? MiudoColors.emeraldBright
                : const Color(0xFF748078),
            size: 23,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return GoogleFonts.plusJakartaSans(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? MiudoColors.emeraldBright
                : const Color(0xFF748078),
          );
        }),
      ),
      dividerTheme: const DividerThemeData(
        color: MiudoColors.borderDark,
        thickness: 1,
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: MiudoColors.inputDark,
        selectedColor: MiudoColors.emeraldBright.withValues(alpha: 0.18),
        side: const BorderSide(color: MiudoColors.borderDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: GoogleFonts.plusJakartaSans(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: MiudoColors.textPrimaryDark,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: MiudoColors.inputDark,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        hintStyle: const TextStyle(color: Color(0xFF6B7C75), fontSize: 14.5),
        labelStyle: const TextStyle(
          color: MiudoColors.textSecondaryDark,
          fontWeight: FontWeight.w600,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: MiudoColors.borderDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: MiudoColors.borderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: MiudoColors.emeraldBright,
            width: 1.8,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.error, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.error, width: 1.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: MiudoColors.emeraldBright,
          foregroundColor: const Color(0xFF062119),
          minimumSize: const Size.fromHeight(54),
          elevation: 0,
          textStyle: GoogleFonts.plusJakartaSans(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: MiudoColors.textPrimaryDark,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: MiudoColors.borderDark),
          textStyle: GoogleFonts.plusJakartaSans(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

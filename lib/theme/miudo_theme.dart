import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Unified border radii for the Miúdo "Noite Violeta" visual system,
/// matching the user's reference mockup.
class MiudoRadii {
  const MiudoRadii._();

  static const double sm = 10.0;
  static const double md = 16.0;
  static const double lg = 22.0;
  static const double pill = 999.0;
}

/// Miúdo Visual Identity — "Noite Violeta" (Modern Dark-First Fintech).
/// Deep obsidian-violet canvas, glowing purple hero accents, crisp hairline
/// borders, electric violet actions, and mint-green positive indicators.
class MiudoColors {
  const MiudoColors._();

  // Primary Brand Palette (Electric Violet & Soft Lavender)
  static const Color emerald = Color(0xFF7C3AED);
  static const Color emeraldBright = Color(0xFFC4B5FD);
  static const Color emeraldDeep = Color(0xFF5B21B6);
  static const Color forestDark = Color(0xFF1E1338);
  static const Color onEmeraldDark = Color(0xFF19102E);

  // Extended Violet Tokens for Gradients & Glows
  static const Color violetGlow = Color(0xFF8B5CF6);
  static const Color violetMid = Color(0xFF4C1D95);
  static const Color violetSurface = Color(0xFF21163F);

  // Light Mode Surfaces (Clean Lavender-Tinted Alabaster)
  static const Color slateSurface = Color(0xFFF6F5FA);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color inputLight = Color(0xFFEFECF7);
  static const Color borderLight = Color(0xFFE3DDF0);

  // Dark Mode Surfaces (Deep Obsidian-Violet matching the mockup)
  static const Color obsidian = Color(0xFF090611);
  static const Color cardDark = Color(0xFF151024);
  static const Color inputDark = Color(0xFF1E1733);
  static const Color borderDark = Color(0xFF2E234D);

  // Typography (WCAG AA+ contrast on respective surfaces)
  static const Color textPrimaryLight = Color(0xFF18112B);
  static const Color textSecondaryLight = Color(0xFF5B5273);
  static const Color hintLight = Color(0xFF746B8C);
  static const Color textPrimaryDark = Color(0xFFF8F7FC);
  static const Color textSecondaryDark = Color(0xFFA69EC0);
  static const Color hintDark = Color(0xFF8279A0);

  // Semantic Accents (matching the monthly summary vertical bars & pills)
  static const Color positiveDark = Color(0xFF34D399);
  static const Color positiveBgDark = Color(0xFF0C2E26);
  static const Color positiveLight = Color(0xFF059669);
  static const Color goldAccent = Color(0xFFFBBF24);
  static const Color goldAccentLight = Color(0xFFB45309);
  static const Color billBlue = Color(0xFF3B82F6);
  static const Color primarySoftLight = Color(0xFFF1EDFF);
  static const Color primarySoftDark = Color(0xFF1D163A);
  static const Color dangerLight = Color(0xFFBE123C);
  static const Color dangerDark = Color(0xFFFB7185);
  static const Color warnLight = Color(0xFFB45309);
  static const Color warnDark = Color(0xFFF59E0B);
}

class MiudoTheme {
  const MiudoTheme._();

  static TextTheme _buildTextTheme(TextTheme base, Color primary, Color muted) {
    final fontFamily = GoogleFonts.inter().fontFamily;
    final themed = base.apply(
      fontFamily: fontFamily,
      bodyColor: primary,
      displayColor: primary,
    );
    return themed.copyWith(
      headlineLarge: themed.headlineLarge?.copyWith(
        color: primary,
        fontWeight: FontWeight.w800,
        letterSpacing: -1.1,
        height: 1.1,
      ),
      headlineMedium: themed.headlineMedium?.copyWith(
        color: primary,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.7,
        height: 1.15,
      ),
      headlineSmall: themed.headlineSmall?.copyWith(
        color: primary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
      ),
      titleLarge: themed.titleLarge?.copyWith(
        color: primary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.35,
      ),
      titleMedium: themed.titleMedium?.copyWith(
        color: primary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.15,
      ),
      titleSmall: themed.titleSmall?.copyWith(
        color: primary,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: themed.bodyLarge?.copyWith(color: primary, height: 1.45),
      bodyMedium: themed.bodyMedium?.copyWith(color: primary, height: 1.45),
      bodySmall: themed.bodySmall?.copyWith(color: muted, height: 1.4),
      labelLarge: themed.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: 0.1,
      ),
    );
  }

  static ThemeData get light {
    final base = ThemeData(useMaterial3: true, brightness: Brightness.light);
    final colorScheme = ColorScheme.fromSeed(
      seedColor: MiudoColors.emerald,
      brightness: Brightness.light,
      primary: MiudoColors.emerald,
      secondary: MiudoColors.violetGlow,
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
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
          side: const BorderSide(color: MiudoColors.borderLight, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: MiudoColors.cardLight,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: MiudoColors.emerald.withValues(alpha: 0.12),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? MiudoColors.emerald
                : MiudoColors.textSecondaryLight,
            size: 22,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return GoogleFonts.inter(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? MiudoColors.emerald
                : MiudoColors.textSecondaryLight,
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
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.pill),
        ),
        labelStyle: GoogleFonts.inter(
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
        hintStyle: const TextStyle(color: MiudoColors.hintLight, fontSize: 14.5),
        labelStyle: const TextStyle(
          color: MiudoColors.textSecondaryLight,
          fontWeight: FontWeight.w600,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
          borderSide: const BorderSide(color: MiudoColors.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
          borderSide: const BorderSide(color: MiudoColors.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
          borderSide: const BorderSide(color: MiudoColors.emerald, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
          borderSide: BorderSide(color: colorScheme.error, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
          borderSide: BorderSide(color: colorScheme.error, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: MiudoColors.emerald,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(54),
          elevation: 0,
          textStyle: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(MiudoRadii.pill),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: MiudoColors.textPrimaryLight,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: MiudoColors.borderLight),
          textStyle: GoogleFonts.inter(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(MiudoRadii.pill),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: MiudoColors.cardLight,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.lg),
          side: const BorderSide(color: MiudoColors.borderLight),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: MiudoColors.forestDark,
        contentTextStyle: GoogleFonts.inter(
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
        ),
      ),
    );
  }

  static ThemeData get dark {
    final base = ThemeData(useMaterial3: true, brightness: Brightness.dark);
    final colorScheme = ColorScheme.fromSeed(
      seedColor: MiudoColors.emerald,
      brightness: Brightness.dark,
      primary: MiudoColors.emeraldBright,
      secondary: MiudoColors.violetGlow,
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
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
          side: const BorderSide(color: MiudoColors.borderDark, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF130E22),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: MiudoColors.violetGlow.withValues(alpha: 0.18),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? const Color(0xFFA78BFA)
                : MiudoColors.textSecondaryDark,
            size: 22,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return GoogleFonts.inter(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? const Color(0xFFA78BFA)
                : MiudoColors.textSecondaryDark,
          );
        }),
      ),
      dividerTheme: const DividerThemeData(
        color: MiudoColors.borderDark,
        thickness: 1,
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: MiudoColors.inputDark,
        selectedColor: MiudoColors.violetGlow.withValues(alpha: 0.22),
        side: const BorderSide(color: MiudoColors.borderDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.pill),
        ),
        labelStyle: GoogleFonts.inter(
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
        hintStyle: const TextStyle(color: MiudoColors.hintDark, fontSize: 14.5),
        labelStyle: const TextStyle(
          color: MiudoColors.textSecondaryDark,
          fontWeight: FontWeight.w600,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
          borderSide: const BorderSide(color: MiudoColors.borderDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
          borderSide: const BorderSide(color: MiudoColors.borderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
          borderSide: const BorderSide(
            color: MiudoColors.violetGlow,
            width: 1.6,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
          borderSide: BorderSide(color: colorScheme.error, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
          borderSide: BorderSide(color: colorScheme.error, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: MiudoColors.emerald,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(54),
          elevation: 0,
          textStyle: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(MiudoRadii.pill),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: MiudoColors.textPrimaryDark,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: MiudoColors.borderDark),
          textStyle: GoogleFonts.inter(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(MiudoRadii.pill),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: MiudoColors.cardDark,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.lg),
          side: const BorderSide(color: MiudoColors.borderDark),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: MiudoColors.cardDark,
        contentTextStyle: GoogleFonts.inter(
          color: MiudoColors.textPrimaryDark,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MiudoRadii.md),
          side: const BorderSide(color: MiudoColors.borderDark),
        ),
      ),
    );
  }
}

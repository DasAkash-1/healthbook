////
// [app_theme.dart] puro app er Material theme, Space Grotesk + Plus Jakarta Sans font ar Cobalt Blue gradient design token
//
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../utils/app_colors.dart';

// Unified Healthbook Design System
// Display titles & KPI highlights: Space Grotesk | Body, inputs & buttons: Plus Jakarta Sans
class AppTheme {
  AppTheme._();

  static const LinearGradient indigoHeader = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [kIndigoDark, kIndigoMid],
  );

  // Flagship Cobalt Blue gradient (Patient & Doctor Appointment + Featured Quick Access e exact same)
  static const LinearGradient electricBlueGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF5B80FF), kPrimaryBlue],
  );

  static const LinearGradient orangeGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF7B39), kOrange],
  );

  // Tonal pastel card gradients (Quick Access, Practice Overview ar detail banner e same continuity)
  static const LinearGradient lavenderCardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [kLavenderCardStart, kLavenderCardEnd],
  );

  static const LinearGradient skyCardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [kSkyCardStart, kSkyCardEnd],
  );

  static const LinearGradient peachCardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [kPeachCardStart, kPeachCardEnd],
  );

  static const LinearGradient mintCardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [kMintCardStart, kMintCardEnd],
  );

  // Doctor Cockpit executive hero gradient (calm obsidian-indigo contrast vs Patient sky blue)
  static const LinearGradient doctorHeroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [kDoctorHeroStart, kDoctorHeroEnd],
  );

  // Clinical Teal gradient (lab results, clinical records & verified care accents)
  static const LinearGradient tealGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF14B8A6), kTeal],
  );

  static const LinearGradient softBlueBackdrop = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.24, 1.0],
    colors: [Color(0xFFF2F5FF), kCard, kCard],
  );

  // Doctor screens er jonno crisp pure-white neutral fade (reference image er moto clean)
  static const LinearGradient doctorBackdrop = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.24, 1.0],
    colors: [Color(0xFFF4F6FA), kCard, kCard],
  );

  static bool get _isFlutterTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  // Bold geometric display font (Space Grotesk)
  static TextStyle display({
    double fontSize = 24,
    FontWeight fontWeight = FontWeight.w700,
    Color color = kTextDark,
    double? letterSpacing,
    double? height,
  }) {
    final ls = letterSpacing ?? (fontSize >= 22 ? -0.6 : -0.3);
    if (_isFlutterTest) {
      return TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        letterSpacing: ls,
        height: height,
      );
    }
    return GoogleFonts.spaceGrotesk(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: ls,
      height: height,
    );
  }

  // Unified page title across every main tab (Patient & Doctor)
  static TextStyle pageTitle({Color color = kTextDark}) =>
      display(fontSize: 27, fontWeight: FontWeight.w700, color: color, height: 1.15);

  // Unified section heading across every screen
  static TextStyle sectionTitle({Color color = kTextDark}) =>
      display(fontSize: 17.5, fontWeight: FontWeight.w700, color: color, height: 1.2);

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: kPrimaryBlue,
      primary: kPrimaryBlue,
      secondary: kInkBlack,
      surface: kCard,
      error: kTextDanger,
      brightness: Brightness.light,
    );

    final bool useGoogleFont = !_isFlutterTest;
    final String? appFontFamily =
        useGoogleFont ? GoogleFonts.plusJakartaSans().fontFamily : null;
    final baseTextTheme = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
    ).textTheme;

    final TextTheme appTextTheme = useGoogleFont
        ? GoogleFonts.plusJakartaSansTextTheme(baseTextTheme).apply(
            bodyColor: kTextDark,
            displayColor: kTextDark,
          )
        : baseTextTheme.apply(
            bodyColor: kTextDark,
            displayColor: kTextDark,
          );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: kCanvas,
      fontFamily: appFontFamily,
      fontFamilyFallback: const ['.SF Pro Text', 'SF Pro Display', 'Roboto'],
      textTheme: appTextTheme,
      primaryTextTheme: appTextTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: kTextDark,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        titleTextStyle: display(fontSize: 19, fontWeight: FontWeight.w700, color: kTextDark),
      ),
      cardTheme: CardThemeData(
        color: kCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: kBorder, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: kCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: kCard,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        labelStyle: TextStyle(fontFamily: appFontFamily, color: kTextSub, fontSize: 14),
        hintStyle: TextStyle(fontFamily: appFontFamily, color: kTextMuted, fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: kBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: kBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: kPrimaryBlue, width: 1.7),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: kTextDanger),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: kPrimaryBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          textStyle: TextStyle(
            fontFamily: appFontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: kTextDark,
          backgroundColor: kCard,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          side: const BorderSide(color: kBorder, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          textStyle: TextStyle(
            fontFamily: appFontFamily,
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: kPrimaryBlue,
          textStyle: TextStyle(
            fontFamily: appFontFamily,
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: kInkBlack,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

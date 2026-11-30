import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens from the web prototype CSS.
class BL {
  static const Color paper = Color(0xFFF7F3F4);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF1C1014);
  static const Color muted = Color(0xFF75656A);
  static const Color line = Color(0xFFE9DEE0);
  static const Color blood = Color(0xFFC1121F);
  static const Color bloodDeep = Color(0xFF7A0913);
  static const Color bloodTint = Color(0xFFFBE9EA);
  static const Color bloodBorder = Color(0xFFF3CED1);
  static const Color bloodSoftText = Color(0xFFFBD9DC);
  static const Color radar = Color(0xFF1A0C10);
  static const Color ok = Color(0xFF17804F);
  static const Color okTint = Color(0xFFE4F4EC);
  static const Color okBorder = Color(0xFFBFE3D0);
  static const Color warn = Color(0xFFB36B00);
  static const Color warnTint = Color(0xFFFBF0DC);
  static const Color pillBg = Color(0xFFF1E8EA);
  static const double radius = 16;
}

TextStyle _font(
  String family, {
  double? size,
  FontWeight? weight,
  Color? color,
  double? letterSpacing,
  double? height,
}) {
  try {
    return GoogleFonts.getFont(
      family,
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  } catch (_) {
    return TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }
}

/// Bricolage Grotesque, used for headings and blood group badges.
TextStyle displayText({
  double? size,
  FontWeight? weight,
  Color? color,
  double? letterSpacing,
  double? height,
}) =>
    _font('Bricolage Grotesque',
        size: size,
        weight: weight ?? FontWeight.w800,
        color: color ?? BL.ink,
        letterSpacing: letterSpacing,
        height: height);

/// Hanken Grotesk, used for body copy.
TextStyle bodyText({
  double? size,
  FontWeight? weight,
  Color? color,
  double? letterSpacing,
  double? height,
}) =>
    _font('Hanken Grotesk',
        size: size ?? 14,
        weight: weight ?? FontWeight.w500,
        color: color ?? BL.ink,
        letterSpacing: letterSpacing,
        height: height);

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: const ColorScheme.light(
      primary: BL.blood,
      onPrimary: Colors.white,
      secondary: BL.blood,
      onSecondary: Colors.white,
      surface: BL.surface,
      onSurface: BL.ink,
      error: BL.blood,
      outline: BL.line,
    ),
    scaffoldBackgroundColor: BL.paper,
  );
  TextTheme tt = base.textTheme.apply(bodyColor: BL.ink, displayColor: BL.ink);
  try {
    tt = GoogleFonts.getTextTheme('Hanken Grotesk', tt);
  } catch (_) {
    // keep default fonts
  }
  return base.copyWith(
    textTheme: tt,
    dividerColor: BL.line,
    splashFactory: InkRipple.splashFactory,
  );
}

import 'package:flutter/material.dart';

/// Design tokens taken from the EduConnect Stitch project (dark navy + blue).
class C {
  static const bg = Color(0xFF0B1120);
  static const bg2 = Color(0xFF0F172A);
  static const surface = Color(0xFF151E31);
  static const surface2 = Color(0xFF1B263C);
  static const border = Color(0xFF243149);
  static const text = Color(0xFFE8EEF8);
  static const muted = Color(0xFF8B99B3);
  static const dim = Color(0xFF5D6B85);
  static const primary = Color(0xFF1F6FFF);
  static const primary2 = Color(0xFF3B82FF);
  static const green = Color(0xFF22C55E);
  static const red = Color(0xFFEF4444);
  static const amber = Color(0xFFF59E0B);
  static const purple = Color(0xFFA855F7);
  static const teal = Color(0xFF14B8A6);

  static Color soft(Color c) => c.withValues(alpha: .16);
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: C.bg,
    colorScheme: const ColorScheme.dark(
      primary: C.primary,
      secondary: C.primary2,
      surface: C.surface,
      error: C.red,
      onPrimary: Colors.white,
      onSurface: C.text,
    ),
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: C.text, displayColor: C.text),
    appBarTheme: const AppBarTheme(
      backgroundColor: C.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.text),
    ),
    dividerColor: C.border,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface,
      hintStyle: const TextStyle(color: C.dim, fontSize: 14),
      prefixIconColor: C.muted,
      suffixIconColor: C.muted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.primary, width: 1.5)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.red)),
      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.red, width: 1.5)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: C.bg2,
      indicatorColor: C.soft(C.primary),
      surfaceTintColor: Colors.transparent,
      height: 66,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: s.contains(WidgetState.selected) ? C.primary2 : C.dim,
          )),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? C.primary2 : C.dim)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: C.bg2, surfaceTintColor: Colors.transparent, showDragHandle: true),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: C.surface2, contentTextStyle: TextStyle(color: C.text)),
  );
}

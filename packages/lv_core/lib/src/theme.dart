/// Identidad visual de Línea Violeta: violeta principal, blanco
/// secundario y rojo reservado solo para el botón SOS.
library;

import 'package:material_ui/material_ui.dart';

abstract final class LvColors {
  static const violeta = Color(0xFF6A1B9A);
  static const violetaOscuro = Color(0xFF4A148C);
  static const violetaClaro = Color(0xFFF3E8FA);
  static const blanco = Color(0xFFFFFFFF);
  static const texto = Color(0xFF1F1A24);
  static const textoSuave = Color(0xFF5E5566);

  /// Solo para el botón SOS: nunca se usa en otro control.
  static const sos = Color(0xFFC62828);
}

ThemeData lvLightTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: LvColors.violeta,
    primary: LvColors.violeta,
    onPrimary: LvColors.blanco,
    surface: LvColors.blanco,
    onSurface: LvColors.texto,
    error: const Color(0xFFB3261E),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: LvColors.blanco,
    // Texto base de 16 y botones de al menos 48 dp para todas las edades.
    textTheme: Typography.blackMountainView.apply(
      bodyColor: LvColors.texto,
      displayColor: LvColors.texto,
    ).copyWith(
      bodyLarge: const TextStyle(fontSize: 18, height: 1.4),
      bodyMedium: const TextStyle(fontSize: 16, height: 1.4),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: LvColors.violeta,
      foregroundColor: LvColors.blanco,
      centerTitle: true,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: LvColors.violetaClaro,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    ),
  );
}

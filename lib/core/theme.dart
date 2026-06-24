import 'package:flutter/material.dart';

/// Shared color palette and text styles for the volcanic look.
class AppColors {
  AppColors._();

  static const Color lava = Color(0xFFFF6A00);
  static const Color lavaBright = Color(0xFFFFC107);
  static const Color ember = Color(0xFFFF3D00);
  static const Color basalt = Color(0xFF1A1614);
  static const Color basaltLight = Color(0xFF2C2622);
  static const Color stroke = Color(0xFF120E0C);
  static const Color textLight = Color(0xFFFFE7C2);
}

const List<Shadow> kHeavyTextShadow = [
  Shadow(color: Colors.black, blurRadius: 8, offset: Offset(0, 2)),
  Shadow(color: AppColors.ember, blurRadius: 18),
];

TextStyle titleStyle(double size) => TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w900,
      color: AppColors.textLight,
      letterSpacing: 1.5,
      shadows: kHeavyTextShadow,
    );

ThemeData buildTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.basalt,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.lava,
      brightness: Brightness.dark,
    ),
    fontFamily: 'Roboto',
  );
}

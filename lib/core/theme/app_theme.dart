import 'package:flutter/material.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

class AppTheme {
  static const Color brand = Color(0xFF0052D9);
  static const Color brandLight = Color(0xFFE8F0FE);
  static const Color success = Color(0xFF00A870);
  static const Color warning = Color(0xFFED7B2F);
  static const Color error = Color(0xFFE34D59);
  static const Color gray1 = Color(0xFFF3F3F3);
  static const Color gray2 = Color(0xFFEEEEEE);
  static const Color gray3 = Color(0xFFE7E7E7);
  static const Color gray5 = Color(0xFFC5C5C5);
  static const Color gray6 = Color(0xFFA6A6A6);
  static const Color gray7 = Color(0xFF8A8A8A);
  static const Color gray8 = Color(0xFF6B6B6B);
  static const Color gray10 = Color(0xFF333333);
  static const Color bg = Color(0xFFF6F6F6);

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF0052D9), Color(0xFF4B8BF5)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static ThemeData get lightTheme {
    final ThemeData base =
        TDTheme.defaultData().systemThemeDataLight ?? ThemeData.light();
    return base.copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: base.colorScheme.copyWith(
        primary: brand,
        secondary: brand,
        surface: Colors.white,
        error: error,
      ),
      textTheme: base.textTheme.apply(bodyColor: gray10, displayColor: gray10),
      dividerColor: gray3,
      splashColor: brand.withValues(alpha: 0.08),
      highlightColor: brand.withValues(alpha: 0.04),
      cardTheme: const CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: gray10,
        elevation: 0,
        centerTitle: true,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
    );
  }
}

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

class AppColors {
  static const Color bgTop = Color(0xFF17123A);
  static const Color bgBottom = Color(0xFF070614);
  static const Color primary = Color(0xFF7C5CFF);
  static const Color primaryDeep = Color(0xFF5B3DF5);
  static const Color fieldFill = Color(0xFF1B1A2E);
  static const Color fieldBorder = Color(0xFF34344F);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFF9A9AB5);
  static const Color danger = Color(0xFFFF4D6D);
  static const Color accentBlue = Color(0xFF0A84FF);
  static const Color consoleBg = Color(0xFF0E0E14);
  static const Color cardBg = Color(0xFF1C1C22);
  static const Color cardInner = Color(0xFF0F1428);
  static const Color cyanBorder = Color(0xFF3EC5E8);
  static const Color pinkBorder = Color(0xFFF0569E);
  static const Color warning = Color(0xFFFFB300);
}

ThemeData buildAppTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    // 网页端：拉丁字符用 Roboto，中文直接用随包的中文字体回退，避免首次
    // 打开时等远程 Noto 分片下载而出现约 1 秒的缺字/乱码。
    fontFamily: kIsWeb ? 'Roboto' : null,
    fontFamilyFallback: kIsWeb ? const ['Noto Sans CJK SC'] : null,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.primary,
      secondary: AppColors.primaryDeep,
      surface: AppColors.fieldFill,
      error: AppColors.danger,
    ),
    scaffoldBackgroundColor: AppColors.bgBottom,
    splashColor: Colors.white10,
    highlightColor: Colors.white10,
  );

  return base.copyWith(
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.fieldFill,
      hintStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 16),
      labelStyle: const TextStyle(color: AppColors.textSecondary),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.fieldBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.fieldBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.danger),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Color(0xFF262636),
      contentTextStyle: TextStyle(color: Colors.white),
      behavior: SnackBarBehavior.floating,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: AppColors.textPrimary,
      displayColor: AppColors.textPrimary,
    ),
  );
}

BoxDecoration authBackgroundDecoration() => const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF1A1442), Color(0xFF0E0B26), AppColors.bgBottom],
        stops: [0.0, 0.45, 1.0],
      ),
    );

import 'package:flutter/material.dart';

const Color _textPrimary = Color(0xFF16161F);
const Color _textSecondary = Color(0xFF8A8A99);
const Color _border = Color(0xFFECECF2);
const Color _pageBg = Color(0xFFF6F6FA);
const Color _accent = Color(0xFF6C4DF6);
const Color _danger = Color(0xFFD92D20);

/// 代理页整体白底黑字主题。
///
/// App 全局是深色主题（黑底白字），代理页是白底卡片；如果沿用全局主题，
/// 输入框、ChoiceChip、弹窗、底部弹层、SnackBar 等默认组件都会变成黑底白字。
/// 这里给代理页（含其弹出的对话框/底部弹层）统一覆盖为白底黑字。
ThemeData buildAgentLightTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: const ColorScheme.light(
      primary: _accent,
      onPrimary: Colors.white,
      secondary: _accent,
      onSecondary: Colors.white,
      surface: Colors.white,
      onSurface: _textPrimary,
      surfaceContainerHighest: Color(0xFFF1F0F7),
      onSurfaceVariant: _textSecondary,
      error: _danger,
      onError: Colors.white,
      outline: _border,
    ),
    scaffoldBackgroundColor: _pageBg,
    canvasColor: Colors.white,
    cardColor: Colors.white,
    dividerColor: _border,
    splashColor: Color(0x146C4DF6),
    highlightColor: Color(0x0A6C4DF6),
  );
  const inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(10)),
    borderSide: BorderSide(color: _border),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: _textPrimary,
      displayColor: _textPrimary,
    ),
    primaryTextTheme: base.primaryTextTheme.apply(
      bodyColor: _textPrimary,
      displayColor: _textPrimary,
    ),
    iconTheme: const IconThemeData(color: _textPrimary),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: _pageBg,
      hintStyle: const TextStyle(color: _textSecondary, fontSize: 13),
      labelStyle: const TextStyle(color: _textSecondary, fontSize: 13),
      floatingLabelStyle: const TextStyle(color: _accent),
      prefixStyle: const TextStyle(color: _textSecondary),
      suffixStyle: const TextStyle(color: _textSecondary),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: inputBorder,
      enabledBorder: inputBorder,
      disabledBorder: inputBorder,
      focusedBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(10)),
        borderSide: BorderSide(color: _accent, width: 1.4),
      ),
      errorBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(10)),
        borderSide: BorderSide(color: _danger),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: _textPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: TextStyle(color: _textPrimary, fontSize: 13),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      modalBackgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: const Color(0xFFEDE9FF),
      disabledColor: const Color(0xFFF2F2F6),
      checkmarkColor: _accent,
      labelStyle: const TextStyle(color: _textPrimary, fontSize: 12),
      secondaryLabelStyle: const TextStyle(
        color: _textPrimary,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      side: const BorderSide(color: _border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Colors.white,
      contentTextStyle: const TextStyle(color: _textPrimary, fontSize: 13),
      actionTextColor: _accent,
      behavior: SnackBarBehavior.floating,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: _border),
      ),
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      textStyle: TextStyle(color: _textPrimary),
    ),
    listTileTheme: const ListTileThemeData(
      textColor: _textPrimary,
      iconColor: _textSecondary,
    ),
    dividerTheme: const DividerThemeData(color: _border, thickness: 1),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: _accent,
      selectionColor: Color(0x336C4DF6),
      selectionHandleColor: _accent,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: _accent),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: _accent,
      foregroundColor: Colors.white,
    ),
  );
}

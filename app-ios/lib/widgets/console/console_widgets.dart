import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';

class ConsoleCard extends StatelessWidget {
  const ConsoleCard({
    super.key,
    required this.title,
    required this.borderColor,
    required this.children,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final Color borderColor;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
                color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(subtitle!,
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 12)),
            ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class ConsoleInput extends StatelessWidget {
  const ConsoleInput({
    super.key,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.onChanged,
    this.inputFormatters,
    this.maxLines = 1,
    this.minLines,
    this.suffix,
    this.readOnly = false,
    this.onTap,
    this.label,
    this.textAlign,
  });

  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? inputFormatters;
  final int maxLines;
  final int? minLines;
  final Widget? suffix;
  final bool readOnly;
  final VoidCallback? onTap;

  /// 输入框内左侧的固定前缀文字（如「昵称」）。
  final String? label;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      onChanged: onChanged,
      inputFormatters: inputFormatters,
      maxLines: maxLines,
      minLines: minLines,
      readOnly: readOnly,
      onTap: onTap,
      textAlign: textAlign ?? TextAlign.start,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle:
            const TextStyle(color: Color(0xFF7C82A8), fontSize: 14),
        prefixText: label == null ? null : '$label  ',
        prefixStyle: const TextStyle(
          color: Color(0xFF9AA0C0),
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        filled: true,
        fillColor: AppColors.cardInner,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        suffixIcon: suffix,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFF2A3768)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFF2A3768)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.accentBlue, width: 1.4),
        ),
      ),
    );
  }
}

class ConsoleSelectButton extends StatelessWidget {
  const ConsoleSelectButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.activeColor = AppColors.accentBlue,
    this.inactiveColor = const Color(0xFF2B2F4A),
    this.height = 44,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Color activeColor;
  final Color inactiveColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ConsoleActionButton(
      label: label,
      onTap: onTap,
      height: height,
      background: selected ? activeColor : inactiveColor,
      foreground: selected ? Colors.white : const Color(0xFFD0D4EA),
      borderColor: selected ? activeColor : const Color(0xFF3C4260),
      bold: selected,
    );
  }
}

class ConsoleActionButton extends StatelessWidget {
  const ConsoleActionButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.background = AppColors.accentBlue,
    this.foreground = Colors.white,
    this.borderColor,
    this.height = 44,
    this.bold = true,
  });

  final String label;
  final VoidCallback? onTap;
  final Widget? icon;
  final Color background;
  final Color foreground;
  final Color? borderColor;
  final double height;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: height,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor ?? background, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[icon!, const SizedBox(width: 6)],
            Flexible(
              // 大字体下按钮文字按需缩小，避免被截成「从服务器…」。
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 14,
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ConsoleChip extends StatelessWidget {
  const ConsoleChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8, bottom: 8),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.accentBlue : const Color(0xFF22243A),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? AppColors.accentBlue : const Color(0xFF3C4260),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : const Color(0xFFC9CDE6),
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class ConsoleInlineLabel extends StatelessWidget {
  const ConsoleInlineLabel(this.text, {super.key, this.width = 64});

  final String text;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Text(text,
          style: const TextStyle(color: Color(0xFF9AA0C0), fontSize: 14)),
    );
  }
}

void showConsoleSnack(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
}

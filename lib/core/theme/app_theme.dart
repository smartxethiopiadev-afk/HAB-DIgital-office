import 'package:flutter/material.dart';
import '../constants/vscode_colors.dart';

class AppTheme {
  AppTheme._();

  static ThemeData get vsCodeDark {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: VsCodeColors.editorBg,
      primaryColor: VsCodeColors.accentBlue,
      colorScheme: const ColorScheme.dark(
        primary: VsCodeColors.accentBlue,
        secondary: VsCodeColors.successGreen,
        surface: VsCodeColors.sidebarBg,
        error: VsCodeColors.errorRed,
        onPrimary: VsCodeColors.textBright,
        onSurface: VsCodeColors.textPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: VsCodeColors.titleBarBg,
        foregroundColor: VsCodeColors.textPrimary,
        elevation: 0,
        titleTextStyle: TextStyle(
          color: VsCodeColors.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: VsCodeColors.border,
        thickness: 1,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: VsCodeColors.sidebarBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: VsCodeColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: VsCodeColors.inputBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: VsCodeColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: VsCodeColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: VsCodeColors.accentBlue, width: 1.5),
        ),
        hintStyle: const TextStyle(color: VsCodeColors.textSecondary, fontSize: 13),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: VsCodeColors.accentBlue,
          foregroundColor: VsCodeColors.textBright,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white24),
        thickness: WidgetStateProperty.all(6),
        radius: const Radius.circular(3),
      ),
    );
  }
}
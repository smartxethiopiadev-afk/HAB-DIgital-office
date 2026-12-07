import 'package:flutter/material.dart';
import 'package:flutter_highlight/themes/vs2015.dart';
import '../constants/vscode_colors.dart';

class SyntaxTheme {
  SyntaxTheme._();

  static Map<String, TextStyle> get vsCodeEditorTheme {
    final theme = Map<String, TextStyle>.from(vs2015Theme);
    theme['root'] = const TextStyle(
      backgroundColor: VsCodeColors.editorBg,
      color: VsCodeColors.textPrimary,
    );
    return theme;
  }
}
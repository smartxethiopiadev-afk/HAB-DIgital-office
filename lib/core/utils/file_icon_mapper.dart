import 'package:flutter/material.dart';

class FileIconInfo {
  final IconData icon;
  final Color color;
  const FileIconInfo(this.icon, this.color);
}

class FileIconMapper {
  FileIconMapper._();

  static FileIconInfo forFile(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.dart')) {
      return const FileIconInfo(Icons.code_rounded, Color(0xFF40C4FF));
    } else if (lower.endsWith('.yaml') || lower.endsWith('.yml')) {
      return const FileIconInfo(Icons.settings_suggest_outlined, Color(0xFFCB4B16));
    } else if (lower.endsWith('.json')) {
      return const FileIconInfo(Icons.data_object_rounded, Color(0xFFFBC02D));
    } else if (lower.endsWith('.md')) {
      return const FileIconInfo(Icons.description_outlined, Color(0xFF64B5F6));
    } else if (lower.endsWith('.xml') || lower.endsWith('.html')) {
      return const FileIconInfo(Icons.html_rounded, Color(0xFFE57373));
    } else if (lower.endsWith('.png') || lower.endsWith('.jpg')) {
      return const FileIconInfo(Icons.image_outlined, Color(0xFFBA68C8));
    } else if (lower.endsWith('.gitignore') || lower.contains('gradle')) {
      return const FileIconInfo(Icons.build_circle_outlined, Color(0xFF81C784));
    }
    return const FileIconInfo(Icons.insert_drive_file_outlined, Color(0xFF9D9D9D));
  }
}
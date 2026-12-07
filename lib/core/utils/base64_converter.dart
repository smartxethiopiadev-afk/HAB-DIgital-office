import 'dart:convert';

class Base64Converter {
  Base64Converter._();

  static String decode(String rawBase64) {
    final sanitized = rawBase64.replaceAll(RegExp(r'\s+'), '');
    return utf8.decode(base64Decode(sanitized));
  }

  static String encode(String plainText) {
    return base64Encode(utf8.encode(plainText));
  }
}
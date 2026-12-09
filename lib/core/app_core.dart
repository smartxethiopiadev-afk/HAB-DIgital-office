import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

// ============================================================================
// 1. COLORS & THEME (VS Code Dark+ Pro Palette)
// ============================================================================

class VsCodeColors {
  VsCodeColors._();

  static const Color canvasBg = Color(0xFF0F1115);
  static const Color editorBg = Color(0xFF1E1E1E);
  static const Color sidebarBg = Color(0xFF252526);
  static const Color cardBg = Color(0xFF1C1F26);
  static const Color titleBarBg = Color(0xFF323233);
  static const Color inputBg = Color(0xFF2B2F3A);
  static const Color border = Color(0xFF363B47);

  static const Color accentBlue = Color(0xFF007ACC);
  static const Color accentCyan = Color(0xFF38BDF8);
  static const Color successGreen = Color(0xFF4EC9B0);
  static const Color warningYellow = Color(0xFFE5C07B);
  static const Color errorRed = Color(0xFFF14C4C);

  static const Color textBright = Color(0xFFFFFFFF);
  static const Color textPrimary = Color(0xFFD4D4D4);
  static const Color textSecondary = Color(0xFF94A3B8);
}

class AppTheme {
  AppTheme._();

  static ThemeData get dark {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: VsCodeColors.canvasBg,
      primaryColor: VsCodeColors.accentBlue,
      colorScheme: const ColorScheme.dark(
        primary: VsCodeColors.accentBlue,
        secondary: VsCodeColors.successGreen,
        surface: VsCodeColors.cardBg,
        error: VsCodeColors.errorRed,
        onPrimary: VsCodeColors.textBright,
        onSurface: VsCodeColors.textPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: VsCodeColors.titleBarBg,
        foregroundColor: VsCodeColors.textBright,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: VsCodeColors.inputBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: VsCodeColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: VsCodeColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: VsCodeColors.accentBlue, width: 1.6),
        ),
        labelStyle: const TextStyle(color: VsCodeColors.textSecondary, fontSize: 13),
        hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: VsCodeColors.accentBlue,
          foregroundColor: VsCodeColors.textBright,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: VsCodeColors.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: VsCodeColors.border),
        ),
      ),
    );
  }
}

// ============================================================================
// 2. SECURITY & STORAGE (PIN Hashing, AES Token Encryption & Vault)
// ============================================================================

class StorageKeys {
  StorageKeys._();
  static const String pinHash = 'vo_v2_pin_hash';
  static const String encryptedToken = 'vo_v2_encrypted_token';
  static const String selectedOwner = 'vo_v2_owner';
  static const String selectedRepo = 'vo_v2_repo';
  static const String selectedBranch = 'vo_v2_branch';
}

class PinHasher {
  PinHasher._();
  static const String _salt = 'virtual_office_v2_pin_salt';

  static String hashPin(String pin) {
    return sha256.convert(utf8.encode('$pin:$_salt')).toString();
  }

  static bool verifyPin(String inputPin, String storedHash) {
    return hashPin(inputPin) == storedHash;
  }
}

class TokenCipher {
  TokenCipher._();
  static const String _salt = 'virtual_office_v2_aes_salt';

  static enc.Key _deriveKey(String pin) {
    final digest = sha256.convert(utf8.encode('$pin:$_salt'));
    return enc.Key(Uint8List.fromList(digest.bytes));
  }

  static String encryptToken(String plainToken, String pin) {
    final iv = enc.IV.fromSecureRandom(16);
    final encrypter = enc.Encrypter(enc.AES(_deriveKey(pin)));
    final encrypted = encrypter.encrypt(plainToken, iv: iv);
    return '${iv.base64}:${encrypted.base64}';
  }

  static String decryptToken(String cipherText, String pin) {
    final parts = cipherText.split(':');
    if (parts.length != 2) throw const FormatException('Invalid token cipher');
    final iv = enc.IV.fromBase64(parts[0]);
    final encrypter = enc.Encrypter(enc.AES(_deriveKey(pin)));
    return encrypter.decrypt64(parts[1], iv: iv);
  }
}

class SecureVault {
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<bool> hasAuthSetup() async {
    final hash = await _storage.read(key: StorageKeys.pinHash);
    final token = await _storage.read(key: StorageKeys.encryptedToken);
    return hash != null && token != null;
  }

  Future<void> saveAuth({
    required String pinHash,
    required String encryptedToken,
  }) async {
    await _storage.write(key: StorageKeys.pinHash, value: pinHash);
    await _storage.write(key: StorageKeys.encryptedToken, value: encryptedToken);
  }

  Future<String?> getPinHash() => _storage.read(key: StorageKeys.pinHash);
  Future<String?> getEncryptedToken() =>
      _storage.read(key: StorageKeys.encryptedToken);

  Future<void> saveSelectedRepo({
    required String owner,
    required String repo,
    required String branch,
  }) async {
    await _storage.write(key: StorageKeys.selectedOwner, value: owner);
    await _storage.write(key: StorageKeys.selectedRepo, value: repo);
    await _storage.write(key: StorageKeys.selectedBranch, value: branch);
  }

  Future<Map<String, String>?> getSelectedRepo() async {
    final owner = await _storage.read(key: StorageKeys.selectedOwner);
    final repo = await _storage.read(key: StorageKeys.selectedRepo);
    final branch = await _storage.read(key: StorageKeys.selectedBranch);
    if (owner == null || repo == null || branch == null) return null;
    return {'owner': owner, 'repo': repo, 'branch': branch};
  }

  Future<void> clearAll() => _storage.deleteAll();
}

// ============================================================================
// 3. NETWORK (GitHub HTTP Client & Responsive Helper)
// ============================================================================

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  const ApiException(this.message, {this.statusCode});

  @override
  String toString() =>
      statusCode != null ? 'Error $statusCode: $message' : message;
}

class GithubHttpClient {
  final String token;
  final http.Client _client;

  GithubHttpClient({required this.token, http.Client? client})
      : _client = client ?? http.Client();

  Map<String, String> get _headers => {
        'Authorization': 'Bearer $token',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
        'Content-Type': 'application/json',
      };

  Future<dynamic> get(String url) async {
    final res = await _client.get(Uri.parse(url), headers: _headers);
    return _handle(res);
  }

  Future<dynamic> post(String url, Map<String, dynamic> body) async {
    final res = await _client.post(
      Uri.parse(url),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _handle(res);
  }

  Future<dynamic> put(String url, Map<String, dynamic> body) async {
    final res = await _client.put(
      Uri.parse(url),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _handle(res);
  }

  dynamic _handle(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (res.body.isEmpty) return null;
      return jsonDecode(res.body);
    }
    String msg = 'Request failed';
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['message'] != null) {
        msg = decoded['message'].toString();
      }
    } catch (_) {}
    throw ApiException(msg, statusCode: res.statusCode);
  }
}

class ResponsiveHelper {
  ResponsiveHelper._();
  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= 820;
}
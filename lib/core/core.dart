import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/material.dart';
import 'package:flutter_highlight/themes/vs2015.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

// ============================================================================
// 1. CONSTANTS (የ VS Code ቀለሞች፣ ጽሁፎች፣ Storage ቁልፎች እና API Endpoints)
// ============================================================================

class VsCodeColors {
  VsCodeColors._();

  static const Color editorBg = Color(0xFF1E1E1E);
  static const Color sidebarBg = Color(0xFF252526);
  static const Color activityBarBg = Color(0xFF333333);
  static const Color tabActiveBg = Color(0xFF1E1E1E);
  static const Color tabInactiveBg = Color(0xFF2D2D2D);
  static const Color titleBarBg = Color(0xFF323233);
  static const Color inputBg = Color(0xFF3C3C3C);
  static const Color border = Color(0xFF3E3E42);
  static const Color hoverBg = Color(0xFF2A2D2E);
  static const Color selectionBg = Color(0xFF094771);

  static const Color accentBlue = Color(0xFF007ACC);
  static const Color statusBarBlue = Color(0xFF007ACC);
  static const Color textPrimary = Color(0xFFD4D4D4);
  static const Color textSecondary = Color(0xFF9D9D9D);
  static const Color textBright = Color(0xFFFFFFFF);

  static const Color successGreen = Color(0xFF4EC9B0);
  static const Color errorRed = Color(0xFFF14C4C);
  static const Color warningYellow = Color(0xFFCCA700);
  static const Color modifiedOrange = Color(0xFFE2C08D);
}

class AppStrings {
  AppStrings._();

  static const String appName = 'Virtual Office';
  static const String defaultBranch = 'main';
  static const String buildWorkflowFile = '02_build_release.yml';

  static const String unlockTitle = 'Virtual Office ተቆልፏል';
  static const String enterPinPrompt = 'ለመግባት ባለ 4 አሃዝ PIN ያስገቡ';
  static const String wrongPinError = 'የተሳሳተ PIN! እባክዎ እንደገና ይሞክሩ';
  static const String setupTitle = 'የመጀመሪያ ቅንብር (Setup)';
}

class StorageKeys {
  StorageKeys._();

  static const String pinHash = 'vo_pin_hash';
  static const String encryptedToken = 'vo_encrypted_token';
  static const String repoOwner = 'vo_repo_owner';
  static const String repoName = 'vo_repo_name';
  static const String repoBranch = 'vo_repo_branch';
}

class GithubEndpoints {
  GithubEndpoints._();

  static const String baseUrl = 'https://api.github.com';

  static String repoTree(String owner, String repo, String branch) =>
      '$baseUrl/repos/$owner/$repo/git/trees/$branch?recursive=1';

  static String fileContent(String owner, String repo, String path, {String? branch}) {
    final cleanPath = path.startsWith('/') ? path.substring(1) : path;
    final ref = branch != null ? '?ref=$branch' : '';
    return '$baseUrl/repos/$owner/$repo/contents/$cleanPath$ref';
  }

  static String workflowRuns(String owner, String repo) =>
      '$baseUrl/repos/$owner/$repo/actions/runs?per_page=10';

  static String dispatchWorkflow(String owner, String repo, String workflowFile) =>
      '$baseUrl/repos/$owner/$repo/actions/workflows/$workflowFile/dispatches';

  static String releases(String owner, String repo) =>
      '$baseUrl/repos/$owner/$repo/releases?per_page=5';
}

// ============================================================================
// 2. THEME (የ VS Code Dark+ ዲዛይን እና Syntax ቀለሞች)
// ============================================================================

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
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: VsCodeColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: VsCodeColors.inputBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: VsCodeColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: VsCodeColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: VsCodeColors.accentBlue, width: 1.5),
        ),
        hintStyle: const TextStyle(color: VsCodeColors.textSecondary, fontSize: 13),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: VsCodeColors.accentBlue,
          foregroundColor: VsCodeColors.textBright,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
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

// ============================================================================
// 3. SECURITY (PIN Hashing, AES Token Encryption & Secure Storage)
// ============================================================================

class PinHasher {
  PinHasher._();

  static const String _salt = 'virtual_office_pin_salt_v1';

  static String hashPin(String pin) {
    final bytes = utf8.encode('$pin:$_salt');
    return sha256.convert(bytes).toString();
  }

  static bool verifyPin(String inputPin, String storedHash) {
    return hashPin(inputPin) == storedHash;
  }
}

class TokenCipher {
  TokenCipher._();

  static const String _keySalt = 'virtual_office_aes_key_v1';

  static enc.Key _deriveKey(String pin) {
    final digest = sha256.convert(utf8.encode('$pin:$_keySalt'));
    return enc.Key(Uint8List.fromList(digest.bytes));
  }

  static String encryptToken(String plainToken, String pin) {
    final key = _deriveKey(pin);
    final iv = enc.IV.fromSecureRandom(16);
    final encrypter = enc.Encrypter(enc.AES(key));
    final encrypted = encrypter.encrypt(plainToken, iv: iv);
    return '${iv.base64}:${encrypted.base64}';
  }

  static String decryptToken(String cipherText, String pin) {
    final parts = cipherText.split(':');
    if (parts.length != 2) {
      throw const FormatException('Invalid encrypted token format');
    }
    final iv = enc.IV.fromBase64(parts[0]);
    final key = _deriveKey(pin);
    final encrypter = enc.Encrypter(enc.AES(key));
    return encrypter.decrypt64(parts[1], iv: iv);
  }
}

class SecureVault {
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<bool> isConfigured() async {
    final hash = await _storage.read(key: StorageKeys.pinHash);
    final token = await _storage.read(key: StorageKeys.encryptedToken);
    return hash != null && token != null;
  }

  Future<void> saveAuthData({
    required String pinHash,
    required String encryptedToken,
  }) async {
    await _storage.write(key: StorageKeys.pinHash, value: pinHash);
    await _storage.write(key: StorageKeys.encryptedToken, value: encryptedToken);
  }

  Future<String?> getPinHash() => _storage.read(key: StorageKeys.pinHash);

  Future<String?> getEncryptedToken() =>
      _storage.read(key: StorageKeys.encryptedToken);

  Future<void> saveRepoConfig({
    required String owner,
    required String repo,
    required String branch,
  }) async {
    await _storage.write(key: StorageKeys.repoOwner, value: owner.trim());
    await _storage.write(key: StorageKeys.repoName, value: repo.trim());
    await _storage.write(key: StorageKeys.repoBranch, value: branch.trim());
  }

  Future<Map<String, String?>> getRepoConfig() async {
    return {
      'owner': await _storage.read(key: StorageKeys.repoOwner),
      'repo': await _storage.read(key: StorageKeys.repoName),
      'branch': await _storage.read(key: StorageKeys.repoBranch),
    };
  }

  Future<void> clearAll() => _storage.deleteAll();
}

// ============================================================================
// 4. NETWORK (GitHub HTTP Client & Exceptions)
// ============================================================================

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => statusCode != null ? '[$statusCode] $message' : message;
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
    final response = await _client.get(Uri.parse(url), headers: _headers);
    return _handleResponse(response);
  }

  Future<dynamic> put(String url, Map<String, dynamic> body) async {
    final response = await _client.put(
      Uri.parse(url),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _handleResponse(response);
  }

  Future<void> post(String url, Map<String, dynamic> body) async {
    final response = await _client.post(
      Uri.parse(url),
      headers: _headers,
      body: jsonEncode(body),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _throwError(response);
    }
  }

  dynamic _handleResponse(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isEmpty) return null;
      return jsonDecode(response.body);
    }
    _throwError(response);
  }

  Never _throwError(http.Response response) {
    String msg = 'GitHub API ስህተት ተፈጥሯል';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['message'] != null) {
        msg = decoded['message'].toString();
      }
    } catch (_) {}
    throw ApiException(msg, statusCode: response.statusCode);
  }
}

// ============================================================================
// 5. UTILS (Responsive, File Icons, Base64)
// ============================================================================

class ResponsiveHelper {
  ResponsiveHelper._();

  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= 800;

  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < 800;
}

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

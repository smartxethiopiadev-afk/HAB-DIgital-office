import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;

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
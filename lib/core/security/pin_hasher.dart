import 'dart:convert';
import 'package:crypto/crypto.dart';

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
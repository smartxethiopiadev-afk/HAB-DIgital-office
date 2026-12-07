import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../constants/storage_keys.dart';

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
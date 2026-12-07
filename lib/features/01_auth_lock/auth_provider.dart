import 'package:flutter/material.dart';
import '../../core/core.dart';
import '../../data/data.dart';

class AuthProvider extends ChangeNotifier {
  final SecureVault _vault = SecureVault();

  bool _isLoading = true;
  bool _isConfigured = false;
  bool _isUnlocked = false;
  String? _errorMessage;
  OfficeRepository? _repository;

  bool get isLoading => _isLoading;
  bool get isConfigured => _isConfigured;
  bool get isUnlocked => _isUnlocked;
  String? get errorMessage => _errorMessage;
  OfficeRepository? get repository => _repository;

  Future<void> init() async {
    _isLoading = true;
    notifyListeners();

    try {
      _isConfigured = await _vault.isConfigured();
    } catch (_) {
      _isConfigured = false;
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> unlockWithPin(String pin) async {
    _errorMessage = null;
    notifyListeners();

    try {
      final storedHash = await _vault.getPinHash();
      final encryptedToken = await _vault.getEncryptedToken();
      final repoConfig = await _vault.getRepoConfig();

      if (storedHash == null || encryptedToken == null) {
        _isConfigured = false;
        notifyListeners();
        return false;
      }

      if (!PinHasher.verifyPin(pin, storedHash)) {
        _errorMessage = AppStrings.wrongPinError;
        notifyListeners();
        return false;
      }

      final plainToken = TokenCipher.decryptToken(encryptedToken, pin);
      final config = RepoConfigModel(
        owner: repoConfig['owner'] ?? '',
        repo: repoConfig['repo'] ?? '',
        branch: repoConfig['branch'] ?? AppStrings.defaultBranch,
      );

      _repository = OfficeRepository(token: plainToken, config: config);
      _isUnlocked = true;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'መክፈት አልተቻለም: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> completeSetup({
    required String owner,
    required String repo,
    required String branch,
    required String token,
    required String pin,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final pinHash = PinHasher.hashPin(pin);
      final encryptedToken = TokenCipher.encryptToken(token.trim(), pin);

      await _vault.saveAuthData(
        pinHash: pinHash,
        encryptedToken: encryptedToken,
      );
      await _vault.saveRepoConfig(
        owner: owner,
        repo: repo,
        branch: branch.isEmpty ? AppStrings.defaultBranch : branch,
      );

      final config = RepoConfigModel(
        owner: owner.trim(),
        repo: repo.trim(),
        branch: branch.trim().isEmpty ? AppStrings.defaultBranch : branch.trim(),
      );

      _repository = OfficeRepository(token: token.trim(), config: config);
      _isConfigured = true;
      _isUnlocked = true;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'ቅንብሩን ማስቀመጥ አልተቻለም: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  void lockApp() {
    _isUnlocked = false;
    _repository = null;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> resetAll() async {
    await _vault.clearAll();
    _repository = null;
    _isConfigured = false;
    _isUnlocked = false;
    _errorMessage = null;
    notifyListeners();
  }

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }
}

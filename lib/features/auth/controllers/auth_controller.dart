// Created with Virtual Office
import 'package:flutter/foundation.dart';
import '../../../core/app_core.dart';
import '../models/github_repo_model.dart';

enum AuthFlowState {
  loading,
  needsSetup,
  locked,
  pickRepo,
  authenticated,
}

class AuthController extends ChangeNotifier {
  final SecureVault _vault = SecureVault();

  AuthFlowState _state = AuthFlowState.loading;
  String? _token;
  GithubUserModel? _user;
  List<GithubRepoModel> _repositories = [];
  Map<String, String>? _activeRepo;
  bool _isBusy = false;
  String? _error;

  AuthFlowState get state => _state;
  String? get token => _token;
  GithubUserModel? get user => _user;
  List<GithubRepoModel> get repositories => _repositories;
  Map<String, String>? get activeRepo => _activeRepo;
  bool get isBusy => _isBusy;
  String? get error => _error;

  Future<void> initialize() async {
    _state = AuthFlowState.loading;
    notifyListeners();

    final configured = await _vault.hasAuthSetup();
    _state = configured ? AuthFlowState.locked : AuthFlowState.needsSetup;
    notifyListeners();
  }

  /// Step 1: Verify GitHub Token live, encrypt with PIN, and load Repositories
  Future<bool> setupTokenAndPin({
    required String rawToken,
    required String pin,
  }) async {
    _isBusy = true;
    _error = null;
    notifyListeners();

    try {
      final cleanToken = rawToken.trim();
      final client = GithubHttpClient(token: cleanToken);

      // Verify token by fetching user profile
      final userJson =
          await client.get('https://api.github.com/user') as Map<String, dynamic>;
      _user = GithubUserModel.fromJson(userJson);

      // Save encrypted token & PIN hash
      await _vault.saveAuth(
        pinHash: PinHasher.hashPin(pin),
        encryptedToken: TokenCipher.encryptToken(cleanToken, pin),
      );
      _token = cleanToken;

      await loadRepositories();
      _state = AuthFlowState.pickRepo;
      return true;
    } catch (e) {
      _error = 'Invalid Token or Network Error: $e';
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  /// Unlock with 4-digit PIN
  Future<bool> unlockWithPin(String pin) async {
    _isBusy = true;
    _error = null;
    notifyListeners();

    try {
      final storedHash = await _vault.getPinHash();
      final encryptedToken = await _vault.getEncryptedToken();
      if (storedHash == null || encryptedToken == null) {
        _state = AuthFlowState.needsSetup;
        return false;
      }

      if (!PinHasher.verifyPin(pin, storedHash)) {
        _error = 'Incorrect PIN. Please try again.';
        return false;
      }

      _token = TokenCipher.decryptToken(encryptedToken, pin);
      _activeRepo = await _vault.getSelectedRepo();

      if (_activeRepo != null) {
        _state = AuthFlowState.authenticated;
      } else {
        await loadRepositories();
        _state = AuthFlowState.pickRepo;
      }
      return true;
    } catch (e) {
      _error = 'Failed to unlock: $e';
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  /// Fetch all GitHub repositories for the authenticated user
  Future<void> loadRepositories() async {
    if (_token == null) return;
    _isBusy = true;
    _error = null;
    notifyListeners();

    try {
      final client = GithubHttpClient(token: _token!);
      if (_user == null) {
        final u = await client.get('https://api.github.com/user')
            as Map<String, dynamic>;
        _user = GithubUserModel.fromJson(u);
      }

      final data = await client.get(
        'https://api.github.com/user/repos?sort=updated&per_page=100&affiliation=owner,collaborator',
      ) as List<dynamic>;

      _repositories = data
          .map((e) => GithubRepoModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _error = 'Could not load repositories: $e';
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  /// Create a brand new repository directly on GitHub
  Future<GithubRepoModel?> createRepository({
    required String name,
    required String description,
    required bool isPrivate,
  }) async {
    if (_token == null) return null;
    _isBusy = true;
    _error = null;
    notifyListeners();

    try {
      final client = GithubHttpClient(token: _token!);
      final createdJson = await client.post(
        'https://api.github.com/user/repos',
        {
          'name': name.trim().replaceAll(' ', '-'),
          'description': description.trim(),
          'private': isPrivate,
          'auto_init': true,
        },
      ) as Map<String, dynamic>;

      final newRepo = GithubRepoModel.fromJson(createdJson);
      _repositories.insert(0, newRepo);
      return newRepo;
    } catch (e) {
      _error = 'Could not create repository: $e';
      return null;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  /// Select a repository and enter the Workspace
  Future<void> selectRepository(GithubRepoModel repo) async {
    await _vault.saveSelectedRepo(
      owner: repo.ownerLogin,
      repo: repo.name,
      branch: repo.defaultBranch,
    );
    _activeRepo = {
      'owner': repo.ownerLogin,
      'repo': repo.name,
      'branch': repo.defaultBranch,
    };
    _state = AuthFlowState.authenticated;
    notifyListeners();
  }

  Future<void> openRepoSwitcher() async {
    _state = AuthFlowState.pickRepo;
    notifyListeners();
    if (_repositories.isEmpty) {
      await loadRepositories();
    }
  }

  void lockApp() {
    _token = null;
    _error = null;
    _state = AuthFlowState.locked;
    notifyListeners();
  }

  Future<void> resetAll() async {
    await _vault.clearAll();
    _token = null;
    _user = null;
    _repositories = [];
    _activeRepo = null;
    _error = null;
    _state = AuthFlowState.needsSetup;
    notifyListeners();
  }
}
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/core.dart';
import '../data/data.dart';

// ============================================================================
// 1. AUTH PROVIDER (የደህንነት እና የመግቢያ ሁኔታ ተቆጣጣሪ)
// ============================================================================

enum AuthStatus { loading, needsSetup, locked, unlocked }

class AuthProvider extends ChangeNotifier {
  final SecureVault _vault = SecureVault();

  AuthStatus _status = AuthStatus.loading;
  OfficeRepository? _repository;
  String? _errorMessage;
  bool _isBusy = false;

  AuthStatus get status => _status;
  OfficeRepository? get repository => _repository;
  String? get errorMessage => _errorMessage;
  bool get isBusy => _isBusy;

  Future<void> initialize() async {
    _status = AuthStatus.loading;
    notifyListeners();

    final configured = await _vault.isConfigured();
    _status = configured ? AuthStatus.locked : AuthStatus.needsSetup;
    notifyListeners();
  }

  Future<bool> completeSetup({
    required String token,
    required String owner,
    required String repo,
    required String branch,
    required String pin,
  }) async {
    _isBusy = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final cleanToken = token.trim();
      final cleanPin = pin.trim();
      final cleanBranch =
          branch.trim().isEmpty ? AppStrings.defaultBranch : branch.trim();

      final pinHash = PinHasher.hashPin(cleanPin);
      final encryptedToken = TokenCipher.encryptToken(cleanToken, cleanPin);

      await _vault.saveAuthData(
        pinHash: pinHash,
        encryptedToken: encryptedToken,
      );
      await _vault.saveRepoConfig(
        owner: owner,
        repo: repo,
        branch: cleanBranch,
      );

      final config = RepoConfigModel(
        owner: owner.trim(),
        repo: repo.trim(),
        branch: cleanBranch,
      );
      _repository = OfficeRepository(token: cleanToken, config: config);
      _status = AuthStatus.unlocked;
      _isBusy = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'ቅንብሩን ማስቀመጥ አልተቻለም: $e';
      _isBusy = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> unlockWithPin(String pin) async {
    _isBusy = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final storedHash = await _vault.getPinHash();
      final encryptedToken = await _vault.getEncryptedToken();
      final repoMap = await _vault.getRepoConfig();

      if (storedHash == null || encryptedToken == null) {
        _status = AuthStatus.needsSetup;
        _isBusy = false;
        notifyListeners();
        return false;
      }

      if (!PinHasher.verifyPin(pin, storedHash)) {
        _errorMessage = AppStrings.wrongPinError;
        _isBusy = false;
        notifyListeners();
        return false;
      }

      final plainToken = TokenCipher.decryptToken(encryptedToken, pin);
      final config = RepoConfigModel(
        owner: repoMap['owner'] ?? '',
        repo: repoMap['repo'] ?? '',
        branch: repoMap['branch'] ?? AppStrings.defaultBranch,
      );

      _repository = OfficeRepository(token: plainToken, config: config);
      _status = AuthStatus.unlocked;
      _isBusy = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'መክፈት አልተቻለም: $e';
      _isBusy = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> updateRepoSettings({
    required String owner,
    required String repo,
    required String branch,
  }) async {
    await _vault.saveRepoConfig(owner: owner, repo: repo, branch: branch);
    final currentRepo = _repository;
    if (currentRepo != null) {
      // Token-ን ከነበረው Repository ውስጥ ለማግኘት PIN Lock ወይም Reload እናደርጋለን
      _status = AuthStatus.locked;
      _repository = null;
      notifyListeners();
    }
  }

  void lockApp() {
    _repository = null;
    _errorMessage = null;
    _status = AuthStatus.locked;
    notifyListeners();
  }

  Future<void> resetAllData() async {
    await _vault.clearAll();
    _repository = null;
    _errorMessage = null;
    _status = AuthStatus.needsSetup;
    notifyListeners();
  }
}

// ============================================================================
// 2. AMBIENT BACKGROUND (ለሁለቱም ገጾች የሚያምር የ VS Code Glow ጀርባ)
// ============================================================================

class _CyberOfficeBackground extends StatelessWidget {
  final Widget child;
  const _CyberOfficeBackground({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF101216),
            Color(0xFF181A1F),
            Color(0xFF1E1E1E),
          ],
        ),
      ),
      child: Stack(
        children: [
          // የላይኛው ግራ ሰማያዊ Glow
          Positioned(
            top: -90,
            left: -70,
            child: _GlowOrb(
              size: 260,
              color: VsCodeColors.accentBlue.withAlpha(45),
            ),
          ),
          // የታችኛው ቀኝ አረንጓዴ Glow
          Positioned(
            bottom: -110,
            right: -80,
            child: _GlowOrb(
              size: 300,
              color: VsCodeColors.successGreen.withAlpha(32),
            ),
          ),
          // የመሃል ስውር Grid መስመር
          Positioned.fill(
            child: CustomPaint(painter: _SubtleGridPainter()),
          ),
          SafeArea(child: child),
        ],
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final double size;
  final Color color;
  const _GlowOrb({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: color, blurRadius: 110, spreadRadius: 45),
        ],
      ),
    );
  }
}

class _SubtleGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withAlpha(6)
      ..strokeWidth = 1;
    const step = 36.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const _GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(24),
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: VsCodeColors.sidebarBg.withAlpha(195),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: Colors.white.withAlpha(24),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(110),
                blurRadius: 30,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _BrandBadge extends StatelessWidget {
  final IconData icon;
  const _BrandBadge({this.icon = Icons.terminal_rounded});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 68,
      height: 68,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [VsCodeColors.accentBlue, Color(0xFF005A9E)],
        ),
        boxShadow: [
          BoxShadow(
            color: VsCodeColors.accentBlue.withAlpha(95),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
        border: Border.all(color: Colors.white.withAlpha(45), width: 1),
      ),
      child: Icon(icon, size: 34, color: Colors.white),
    );
  }
}

// ============================================================================
// 3. PIN LOCK SCREEN (ባለ 4 አሃዝ የመግቢያ ቁልፍ ገጽ - Mobile & Desktop)
// ============================================================================

class PinLockScreen extends StatefulWidget {
  final AuthProvider authProvider;
  const PinLockScreen({super.key, required this.authProvider});

  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen>
    with SingleTickerProviderStateMixin {
  String _pin = '';
  bool _hasError = false;
  late final AnimationController _shakeController;
  final FocusNode _keyboardFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void dispose() {
    _shakeController.dispose();
    _keyboardFocus.dispose();
    super.dispose();
  }

  void _onDigitTap(String digit) {
    if (widget.authProvider.isBusy || _pin.length >= 4) return;
    HapticFeedback.lightImpact();

    setState(() {
      _hasError = false;
      _pin += digit;
    });

    if (_pin.length == 4) {
      _submitPin();
    }
  }

  void _onBackspace() {
    if (widget.authProvider.isBusy || _pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _hasError = false;
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  Future<void> _submitPin() async {
    final ok = await widget.authProvider.unlockWithPin(_pin);
    if (!ok && mounted) {
      HapticFeedback.heavyImpact();
      setState(() {
        _hasError = true;
        _pin = '';
      });
      _shakeController.forward(from: 0);
    }
  }

  void _handlePhysicalKey(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace) {
      _onBackspace();
      return;
    }
    final char = event.character;
    if (char != null && RegExp(r'^[0-9]$').hasMatch(char)) {
      _onDigitTap(char);
    }
  }

  Future<void> _confirmReset() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ቅንብሩን ማጥፋት ይፈልጋሉ?'),
        content: const Text(
          'PIN ከረሱ የድሮውን Token እና PIN አጥፍተው አዲስ Setup ማድረግ ይችላሉ።',
          style: TextStyle(color: VsCodeColors.textSecondary, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ተመለስ'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: VsCodeColors.errorRed),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('አጥፋና እንደገና ጀምር'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await widget.authProvider.resetAllData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = ResponsiveHelper.isDesktop(context);

    return Scaffold(
      body: KeyboardListener(
        focusNode: _keyboardFocus,
        autofocus: true,
        onKeyEvent: _handlePhysicalKey,
        child: _CyberOfficeBackground(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: isDesktop ? 410 : 390),
                child: _GlassCard(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _BrandBadge(icon: Icons.lock_outline_rounded),
                      const SizedBox(height: 18),
                      const Text(
                        AppStrings.appName,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: VsCodeColors.textBright,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _hasError
                            ? (widget.authProvider.errorMessage ??
                                AppStrings.wrongPinError)
                            : AppStrings.enterPinPrompt,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: _hasError
                              ? VsCodeColors.errorRed
                              : VsCodeColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 28),

                      // Animated Shake + Glowing PIN Dots
                      AnimatedBuilder(
                        animation: _shakeController,
                        builder: (context, child) {
                          final offset = math.sin(
                                _shakeController.value * math.pi * 5,
                              ) *
                              12 *
                              (1 - _shakeController.value);
                          return Transform.translate(
                            offset: Offset(offset, 0),
                            child: child,
                          );
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(4, (index) {
                            final filled = index < _pin.length;
                            final dotColor = _hasError
                                ? VsCodeColors.errorRed
                                : filled
                                    ? VsCodeColors.accentBlue
                                    : Colors.white24;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutBack,
                              margin: const EdgeInsets.symmetric(horizontal: 10),
                              width: filled ? 20 : 16,
                              height: filled ? 20 : 16,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: filled ? dotColor : Colors.transparent,
                                border: Border.all(color: dotColor, width: 2),
                                boxShadow: filled
                                    ? [
                                        BoxShadow(
                                          color: dotColor.withAlpha(140),
                                          blurRadius: 12,
                                          spreadRadius: 2,
                                        ),
                                      ]
                                    : null,
                              ),
                            );
                          }),
                        ),
                      ),

                      const SizedBox(height: 30),

                      if (widget.authProvider.isBusy)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 84),
                          child: CircularProgressIndicator(
                            color: VsCodeColors.accentBlue,
                          ),
                        )
                      else
                        _SleekPinKeypad(
                          onDigit: _onDigitTap,
                          onBackspace: _onBackspace,
                          onReset: _confirmReset,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SleekPinKeypad extends StatelessWidget {
  final void Function(String) onDigit;
  final VoidCallback onBackspace;
  final VoidCallback onReset;

  const _SleekPinKeypad({
    required this.onDigit,
    required this.onBackspace,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    final rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
    ];

    return Column(
      children: [
        ...rows.map(
          (row) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: row
                  .map((d) => _PinKeyButton(label: d, onTap: () => onDigit(d)))
                  .toList(),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _PinActionButton(
              icon: Icons.restart_alt_rounded,
              tooltip: 'PIN ረሳሁ / Reset',
              onTap: onReset,
            ),
            _PinKeyButton(label: '0', onTap: () => onDigit('0')),
            _PinActionButton(
              icon: Icons.backspace_outlined,
              tooltip: 'አጥፋ',
              onTap: onBackspace,
            ),
          ],
        ),
      ],
    );
  }
}

class _PinKeyButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _PinKeyButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withAlpha(12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Colors.white.withAlpha(22)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        splashColor: VsCodeColors.accentBlue.withAlpha(70),
        highlightColor: VsCodeColors.accentBlue.withAlpha(35),
        child: SizedBox(
          width: 72,
          height: 58,
          child: Center(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w600,
                color: VsCodeColors.textBright,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _PinActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            width: 72,
            height: 58,
            child: Icon(icon, color: VsCodeColors.textSecondary, size: 24),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 4. SETUP WIZARD SCREEN (የመጀመሪያ ጊዜ Token + Repo + PIN ማስገቢያ ገጽ)
// ============================================================================

class SetupScreen extends StatefulWidget {
  final AuthProvider authProvider;
  const SetupScreen({super.key, required this.authProvider});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _tokenCtrl = TextEditingController();
  final _ownerCtrl = TextEditingController();
  final _repoCtrl = TextEditingController();
  final _branchCtrl = TextEditingController(text: AppStrings.defaultBranch);
  final _pinCtrl = TextEditingController();
  final _confirmPinCtrl = TextEditingController();

  bool _hideToken = true;

  @override
  void dispose() {
    _tokenCtrl.dispose();
    _ownerCtrl.dispose();
    _repoCtrl.dispose();
    _branchCtrl.dispose();
    _pinCtrl.dispose();
    _confirmPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _pasteToken() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.trim().isNotEmpty) {
      setState(() => _tokenCtrl.text = data.text!.trim());
      HapticFeedback.lightImpact();
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    await widget.authProvider.completeSetup(
      token: _tokenCtrl.text,
      owner: _ownerCtrl.text,
      repo: _repoCtrl.text,
      branch: _branchCtrl.text,
      pin: _pinCtrl.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = ResponsiveHelper.isDesktop(context);

    return Scaffold(
      body: _CyberOfficeBackground(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: isDesktop ? 520 : 460),
              child: _GlassCard(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: _BrandBadge(icon: Icons.code_rounded)),
                      const SizedBox(height: 16),
                      const Text(
                        'Virtual Office Setup',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: VsCodeColors.textBright,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Token-ህ በ 4-አሃዝ PIN ተቆልፎ በስልክህ ውስጥ ብቻ ይቀመጣል።',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: VsCodeColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 24),

                      // --- Section 1: GitHub Details ---
                      _SectionHeader(
                        icon: Icons.hub_outlined,
                        title: '1. የ GitHub ፕሮጀክት መረጃ',
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _tokenCtrl,
                        obscureText: _hideToken,
                        style: const TextStyle(fontSize: 13.5),
                        decoration: InputDecoration(
                          labelText: 'GitHub Personal Access Token',
                          hintText: 'ghp_xxxxxxxxxxxx...',
                          prefixIcon: const Icon(Icons.vpn_key_outlined, size: 19),
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Paste',
                                icon: const Icon(Icons.content_paste_rounded, size: 18),
                                onPressed: _pasteToken,
                              ),
                              IconButton(
                                icon: Icon(
                                  _hideToken
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 19,
                                ),
                                onPressed: () =>
                                    setState(() => _hideToken = !_hideToken),
                              ),
                            ],
                          ),
                        ),
                        validator: (v) => (v == null || v.trim().length < 10)
                            ? 'ትክክለኛ GitHub Token ያስገቡ'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _ownerCtrl,
                              style: const TextStyle(fontSize: 13.5),
                              decoration: const InputDecoration(
                                labelText: 'Username / Owner',
                                hintText: 'abebe',
                                prefixIcon: Icon(Icons.person_outline, size: 19),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Username ያስፈልጋል'
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _repoCtrl,
                              style: const TextStyle(fontSize: 13.5),
                              decoration: const InputDecoration(
                                labelText: 'Repository ስም',
                                hintText: 'virtual_office',
                                prefixIcon: Icon(Icons.folder_outlined, size: 19),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Repo ስም ያስፈልጋል'
                                  : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _branchCtrl,
                        style: const TextStyle(fontSize: 13.5),
                        decoration: const InputDecoration(
                          labelText: 'Branch',
                          hintText: 'main',
                          prefixIcon: Icon(Icons.account_tree_outlined, size: 19),
                        ),
                      ),
                      const SizedBox(height: 22),

                      // --- Section 2: Security PIN ---
                      _SectionHeader(
                        icon: Icons.shield_outlined,
                        title: '2. መግቢያ ባለ 4 አሃዝ PIN ይፍጠሩ',
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _pinCtrl,
                              obscureText: true,
                              keyboardType: TextInputType.number,
                              maxLength: 4,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                labelText: '4-አሃዝ PIN',
                                hintText: '••••',
                                counterText: '',
                                prefixIcon: Icon(Icons.pin_outlined, size: 19),
                              ),
                              validator: (v) => (v == null || v.length != 4)
                                  ? '4 አሃዝ ይሙሉ'
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _confirmPinCtrl,
                              obscureText: true,
                              keyboardType: TextInputType.number,
                              maxLength: 4,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                labelText: 'PIN-ን ያረጋግጡ',
                                hintText: '••••',
                                counterText: '',
                                prefixIcon: Icon(Icons.check_circle_outline, size: 19),
                              ),
                              validator: (v) => v != _pinCtrl.text
                                  ? 'PIN አልተመሳሰለም'
                                  : null,
                            ),
                          ),
                        ],
                      ),

                      if (widget.authProvider.errorMessage != null) ...[
                        const SizedBox(height: 14),
                        Text(
                          widget.authProvider.errorMessage!,
                          style: const TextStyle(
                            color: VsCodeColors.errorRed,
                            fontSize: 12.5,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],

                      const SizedBox(height: 24),
                      SizedBox(
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: widget.authProvider.isBusy ? null : _submit,
                          icon: widget.authProvider.isBusy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.rocket_launch_rounded, size: 19),
                          label: Text(
                            widget.authProvider.isBusy
                                ? 'በማስቀመጥ ላይ...'
                                : 'አስቀምጥና ወደ Virtual Office ግባ',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  const _SectionHeader({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 17, color: VsCodeColors.successGreen),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: VsCodeColors.successGreen,
          ),
        ),
      ],
    );
  }
}

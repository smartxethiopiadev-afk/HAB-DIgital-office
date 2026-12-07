import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/core.dart';
import 'auth_provider.dart';

class PinLockScreen extends StatefulWidget {
  const PinLockScreen({super.key});

  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen> {
  String _pin = '';
  bool _isChecking = false;
  final FocusNode _keyboardFocus = FocusNode();

  @override
  void dispose() {
    _keyboardFocus.dispose();
    super.dispose();
  }

  void _onDigitPressed(String digit) {
    if (_isChecking || _pin.length >= 4) return;
    context.read<AuthProvider>().clearError();

    setState(() {
      _pin += digit;
    });

    if (_pin.length == 4) {
      _submitPin();
    }
  }

  void _onBackspace() {
    if (_isChecking || _pin.isEmpty) return;
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  Future<void> _submitPin() async {
    setState(() => _isChecking = true);
    final success = await context.read<AuthProvider>().unlockWithPin(_pin);
    if (!mounted) return;

    if (!success) {
      await Future.delayed(const Duration(milliseconds: 350));
      if (mounted) {
        setState(() {
          _pin = '';
          _isChecking = false;
        });
      }
    }
  }

  Future<void> _confirmReset() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('መረጃዎችን ማጥፋት?'),
        content: const Text(
          'PIN ከረሱ አፑን Reset አድርገው Token እና Repository-ን እንደገና ማስገባት ይችላሉ። ይቀጥሉ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ተመለስ'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: VsCodeColors.errorRed),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('አዎ፣ Reset አድርግ'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await context.read<AuthProvider>().resetAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = context.watch<AuthProvider>().errorMessage;

    return Focus(
      focusNode: _keyboardFocus,
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          if (event.logicalKey == LogicalKeyboardKey.backspace) {
            _onBackspace();
            return KeyEventResult.handled;
          }
          final char = event.character;
          if (char != null && RegExp(r'^[0-9]$').hasMatch(char)) {
            _onDigitPressed(char);
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.45),
              radius: 1.1,
              colors: [
                Color(0xFF1A2838),
                VsCodeColors.editorBg,
                Color(0xFF141416),
              ],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // የሚያበራ የ Virtual Office Logo
                      Container(
                        width: 74,
                        height: 74,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF0098FF), VsCodeColors.accentBlue],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: VsCodeColors.accentBlue.withValues(alpha: 0.4),
                              blurRadius: 28,
                              spreadRadius: 2,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.terminal_rounded,
                          color: Colors.white,
                          size: 38,
                        ),
                      ),
                      const SizedBox(height: 22),
                      const Text(
                        AppStrings.appName,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: VsCodeColors.textBright,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        AppStrings.enterPinPrompt,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: VsCodeColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 28),

                      // 4 የሚያበሩ PIN ነጥቦች
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(4, (index) {
                          final isFilled = index < _pin.length;
                          final hasError = error != null && _pin.isEmpty;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.symmetric(horizontal: 10),
                            width: isFilled ? 18 : 16,
                            height: isFilled ? 18 : 16,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: hasError
                                  ? VsCodeColors.errorRed
                                  : isFilled
                                      ? VsCodeColors.accentBlue
                                      : Colors.transparent,
                              border: Border.all(
                                color: hasError
                                    ? VsCodeColors.errorRed
                                    : isFilled
                                        ? VsCodeColors.accentBlue
                                        : VsCodeColors.textSecondary,
                                width: 2,
                              ),
                              boxShadow: isFilled
                                  ? [
                                      BoxShadow(
                                        color: VsCodeColors.accentBlue
                                            .withValues(alpha: 0.55),
                                        blurRadius: 12,
                                      ),
                                    ]
                                  : null,
                            ),
                          );
                        }),
                      ),

                      const SizedBox(height: 16),
                      SizedBox(
                        height: 24,
                        child: error != null
                            ? Text(
                                error,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: VsCodeColors.errorRed,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              )
                            : _isChecking
                                ? const Text(
                                    'በመክፈት ላይ...',
                                    style: TextStyle(
                                      color: VsCodeColors.successGreen,
                                      fontSize: 12.5,
                                    ),
                                  )
                                : null,
                      ),
                      const SizedBox(height: 18),

                      // ዘመናዊ Keypad
                      _buildKeypad(),

                      const SizedBox(height: 20),
                      TextButton.icon(
                        onPressed: _confirmReset,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('PIN ረስቻለሁ / Reset'),
                        style: TextButton.styleFrom(
                          foregroundColor: VsCodeColors.textSecondary,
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

  Widget _buildKeypad() {
    final rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['', '0', 'back'],
    ];

    return Column(
      children: rows.map((row) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: row.map((key) {
              if (key.isEmpty) {
                return const SizedBox(width: 84, height: 64);
              }
              if (key == 'back') {
                return _KeypadButton(
                  onTap: _onBackspace,
                  child: const Icon(
                    Icons.backspace_outlined,
                    color: VsCodeColors.textPrimary,
                    size: 22,
                  ),
                );
              }
              return _KeypadButton(
                onTap: () => _onDigitPressed(key),
                child: Text(
                  key,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    color: VsCodeColors.textBright,
                  ),
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }
}

class _KeypadButton extends StatelessWidget {
  final VoidCallback onTap;
  final Widget child;

  const _KeypadButton({required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Material(
        color: VsCodeColors.sidebarBg.withValues(alpha: 0.9),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: VsCodeColors.border, width: 1),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          splashColor: VsCodeColors.accentBlue.withValues(alpha: 0.25),
          highlightColor: VsCodeColors.accentBlue.withValues(alpha: 0.12),
          child: SizedBox(
            width: 68,
            height: 64,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

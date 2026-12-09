import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/core.dart';
import 'features/auth_lock.dart';
import 'features/build_center.dart';
import 'features/workspace_ide.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // የስልኩ የላይኛው Status Bar እና የታችኛው Navigation Bar በ VS Code ቀለም እንዲሆን
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: VsCodeColors.titleBarBg,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: VsCodeColors.editorBg,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(const VirtualOfficeApp());
}

class VirtualOfficeApp extends StatefulWidget {
  const VirtualOfficeApp({super.key});

  @override
  State<VirtualOfficeApp> createState() => _VirtualOfficeAppState();
}

class _VirtualOfficeAppState extends State<VirtualOfficeApp> {
  final AuthProvider _authProvider = AuthProvider();

  @override
  void initState() {
    super.initState();
    _authProvider.initialize();
  }

  @override
  void dispose() {
    _authProvider.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.vsCodeDark,
      home: AnimatedBuilder(
        animation: _authProvider,
        builder: (context, _) {
          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            child: _buildCurrentPage(context),
          );
        },
      ),
    );
  }

  Widget _buildCurrentPage(BuildContext context) {
    switch (_authProvider.status) {
      case AuthStatus.loading:
        return const Scaffold(
          key: ValueKey('splash'),
          backgroundColor: VsCodeColors.editorBg,
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.terminal_rounded,
                    size: 52, color: VsCodeColors.accentBlue),
                SizedBox(height: 16),
                CircularProgressIndicator(color: VsCodeColors.accentBlue),
              ],
            ),
          ),
        );

      case AuthStatus.needsSetup:
        return SetupScreen(
          key: const ValueKey('setup'),
          authProvider: _authProvider,
        );

      case AuthStatus.locked:
        return PinLockScreen(
          key: const ValueKey('lock'),
          authProvider: _authProvider,
        );

      case AuthStatus.unlocked:
        final repo = _authProvider.repository!;
        return Builder(
          key: const ValueKey('workspace'),
          builder: (navContext) => WorkspaceScreen(
            repository: repo,
            onLockApp: _authProvider.lockApp,
            onResetSetup: _authProvider.resetAllData,
            onOpenBuildCenter: () {
              Navigator.of(navContext).push(
                MaterialPageRoute(
                  builder: (_) => BuildCenterScreen(repository: repo),
                ),
              );
            },
          ),
        );
    }
  }
}

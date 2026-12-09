import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_code_editor/flutter_code_editor.dart';
import 'package:highlight/highlight.dart' show Mode;
import 'package:highlight/languages/dart.dart';
import 'package:highlight/languages/json.dart';
import 'package:highlight/languages/markdown.dart';
import 'package:highlight/languages/xml.dart';
import 'package:highlight/languages/yaml.dart';
import '../core/core.dart';
import '../data/data.dart';

// ============================================================================
// 1. OPEN TAB MODEL (እያንዳንዱ የተከፈተ ፋይል Tab መረጃ የሚይዝ)
// ============================================================================

class OpenTabItem {
  final String path;
  final String name;
  String sha;
  String originalContent;
  final CodeController controller;
  int cursorLine;
  int cursorColumn;

  OpenTabItem({
    required this.path,
    required this.name,
    required this.sha,
    required this.originalContent,
    required this.controller,
    this.cursorLine = 1,
    this.cursorColumn = 1,
  });

  // ኮዱ ከዋናው GitHub ኮድ ጋር ተቀይሯል ወይ? (Unsaved dot ለማሳየት)
  bool get isDirty => controller.text != originalContent;
}

// ============================================================================
// 2. WORKSPACE PROVIDER (የፋይሎችን ዝርዝር፣ Tabs እና Save & Push የሚቆጣጠር)
// ============================================================================

class WorkspaceProvider extends ChangeNotifier {
  final OfficeRepository repository;

  WorkspaceProvider({required this.repository});

  List<FileNodeModel> _fileTree = [];
  final Set<String> _expandedFolders = {};
  String _searchQuery = '';
  bool _isLoadingTree = false;
  String? _treeError;

  final List<OpenTabItem> _openTabs = [];
  int _activeTabIndex = -1;
  bool _isLoadingFile = false;
  bool _isPushing = false;
  int _desktopSidebarTab = 0; // 0 = Explorer, 1 = Search

  List<FileNodeModel> get fileTree => _fileTree;
  Set<String> get expandedFolders => _expandedFolders;
  String get searchQuery => _searchQuery;
  bool get isLoadingTree => _isLoadingTree;
  String? get treeError => _treeError;
  List<OpenTabItem> get openTabs => _openTabs;
  int get activeTabIndex => _activeTabIndex;
  bool get isLoadingFile => _isLoadingFile;
  bool get isPushing => _isPushing;
  int get desktopSidebarTab => _desktopSidebarTab;

  OpenTabItem? get activeTab =>
      (_activeTabIndex >= 0 && _activeTabIndex < _openTabs.length)
          ? _openTabs[_activeTabIndex]
          : null;

  // --- የፋይል ዓይነትን አይቶ Syntax Highlighting የሚመርጥ ---
  Mode? _detectLanguage(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.dart')) return dart;
    if (lower.endsWith('.yaml') || lower.endsWith('.yml')) return yaml;
    if (lower.endsWith('.json')) return json;
    if (lower.endsWith('.md')) return markdown;
    if (lower.endsWith('.xml') || lower.endsWith('.html')) return xml;
    return dart;
  }

  // --- የፕሮጀክቱን ፋይሎች ከ GitHub የሚያመጣ ---
  Future<void> loadFileTree() async {
    _isLoadingTree = true;
    _treeError = null;
    notifyListeners();

    try {
      _fileTree = await repository.getProjectFiles();
      // 'lib' ፎልደር ካለ በራሱ ክፍት እንዲሆን ያደርጋል
      for (final node in _fileTree) {
        if (node.isDirectory && node.name == 'lib') {
          _expandedFolders.add(node.path);
        }
      }
    } catch (e) {
      _treeError = e.toString();
    } finally {
      _isLoadingTree = false;
      notifyListeners();
    }
  }

  void toggleFolder(String path) {
    if (_expandedFolders.contains(path)) {
      _expandedFolders.remove(path);
    } else {
      _expandedFolders.add(path);
    }
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query.trim().toLowerCase();
    notifyListeners();
  }

  void setDesktopSidebarTab(int index) {
    _desktopSidebarTab = index;
    notifyListeners();
  }

  // --- አንድ ፋይል ሲነካ የሚከፍት ---
  Future<void> openFile(FileNodeModel node) async {
    if (node.isDirectory) {
      toggleFolder(node.path);
      return;
    }

    // ፋይሉ ቀድሞ ተከፍቶ ከነበረ ወደዚያው Tab ይሄዳል
    final existingIdx = _openTabs.indexWhere((t) => t.path == node.path);
    if (existingIdx != -1) {
      _activeTabIndex = existingIdx;
      notifyListeners();
      return;
    }

    _isLoadingFile = true;
    notifyListeners();

    try {
      final fileData = await repository.openFile(node.path);
      final controller = CodeController(
        text: fileData.content,
        language: _detectLanguage(fileData.path),
      );

      final tab = OpenTabItem(
        path: fileData.path,
        name: fileData.name,
        sha: fileData.sha,
        originalContent: fileData.content,
        controller: controller,
      );

      // ኮድ ሲጻፍ እና Cursor ሲንቀሳቀስ Status Bar እንዲያሳይ Listener እንጨምራለን
      controller.addListener(() {
        _updateCursorPosition(tab);
        notifyListeners();
      });

      _openTabs.add(tab);
      _activeTabIndex = _openTabs.length - 1;
    } finally {
      _isLoadingFile = false;
      notifyListeners();
    }
  }

  void _updateCursorPosition(OpenTabItem tab) {
    final offset = tab.controller.selection.baseOffset;
    if (offset < 0 || offset > tab.controller.text.length) return;
    final textBefore = tab.controller.text.substring(0, offset);
    final lines = textBefore.split('\n');
    tab.cursorLine = lines.length;
    tab.cursorColumn = lines.last.length + 1;
  }

  void selectTab(int index) {
    if (index >= 0 && index < _openTabs.length) {
      _activeTabIndex = index;
      notifyListeners();
    }
  }

  void closeTab(int index) {
    if (index < 0 || index >= _openTabs.length) return;
    _openTabs[index].controller.dispose();
    _openTabs.removeAt(index);
    if (_openTabs.isEmpty) {
      _activeTabIndex = -1;
    } else if (_activeTabIndex >= _openTabs.length) {
      _activeTabIndex = _openTabs.length - 1;
    }
    notifyListeners();
  }

  // --- ለ Mobile ፈጣን ምልክቶች ({ } ( ) ; =) መጨመሪያ ---
  void insertSymbol(String symbol) {
    final tab = activeTab;
    if (tab == null) return;

    final ctrl = tab.controller;
    final text = ctrl.text;
    final sel = ctrl.selection;
    final start = sel.start >= 0 ? sel.start : text.length;
    final end = sel.end >= 0 ? sel.end : text.length;

    final newText = text.replaceRange(start, end, symbol);
    ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + symbol.length),
    );
  }

  // --- ኮዱን Save አድርጎ ወደ GitHub Push የሚያደርግ ---
  Future<void> saveAndPushActiveFile(String commitMessage) async {
    final tab = activeTab;
    if (tab == null) return;

    _isPushing = true;
    notifyListeners();

    try {
      final newSha = await repository.saveAndPushFile(
        path: tab.path,
        content: tab.controller.text,
        commitMessage: commitMessage,
        sha: tab.sha,
      );
      tab.sha = newSha;
      tab.originalContent = tab.controller.text;
    } finally {
      _isPushing = false;
      notifyListeners();
    }
  }

  // --- አዲስ ፋይል GitHub ላይ ፈጥሮ የሚከፍት ---
  Future<void> createNewFile(String path, String initialContent) async {
    final cleanPath = path.trim().replaceFirst(RegExp(r'^/+'), '');
    if (cleanPath.isEmpty) return;

    _isPushing = true;
    notifyListeners();

    try {
      final sha = await repository.saveAndPushFile(
        path: cleanPath,
        content: initialContent,
        commitMessage: 'Create $cleanPath via Virtual Office',
      );
      await loadFileTree();

      final controller = CodeController(
        text: initialContent,
        language: _detectLanguage(cleanPath),
      );
      final tab = OpenTabItem(
        path: cleanPath,
        name: cleanPath.split('/').last,
        sha: sha,
        originalContent: initialContent,
        controller: controller,
      );
      controller.addListener(() {
        _updateCursorPosition(tab);
        notifyListeners();
      });
      _openTabs.add(tab);
      _activeTabIndex = _openTabs.length - 1;
    } finally {
      _isPushing = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    for (final tab in _openTabs) {
      tab.controller.dispose();
    }
    super.dispose();
  }
}

// ============================================================================
// 3. MAIN WORKSPACE SCREEN (Mobile vs Desktop Layout መምረጫ)
// ============================================================================

class WorkspaceScreen extends StatefulWidget {
  final OfficeRepository repository;
  final VoidCallback onOpenBuildCenter;
  final VoidCallback onLockApp;
  final Future<void> Function() onResetSetup;

  const WorkspaceScreen({
    super.key,
    required this.repository,
    required this.onOpenBuildCenter,
    required this.onLockApp,
    required this.onResetSetup,
  });

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  late final WorkspaceProvider _provider;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    _provider = WorkspaceProvider(repository: widget.repository)..loadFileTree();
  }

  @override
  void dispose() {
    _provider.dispose();
    super.dispose();
  }

  // --- Save & Push Dialog መክፈቻ ---
  Future<void> _showCommitDialog() async {
    final tab = _provider.activeTab;
    if (tab == null) return;

    final msgCtrl = TextEditingController(
      text: 'Update ${tab.name} via Virtual Office',
    );

    final shouldPush = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.cloud_upload_outlined,
                color: VsCodeColors.accentBlue, size: 22),
            const SizedBox(width: 10),
            const Text('Save & Push to GitHub', style: TextStyle(fontSize: 16)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: VsCodeColors.inputBg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                tab.path,
                style: const TextStyle(
                  fontSize: 12,
                  color: VsCodeColors.successGreen,
                  fontFamily: 'monospace',
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: msgCtrl,
              maxLines: 2,
              style: const TextStyle(fontSize: 13.5),
              decoration: const InputDecoration(
                labelText: 'Commit Message',
                hintText: 'ምን አስተካከልክ?',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ተመለስ'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.send_rounded, size: 16),
            label: const Text('Push አድርግ'),
          ),
        ],
      ),
    );

    if (shouldPush == true && mounted) {
      try {
        await _provider.saveAndPushActiveFile(
          msgCtrl.text.trim().isEmpty
              ? 'Update ${tab.name}'
              : msgCtrl.text.trim(),
        );
        if (mounted) {
          _showToast('በተሳካ ሁኔታ ወደ GitHub ተልኳል!', isSuccess: true);
        }
      } catch (e) {
        if (mounted) {
          _showToast('Push አልተሳካም: $e', isSuccess: false);
        }
      }
    }
  }

  // --- አዲስ ፋይል መፍጠሪያ Dialog ---
  Future<void> _showCreateFileDialog() async {
    final pathCtrl = TextEditingController(text: 'lib/');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('አዲስ ፋይል ፍጠር', style: TextStyle(fontSize: 16)),
        content: TextField(
          controller: pathCtrl,
          autofocus: true,
          style: const TextStyle(fontSize: 13.5, fontFamily: 'monospace'),
          decoration: const InputDecoration(
            labelText: 'የፋይሉ መንገድ (Path)',
            hintText: 'lib/features/my_page.dart',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ተመለስ'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ፍጠር'),
          ),
        ],
      ),
    );

    if (ok == true && pathCtrl.text.trim().isNotEmpty && mounted) {
      try {
        await _provider.createNewFile(
          pathCtrl.text,
          '// Created with Virtual Office\n',
        );
        if (mounted) {
          _showToast('አዲስ ፋይል ተፈጥሯል!', isSuccess: true);
        }
      } catch (e) {
        if (mounted) {
          _showToast('ፋይል መፍጠር አልተቻለም: $e', isSuccess: false);
        }
      }
    }
  }

  Future<void> _handleOpenFile(FileNodeModel node) async {
    try {
      await _provider.openFile(node);
      if (!node.isDirectory &&
          mounted &&
          (_scaffoldKey.currentState?.isDrawerOpen ?? false)) {
        Navigator.of(context).pop(); // Mobile Drawer ሲመረጥ በራሱ ይዘጋል
      }
    } catch (e) {
      if (mounted) {
        _showToast('ፋይሉን መክፈት አልተቻለም: $e', isSuccess: false);
      }
    }
  }

  void _showToast(String message, {required bool isSuccess}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isSuccess ? const Color(0xFF1E3A2F) : const Color(0xFF421E22),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: isSuccess ? VsCodeColors.successGreen : VsCodeColors.errorRed,
          ),
        ),
        content: Row(
          children: [
            Icon(
              isSuccess ? Icons.check_circle_outline : Icons.error_outline,
              color: isSuccess
                  ? VsCodeColors.successGreen
                  : VsCodeColors.errorRed,
              size: 19,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: VsCodeColors.textBright,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _provider,
      builder: (context, _) {
        final isDesktop = ResponsiveHelper.isDesktop(context);
        return isDesktop ? _buildDesktopShell() : _buildMobileShell();
      },
    );
  }

  // ==========================================================================
  // 4. MOBILE SHELL (ለስልክ በጣም ያማረ፣ ዘመናዊ እና ምቹ Layout)
  // ==========================================================================

  Widget _buildMobileShell() {
    final tab = _provider.activeTab;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: VsCodeColors.editorBg,
      appBar: AppBar(
        backgroundColor: VsCodeColors.titleBarBg,
        leading: IconButton(
          tooltip: 'ፋይሎች (Explorer)',
          icon: const Icon(Icons.folder_open_rounded, size: 22),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    tab?.name ?? AppStrings.appName,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: VsCodeColors.textBright,
                    ),
                  ),
                ),
                if (tab != null && tab.isDirty) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: VsCodeColors.modifiedOrange,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
            Text(
              widget.repository.config.fullName,
              style: const TextStyle(
                fontSize: 11,
                color: VsCodeColors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          // Save & Push Pill Button
          if (tab != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: ElevatedButton.icon(
                onPressed: _provider.isPushing ? null : _showCommitDialog,
                style: ElevatedButton.styleFrom(
                  backgroundColor: tab.isDirty
                      ? VsCodeColors.accentBlue
                      : VsCodeColors.inputBg,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                icon: _provider.isPushing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.cloud_upload_rounded, size: 15),
                label: const Text('Push', style: TextStyle(fontSize: 12)),
              ),
            ),
          IconButton(
            tooltip: 'Builds & APKs',
            icon: const Icon(Icons.rocket_launch_outlined,
                color: VsCodeColors.successGreen, size: 21),
            onPressed: widget.onOpenBuildCenter,
          ),
          PopupMenuButton<String>(
            color: VsCodeColors.sidebarBg,
            onSelected: (val) {
              if (val == 'new_file') _showCreateFileDialog();
              if (val == 'refresh') _provider.loadFileTree();
              if (val == 'lock') widget.onLockApp();
              if (val == 'reset') widget.onResetSetup();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'new_file', child: Text('አዲስ ፋይል ፍጠር')),
              PopupMenuItem(value: 'refresh', child: Text('ፋይሎችን አድስ (Refresh)')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'lock', child: Text('አፑን ቆልፍ (Lock)')),
              PopupMenuItem(
                value: 'reset',
                child: Text('Token/Repo ቀይር (Reset)',
                    style: TextStyle(color: VsCodeColors.errorRed)),
              ),
            ],
          ),
        ],
      ),
      drawer: Drawer(
        width: MediaQuery.of(context).size.width * 0.82,
        backgroundColor: VsCodeColors.sidebarBg,
        child: SafeArea(
          child: _ExplorerSidebar(
            provider: _provider,
            repoName: widget.repository.config.fullName,
            branch: widget.repository.config.branch,
            onFileTap: _handleOpenFile,
            onNewFile: _showCreateFileDialog,
          ),
        ),
      ),
      body: Column(
        children: [
          if (_provider.openTabs.isNotEmpty) _EditorTabsBar(provider: _provider),
          if (tab != null) _BreadcrumbBar(tab: tab),
          Expanded(
            child: _EditorArea(
              provider: _provider,
              onOpenExplorer: () => _scaffoldKey.currentState?.openDrawer(),
              onCreateFile: _showCreateFileDialog,
              onOpenBuilds: widget.onOpenBuildCenter,
            ),
          ),
          // ለስልክ ፈጣን የኮድ ምልክቶች መንኪያ Toolbar
          if (tab != null) _MobileQuickSymbolBar(onSymbol: _provider.insertSymbol),
          _StatusBar(
            branch: widget.repository.config.branch,
            activeTab: tab,
            onBuildsTap: widget.onOpenBuildCenter,
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // 5. DESKTOP SHELL (ለ Windows ኮምፒውተር ሙሉ VS Code ገጽታ)
  // ==========================================================================

  Widget _buildDesktopShell() {
    final tab = _provider.activeTab;

    return Scaffold(
      backgroundColor: VsCodeColors.editorBg,
      body: Column(
        children: [
          // Top VS Code Title Bar
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: const BoxDecoration(
              color: VsCodeColors.titleBarBg,
              border: Border(bottom: BorderSide(color: VsCodeColors.border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.terminal_rounded,
                    size: 17, color: VsCodeColors.accentBlue),
                const SizedBox(width: 8),
                Text(
                  '${AppStrings.appName} — ${widget.repository.config.fullName}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: VsCodeColors.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                if (tab != null)
                  TextButton.icon(
                    onPressed: _provider.isPushing ? null : _showCommitDialog,
                    icon: Icon(
                      Icons.cloud_upload_outlined,
                      size: 15,
                      color: tab.isDirty
                          ? VsCodeColors.successGreen
                          : VsCodeColors.textSecondary,
                    ),
                    label: Text(
                      _provider.isPushing ? 'Pushing...' : 'Save & Push',
                      style: TextStyle(
                        fontSize: 12,
                        color: tab.isDirty
                            ? VsCodeColors.textBright
                            : VsCodeColors.textSecondary,
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                TextButton.icon(
                  onPressed: widget.onOpenBuildCenter,
                  icon: const Icon(Icons.rocket_launch_outlined,
                      size: 15, color: VsCodeColors.accentBlue),
                  label: const Text(
                    'Builds & APKs',
                    style: TextStyle(fontSize: 12, color: VsCodeColors.textPrimary),
                  ),
                ),
              ],
            ),
          ),

          // Middle Area: ActivityBar + Sidebar + Editor
          Expanded(
            child: Row(
              children: [
                _DesktopActivityBar(
                  selectedTab: _provider.desktopSidebarTab,
                  onSelectTab: _provider.setDesktopSidebarTab,
                  onOpenBuilds: widget.onOpenBuildCenter,
                  onLock: widget.onLockApp,
                ),
                SizedBox(
                  width: 260,
                  child: _ExplorerSidebar(
                    provider: _provider,
                    repoName: widget.repository.config.fullName,
                    branch: widget.repository.config.branch,
                    onFileTap: _handleOpenFile,
                    onNewFile: _showCreateFileDialog,
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: Column(
                    children: [
                      if (_provider.openTabs.isNotEmpty)
                        _EditorTabsBar(provider: _provider),
                      if (tab != null) _BreadcrumbBar(tab: tab),
                      Expanded(
                        child: _EditorArea(
                          provider: _provider,
                          onOpenExplorer: () {},
                          onCreateFile: _showCreateFileDialog,
                          onOpenBuilds: widget.onOpenBuildCenter,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          _StatusBar(
            branch: widget.repository.config.branch,
            activeTab: tab,
            onBuildsTap: widget.onOpenBuildCenter,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 6. EXPLORER SIDEBAR (የፋይሎች ዛፍ እና መፈለጊያ)
// ============================================================================

class _ExplorerSidebar extends StatelessWidget {
  final WorkspaceProvider provider;
  final String repoName;
  final String branch;
  final Future<void> Function(FileNodeModel) onFileTap;
  final VoidCallback onNewFile;

  const _ExplorerSidebar({
    required this.provider,
    required this.repoName,
    required this.branch,
    required this.onFileTap,
    required this.onNewFile,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: VsCodeColors.sidebarBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
            child: Row(
              children: [
                const Text(
                  'EXPLORER',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    color: VsCodeColors.textSecondary,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'አዲስ ፋይል',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.note_add_outlined,
                      size: 18, color: VsCodeColors.textSecondary),
                  onPressed: onNewFile,
                ),
                IconButton(
                  tooltip: 'Refresh',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.refresh_rounded,
                      size: 18, color: VsCodeColors.textSecondary),
                  onPressed: provider.loadFileTree,
                ),
              ],
            ),
          ),

          // Search Box
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: SizedBox(
              height: 36,
              child: TextField(
                onChanged: provider.setSearchQuery,
                style: const TextStyle(fontSize: 12.5),
                decoration: const InputDecoration(
                  hintText: 'ፋይል ፈልግ (Search)...',
                  prefixIcon: Icon(Icons.search_rounded, size: 17),
                  contentPadding: EdgeInsets.symmetric(vertical: 0),
                ),
              ),
            ),
          ),

          // Repo Badge
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 12, 6),
            child: Row(
              children: [
                const Icon(Icons.keyboard_arrow_down_rounded,
                    size: 17, color: VsCodeColors.textPrimary),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    repoName.toUpperCase(),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: VsCodeColors.textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: VsCodeColors.accentBlue.withAlpha(45),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    branch,
                    style: const TextStyle(
                      fontSize: 10,
                      color: VsCodeColors.successGreen,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const Divider(),

          // Tree Content
          Expanded(
            child: provider.isLoadingTree
                ? const Center(
                    child: CircularProgressIndicator(
                      color: VsCodeColors.accentBlue,
                    ),
                  )
                : provider.treeError != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.wifi_off_rounded,
                                  color: VsCodeColors.errorRed, size: 32),
                              const SizedBox(height: 8),
                              Text(
                                provider.treeError!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: VsCodeColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: provider.loadFileTree,
                                child: const Text('እንደገና ሞክር'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.only(bottom: 24),
                        children: _buildTreeWidgets(provider.fileTree, 0),
                      ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildTreeWidgets(List<FileNodeModel> nodes, int depth) {
    final List<Widget> widgets = [];
    final query = provider.searchQuery;

    for (final node in nodes) {
      if (query.isNotEmpty && !node.isDirectory) {
        if (!node.path.toLowerCase().contains(query)) continue;
      }

      if (node.isDirectory) {
        final childrenWidgets = _buildTreeWidgets(node.children, depth + 1);
        if (query.isNotEmpty && childrenWidgets.isEmpty) continue;

        final isExpanded =
            query.isNotEmpty || provider.expandedFolders.contains(node.path);

        widgets.add(
          _FileTreeTile(
            node: node,
            depth: depth,
            isExpanded: isExpanded,
            isSelected: false,
            onTap: () => onFileTap(node),
          ),
        );
        if (isExpanded) {
          widgets.addAll(childrenWidgets);
        }
      } else {
        final isSelected = provider.activeTab?.path == node.path;
        widgets.add(
          _FileTreeTile(
            node: node,
            depth: depth,
            isExpanded: false,
            isSelected: isSelected,
            onTap: () => onFileTap(node),
          ),
        );
      }
    }
    return widgets;
  }
}

class _FileTreeTile extends StatelessWidget {
  final FileNodeModel node;
  final int depth;
  final bool isExpanded;
  final bool isSelected;
  final VoidCallback onTap;

  const _FileTreeTile({
    required this.node,
    required this.depth,
    required this.isExpanded,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final iconInfo = FileIconMapper.forFile(node.name);
    return InkWell(
      onTap: onTap,
      hoverColor: VsCodeColors.hoverBg,
      child: Container(
        height: 36,
        color: isSelected ? VsCodeColors.selectionBg : Colors.transparent,
        padding: EdgeInsets.only(left: 12.0 + (depth * 14.0), right: 8),
        child: Row(
          children: [
            if (node.isDirectory) ...[
              Icon(
                isExpanded
                    ? Icons.keyboard_arrow_down_rounded
                    : Icons.keyboard_arrow_right_rounded,
                size: 17,
                color: VsCodeColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Icon(
                isExpanded ? Icons.folder_open_rounded : Icons.folder_rounded,
                size: 16,
                color: const Color(0xFFDCAD62),
              ),
            ] else ...[
              const SizedBox(width: 14),
              Icon(iconInfo.icon, size: 16, color: iconInfo.color),
            ],
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                node.name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: isSelected
                      ? VsCodeColors.textBright
                      : VsCodeColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 7. EDITOR TABS, BREADCRUMB, CODE PAD & WELCOME VIEW
// ============================================================================

class _EditorTabsBar extends StatelessWidget {
  final WorkspaceProvider provider;
  const _EditorTabsBar({required this.provider});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 38,
      color: VsCodeColors.tabInactiveBg,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: provider.openTabs.length,
        itemBuilder: (context, index) {
          final tab = provider.openTabs[index];
          final active = index == provider.activeTabIndex;
          final iconInfo = FileIconMapper.forFile(tab.name);

          return InkWell(
            onTap: () => provider.selectTab(index),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: active
                    ? VsCodeColors.tabActiveBg
                    : VsCodeColors.tabInactiveBg,
                border: Border(
                  top: BorderSide(
                    color: active ? VsCodeColors.accentBlue : Colors.transparent,
                    width: 2,
                  ),
                  right: const BorderSide(color: VsCodeColors.border, width: 1),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(iconInfo.icon, size: 15, color: iconInfo.color),
                  const SizedBox(width: 6),
                  Text(
                    tab.name,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: active
                          ? VsCodeColors.textBright
                          : VsCodeColors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (tab.isDirty)
                    Container(
                      width: 7,
                      height: 7,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: const BoxDecoration(
                        color: VsCodeColors.modifiedOrange,
                        shape: BoxShape.circle,
                      ),
                    ),
                  InkWell(
                    onTap: () => provider.closeTab(index),
                    borderRadius: BorderRadius.circular(4),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(Icons.close_rounded,
                          size: 14, color: VsCodeColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BreadcrumbBar extends StatelessWidget {
  final OpenTabItem tab;
  const _BreadcrumbBar({required this.tab});

  @override
  Widget build(BuildContext context) {
    final segments = tab.path.split('/');
    return Container(
      height: 26,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: VsCodeColors.editorBg,
        border: Border(bottom: BorderSide(color: VsCodeColors.border, width: 0.6)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: segments.length,
        separatorBuilder: (_, __) => const Icon(
          Icons.chevron_right_rounded,
          size: 15,
          color: VsCodeColors.textSecondary,
        ),
        itemBuilder: (_, idx) => Center(
          child: Text(
            segments[idx],
            style: TextStyle(
              fontSize: 11.5,
              color: idx == segments.length - 1
                  ? VsCodeColors.textPrimary
                  : VsCodeColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _EditorArea extends StatelessWidget {
  final WorkspaceProvider provider;
  final VoidCallback onOpenExplorer;
  final VoidCallback onCreateFile;
  final VoidCallback onOpenBuilds;

  const _EditorArea({
    required this.provider,
    required this.onOpenExplorer,
    required this.onCreateFile,
    required this.onOpenBuilds,
  });

  @override
  Widget build(BuildContext context) {
    if (provider.isLoadingFile) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: VsCodeColors.accentBlue),
            SizedBox(height: 12),
            Text(
              'ፋይሉን ከ GitHub በማምጣት ላይ...',
              style: TextStyle(color: VsCodeColors.textSecondary, fontSize: 13),
            ),
          ],
        ),
      );
    }

    final tab = provider.activeTab;
    if (tab == null) {
      return _WelcomeView(
        onOpenExplorer: onOpenExplorer,
        onCreateFile: onCreateFile,
        onOpenBuilds: onOpenBuilds,
      );
    }

    // ዋናው Syntax Highlighting ያለው የ VS Code መጻፊያ
    return CodeTheme(
      data: CodeThemeData(styles: SyntaxTheme.vsCodeEditorTheme),
      child: SingleChildScrollView(
        child: CodeField(
          controller: tab.controller,
          textStyle: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 13.5,
            height: 1.5,
          ),
          gutterStyle: const GutterStyle(
            background: VsCodeColors.editorBg,
            textStyle: TextStyle(
              color: Color(0xFF6E7681),
              fontSize: 11.5,
            ),
            width: 48,
            showErrors: false,
          ),
        ),
      ),
    );
  }
}

class _WelcomeView extends StatelessWidget {
  final VoidCallback onOpenExplorer;
  final VoidCallback onCreateFile;
  final VoidCallback onOpenBuilds;

  const _WelcomeView({
    required this.onOpenExplorer,
    required this.onCreateFile,
    required this.onOpenBuilds,
  });

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveHelper.isMobile(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: VsCodeColors.accentBlue.withAlpha(28),
                  border: Border.all(color: VsCodeColors.accentBlue.withAlpha(80)),
                ),
                child: const Icon(
                  Icons.code_rounded,
                  size: 46,
                  color: VsCodeColors.accentBlue,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Virtual Office IDE',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: VsCodeColors.textBright,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'ፋይል መርጠህ ኮድ ጻፍ፣ Push አድርግ እና Build ተከታተል',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: VsCodeColors.textSecondary,
                ),
              ),
              const SizedBox(height: 26),
              if (isMobile) ...[
                _WelcomeActionTile(
                  icon: Icons.folder_open_rounded,
                  color: const Color(0xFFDCAD62),
                  title: 'ፋይሎችን ክፈት (Explorer)',
                  subtitle: 'የ GitHub ፕሮጀክት ፋይሎችን ለማየት',
                  onTap: onOpenExplorer,
                ),
                const SizedBox(height: 10),
              ],
              _WelcomeActionTile(
                icon: Icons.note_add_outlined,
                color: VsCodeColors.accentBlue,
                title: 'አዲስ ፋይል ፍጠር',
                subtitle: 'ቀጥታ GitHub Repository-ው ላይ አዲስ ፋይል ለመጨመር',
                onTap: onCreateFile,
              ),
              const SizedBox(height: 10),
              _WelcomeActionTile(
                icon: Icons.rocket_launch_outlined,
                color: VsCodeColors.successGreen,
                title: 'Build & APK Center',
                subtitle: '3ቱን APK እና Windows Desktop Build ለማስነሳት',
                onTap: onOpenBuilds,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WelcomeActionTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _WelcomeActionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VsCodeColors.sidebarBg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: VsCodeColors.border),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withAlpha(32),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: VsCodeColors.textBright,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: VsCodeColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: VsCodeColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 8. MOBILE QUICK-SYMBOL TOOLBAR, DESKTOP ACTIVITY BAR & STATUS BAR
// ============================================================================

class _MobileQuickSymbolBar extends StatelessWidget {
  final void Function(String) onSymbol;
  const _MobileQuickSymbolBar({required this.onSymbol});

  static const List<Map<String, String>> _symbols = [
    {'label': 'Tab', 'value': '  '},
    {'label': '{', 'value': '{'},
    {'label': '}', 'value': '}'},
    {'label': '(', 'value': '('},
    {'label': ')', 'value': ')'},
    {'label': '[', 'value': '['},
    {'label': ']', 'value': ']'},
    {'label': ';', 'value': ';'},
    {'label': '=', 'value': '='},
    {'label': '=>', 'value': '=> '},
    {'label': "'", 'value': "'"},
    {'label': '"', 'value': '"'},
    {'label': '<', 'value': '<'},
    {'label': '>', 'value': '>'},
    {'label': '_', 'value': '_'},
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: const BoxDecoration(
        color: VsCodeColors.sidebarBg,
        border: Border(top: BorderSide(color: VsCodeColors.border)),
      ),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        itemCount: _symbols.length,
        itemBuilder: (_, idx) {
          final item = _symbols[idx];
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Material(
              color: VsCodeColors.inputBg,
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSymbol(item['value']!);
                },
                child: Container(
                  constraints: const BoxConstraints(minWidth: 36),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  child: Text(
                    item['label']!,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: VsCodeColors.textBright,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DesktopActivityBar extends StatelessWidget {
  final int selectedTab;
  final void Function(int) onSelectTab;
  final VoidCallback onOpenBuilds;
  final VoidCallback onLock;

  const _DesktopActivityBar({
    required this.selectedTab,
    required this.onSelectTab,
    required this.onOpenBuilds,
    required this.onLock,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      color: VsCodeColors.activityBarBg,
      child: Column(
        children: [
          _ActivityIcon(
            icon: Icons.file_copy_outlined,
            tooltip: 'Explorer',
            active: selectedTab == 0,
            onTap: () => onSelectTab(0),
          ),
          _ActivityIcon(
            icon: Icons.rocket_launch_outlined,
            tooltip: 'Builds & APKs',
            active: false,
            onTap: onOpenBuilds,
          ),
          const Spacer(),
          _ActivityIcon(
            icon: Icons.lock_outline_rounded,
            tooltip: 'Lock App',
            active: false,
            onTap: onLock,
          ),
        ],
      ),
    );
  }
}

class _ActivityIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  const _ActivityIcon({
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: active ? VsCodeColors.textBright : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Icon(
            icon,
            size: 22,
            color: active ? VsCodeColors.textBright : VsCodeColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  final String branch;
  final OpenTabItem? activeTab;
  final VoidCallback onBuildsTap;

  const _StatusBar({
    required this.branch,
    required this.activeTab,
    required this.onBuildsTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 25,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      color: VsCodeColors.statusBarBlue,
      child: Row(
        children: [
          const Icon(Icons.account_tree_outlined,
              size: 13, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            branch,
            style: const TextStyle(
              fontSize: 11.5,
              color: Colors.white,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 12),
          if (activeTab != null) ...[
            Text(
              activeTab!.isDirty ? '● Modified' : '✓ Synced',
              style: const TextStyle(fontSize: 11, color: Colors.white),
            ),
            const Spacer(),
            Text(
              'Ln ${activeTab!.cursorLine}, Col ${activeTab!.cursorColumn}',
              style: const TextStyle(fontSize: 11, color: Colors.white),
            ),
            const SizedBox(width: 12),
          ] else
            const Spacer(),
          InkWell(
            onTap: onBuildsTap,
            child: const Row(
              children: [
                Icon(Icons.bolt_rounded, size: 14, color: Colors.white),
                SizedBox(width: 2),
                Text(
                  'Actions',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
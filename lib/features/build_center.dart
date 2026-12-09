import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import '../core/core.dart';
import '../data/data.dart';

// ============================================================================
// 1. BUILD CENTER PROVIDER (የ GitHub Actions Build እና Download ተቆጣጣሪ)
// ============================================================================

class BuildCenterProvider extends ChangeNotifier {
  final OfficeRepository repository;

  BuildCenterProvider({required this.repository});

  List<WorkflowRunModel> _runs = [];
  List<ReleaseModel> _releases = [];
  bool _isLoading = false;
  bool _isTriggering = false;
  String? _errorMessage;
  String _selectedTarget = 'all'; // 'all', 'android_only', 'windows_only'

  // ለእያንዳንዱ Asset የ Download Progress እና የወረደበት ቦታ (Path)
  final Map<int, double> _downloadProgress = {};
  final Map<int, String> _downloadedFilePaths = {};
  Timer? _autoRefreshTimer;

  List<WorkflowRunModel> get runs => _runs;
  List<ReleaseModel> get releases => _releases;
  bool get isLoading => _isLoading;
  bool get isTriggering => _isTriggering;
  String? get errorMessage => _errorMessage;
  String get selectedTarget => _selectedTarget;

  double? progressFor(int assetId) => _downloadProgress[assetId];
  String? downloadedPathFor(int assetId) => _downloadedFilePaths[assetId];

  void setTarget(String target) {
    _selectedTarget = target;
    notifyListeners();
  }

  // --- የ Build ሁኔታዎችን እና Releases-ን ከ GitHub የሚያመጣ ---
  Future<void> refreshAll({bool silent = false}) async {
    if (!silent) {
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();
    }

    try {
      final results = await Future.wait([
        repository.getBuildRuns(),
        repository.getReleases(),
      ]);
      _runs = results[0] as List<WorkflowRunModel>;
      _releases = results[1] as List<ReleaseModel>;

      // Build እየሰራ ከሆነ በየ 8 ሰከንዱ ራሱ Refresh እንዲያደርግ
      final hasRunning = _runs.any((r) => r.isRunning);
      if (hasRunning) {
        _startPolling();
      } else {
        _stopPolling();
      }
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _startPolling() {
    if (_autoRefreshTimer != null && _autoRefreshTimer!.isActive) return;
    _autoRefreshTimer = Timer.periodic(
      const Duration(seconds: 8),
      (_) => refreshAll(silent: true),
    );
  }

  void _stopPolling() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
  }

  // --- አንተ ስትፈልግ Build-ን በእጅ የምታስነሳበት ---
  Future<bool> triggerManualBuild() async {
    _isTriggering = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await repository.startBuild(_selectedTarget);
      await Future.delayed(const Duration(seconds: 2));
      await refreshAll(silent: true);
      _startPolling();
      return true;
    } catch (e) {
      _errorMessage = 'Build ማስነሳት አልተቻለም: $e';
      return false;
    } finally {
      _isTriggering = false;
      notifyListeners();
    }
  }

  // --- የመረጥከውን APK ወይም Windows .zip Download የሚያደርግ ---
  Future<File?> downloadAsset(ReleaseAssetModel asset) async {
    _downloadProgress[asset.id] = 0.01;
    notifyListeners();

    try {
      final file = await repository.downloadReleaseAsset(
        asset: asset,
        onProgress: (p) {
          _downloadProgress[asset.id] = p;
          notifyListeners();
        },
      );
      _downloadProgress.remove(asset.id);
      _downloadedFilePaths[asset.id] = file.path;
      notifyListeners();
      return file;
    } catch (e) {
      _downloadProgress.remove(asset.id);
      _errorMessage = 'Download አልተሳካም: $e';
      notifyListeners();
      return null;
    }
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }
}

// ============================================================================
// 2. BUILD CENTER SCREEN (ለስልክ እና ለኮምፒውተር የሚያምር Build & APK ገጽ)
// ============================================================================

class BuildCenterScreen extends StatefulWidget {
  final OfficeRepository repository;
  const BuildCenterScreen({super.key, required this.repository});

  @override
  State<BuildCenterScreen> createState() => _BuildCenterScreenState();
}

class _BuildCenterScreenState extends State<BuildCenterScreen> {
  late final BuildCenterProvider _provider;

  @override
  void initState() {
    super.initState();
    _provider = BuildCenterProvider(repository: widget.repository)..refreshAll();
  }

  @override
  void dispose() {
    _provider.dispose();
    super.dispose();
  }

  Future<void> _onTriggerBuild() async {
    final ok = await _provider.triggerManualBuild();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            ok ? const Color(0xFF1E3A2F) : const Color(0xFF421E22),
        content: Text(
          ok
              ? 'GitHub Action Build ተጀምሯል! ሁኔታውን ከታች ተከታተል።'
              : (_provider.errorMessage ?? 'ስህተት ተፈጥሯል'),
          style: const TextStyle(color: Colors.white),
        ),
      ),
    );
  }

  Future<void> _onDownloadAndOpen(ReleaseAssetModel asset) async {
    final existingPath = _provider.downloadedPathFor(asset.id);
    if (existingPath != null && File(existingPath).existsSync()) {
      await OpenFilex.open(existingPath);
      return;
    }

    final file = await _provider.downloadAsset(asset);
    if (file != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF1E3A2F),
          content: Text('${asset.name} ወርዷል!'),
          action: SnackBarAction(
            label: asset.isApk ? 'Install' : 'ክፈት',
            textColor: VsCodeColors.successGreen,
            onPressed: () => OpenFilex.open(file.path),
          ),
        ),
      );
      await OpenFilex.open(file.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = ResponsiveHelper.isDesktop(context);

    return Scaffold(
      backgroundColor: VsCodeColors.editorBg,
      appBar: AppBar(
        backgroundColor: VsCodeColors.titleBarBg,
        title: const Row(
          children: [
            Icon(Icons.rocket_launch_rounded,
                color: VsCodeColors.successGreen, size: 20),
            SizedBox(width: 10),
            Text('Build & Release Center'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'አድስ (Refresh)',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _provider.refreshAll(),
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: _provider,
        builder: (context, _) {
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: isDesktop ? 900 : 600),
              child: RefreshIndicator(
                color: VsCodeColors.accentBlue,
                onRefresh: () => _provider.refreshAll(),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // 1. በእጅ Build ማስነሻ ካርድ
                    _BuildTriggerCard(
                      provider: _provider,
                      onTrigger: _onTriggerBuild,
                    ),
                    const SizedBox(height: 20),

                    if (_provider.errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: VsCodeColors.errorRed.withAlpha(30),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: VsCodeColors.errorRed.withAlpha(110)),
                        ),
                        child: Text(
                          _provider.errorMessage!,
                          style: const TextStyle(
                              color: VsCodeColors.errorRed, fontSize: 12.5),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // 2. የተሰሩ 3 APK እና Windows Desktop ማውረጃ ክፍል
                    _SectionTitle(
                      icon: Icons.download_for_offline_outlined,
                      title: 'የተዘጋጁ ፋይሎች (3 APKs & Desktop)',
                    ),
                    const SizedBox(height: 10),
                    if (_provider.isLoading && _provider.releases.isEmpty)
                      const _LoadingPlaceholder()
                    else if (_provider.releases.isEmpty)
                      const _EmptyCard(
                        text: 'ገና ምንም Release የለም። ከላይ "Build ጀምር" የሚለውን ይንኩ።',
                      )
                    else
                      ..._provider.releases.take(2).map(
                            (rel) => _ReleaseCard(
                              release: rel,
                              provider: _provider,
                              onDownloadTap: _onDownloadAndOpen,
                            ),
                          ),

                    const SizedBox(height: 22),

                    // 3. የ GitHub Actions Build ታሪክ መከታተያ
                    _SectionTitle(
                      icon: Icons.history_rounded,
                      title: 'የ Build ሁኔታ (GitHub Actions)',
                    ),
                    const SizedBox(height: 10),
                    if (_provider.isLoading && _provider.runs.isEmpty)
                      const _LoadingPlaceholder()
                    else if (_provider.runs.isEmpty)
                      const _EmptyCard(text: 'ምንም የ Action ታሪክ አልተገኘም።')
                    else
                      ..._provider.runs.take(6).map((run) => _RunTile(run: run)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ============================================================================
// 3. UI SUB-WIDGETS (ውብ የ Build ካርዶች፣ የ Progress ባር እና Status Chips)
// ============================================================================

class _BuildTriggerCard extends StatelessWidget {
  final BuildCenterProvider provider;
  final VoidCallback onTrigger;

  const _BuildTriggerCard({
    required this.provider,
    required this.onTrigger,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            VsCodeColors.sidebarBg,
            VsCodeColors.accentBlue.withAlpha(32),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: VsCodeColors.accentBlue.withAlpha(90)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.build_circle_rounded,
                  color: VsCodeColors.accentBlue, size: 22),
              SizedBox(width: 8),
              Text(
                'አዲስ Build አስነሳ',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: VsCodeColors.textBright,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'የምትፈልገውን መርጠህ GitHub Actions እንዲሰራ እዘዘው፦',
            style: TextStyle(fontSize: 12.5, color: VsCodeColors.textSecondary),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _TargetChip(
                label: 'ሁሉንም (3 APKs + Windows)',
                value: 'all',
                selected: provider.selectedTarget == 'all',
                onTap: () => provider.setTarget('all'),
              ),
              _TargetChip(
                label: 'Android (3 APKs ብቻ)',
                value: 'android_only',
                selected: provider.selectedTarget == 'android_only',
                onTap: () => provider.setTarget('android_only'),
              ),
              _TargetChip(
                label: 'Windows Desktop (.exe)',
                value: 'windows_only',
                selected: provider.selectedTarget == 'windows_only',
                onTap: () => provider.setTarget('windows_only'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              onPressed: provider.isTriggering ? null : onTrigger,
              icon: provider.isTriggering
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.play_arrow_rounded, size: 22),
              label: Text(
                provider.isTriggering ? 'በማስነሳት ላይ...' : 'አሁን Build ጀምር',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TargetChip extends StatelessWidget {
  final String label;
  final String value;
  final bool selected;
  final VoidCallback onTap;

  const _TargetChip({
    required this.label,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: selected ? Colors.white : VsCodeColors.textPrimary,
          fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
      selected: selected,
      selectedColor: VsCodeColors.accentBlue,
      backgroundColor: VsCodeColors.inputBg,
      side: BorderSide(
        color: selected ? VsCodeColors.accentBlue : VsCodeColors.border,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _ReleaseCard extends StatelessWidget {
  final ReleaseModel release;
  final BuildCenterProvider provider;
  final Future<void> Function(ReleaseAssetModel) onDownloadTap;

  const _ReleaseCard({
    required this.release,
    required this.provider,
    required this.onDownloadTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: VsCodeColors.sidebarBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VsCodeColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: VsCodeColors.successGreen.withAlpha(35),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  release.tagName,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: VsCodeColors.successGreen,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  release.name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: VsCodeColors.textBright,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (release.assets.isEmpty)
            const Text(
              'ፋይሎቹ ገና እየተጫኑ ነው...',
              style: TextStyle(fontSize: 12, color: VsCodeColors.textSecondary),
            )
          else
            ...release.assets.map((asset) {
              final progress = provider.progressFor(asset.id);
              final downloadedPath = provider.downloadedPathFor(asset.id);
              final isDone = downloadedPath != null &&
                  File(downloadedPath).existsSync();

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: VsCodeColors.editorBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: VsCodeColors.border),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          asset.isApk
                              ? Icons.android_rounded
                              : Icons.desktop_windows_rounded,
                          color: asset.isApk
                              ? VsCodeColors.successGreen
                              : VsCodeColors.accentBlue,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                asset.friendlyLabel,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: VsCodeColors.textBright,
                                ),
                              ),
                              Text(
                                '${asset.name} • ${asset.formattedSize}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: VsCodeColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (progress == null)
                          ElevatedButton(
                            onPressed: () => onDownloadTap(asset),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isDone
                                  ? const Color(0xFF238636)
                                  : VsCodeColors.accentBlue,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                            ),
                            child: Text(
                              isDone
                                  ? (asset.isApk ? 'Install' : 'ክፈት')
                                  : 'አውርድ',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                    if (progress != null) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 6,
                          backgroundColor: VsCodeColors.inputBg,
                          color: VsCodeColors.successGreen,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _RunTile extends StatelessWidget {
  final WorkflowRunModel run;
  const _RunTile({required this.run});

  @override
  Widget build(BuildContext context) {
    final Color statusColor = run.isRunning
        ? VsCodeColors.warningYellow
        : run.isSuccess
            ? VsCodeColors.successGreen
            : VsCodeColors.errorRed;

    final IconData statusIcon = run.isRunning
        ? Icons.autorenew_rounded
        : run.isSuccess
            ? Icons.check_circle_rounded
            : Icons.cancel_rounded;

    final String statusLabel = run.isRunning
        ? 'በመስራት ላይ...'
        : run.isSuccess
            ? 'ተሳክቷል (Success)'
            : 'አልተሳካም (Failed)';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: VsCodeColors.sidebarBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: VsCodeColors.border),
      ),
      child: Row(
        children: [
          Icon(statusIcon, color: statusColor, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${run.name} (#${run.runNumber})',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: VsCodeColors.textBright,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  statusLabel,
                  style: TextStyle(fontSize: 11.5, color: statusColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  const _SectionTitle({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: VsCodeColors.accentBlue),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: VsCodeColors.textBright,
          ),
        ),
      ],
    );
  }
}

class _LoadingPlaceholder extends StatelessWidget {
  const _LoadingPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: CircularProgressIndicator(color: VsCodeColors.accentBlue),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final String text;
  const _EmptyCard({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VsCodeColors.sidebarBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: VsCodeColors.border),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12.5, color: VsCodeColors.textSecondary),
      ),
    );
  }
}
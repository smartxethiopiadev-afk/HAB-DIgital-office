import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../core/core.dart';

// ============================================================================
// 1. MODELS (የፋይሎች፣ የ Build-ዎች እና የ Releases መረጃዎች)
// ============================================================================

class RepoConfigModel {
  final String owner;
  final String repo;
  final String branch;

  const RepoConfigModel({
    required this.owner,
    required this.repo,
    required this.branch,
  });

  String get fullName => '$owner/$repo';
}

class FileNodeModel {
  final String name;
  final String path;
  final String sha;
  final bool isDirectory;
  final List<FileNodeModel> children;

  FileNodeModel({
    required this.name,
    required this.path,
    required this.sha,
    required this.isDirectory,
    List<FileNodeModel>? children,
  }) : children = children ?? [];
}

class FileContentModel {
  final String name;
  final String path;
  final String sha;
  final String content;

  const FileContentModel({
    required this.name,
    required this.path,
    required this.sha,
    required this.content,
  });

  FileContentModel copyWith({String? sha, String? content}) {
    return FileContentModel(
      name: name,
      path: path,
      sha: sha ?? this.sha,
      content: content ?? this.content,
    );
  }
}

class WorkflowRunModel {
  final int id;
  final String name;
  final int runNumber;
  final String status;
  final String? conclusion;
  final DateTime createdAt;

  const WorkflowRunModel({
    required this.id,
    required this.name,
    required this.runNumber,
    required this.status,
    required this.conclusion,
    required this.createdAt,
  });

  factory WorkflowRunModel.fromJson(Map<String, dynamic> json) {
    return WorkflowRunModel(
      id: json['id'] as int,
      name: (json['name'] ?? 'Workflow').toString(),
      runNumber: (json['run_number'] ?? 0) as int,
      status: (json['status'] ?? 'unknown').toString(),
      conclusion: json['conclusion']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  bool get isRunning => status == 'queued' || status == 'in_progress';
  bool get isSuccess => status == 'completed' && conclusion == 'success';
  bool get isFailed => status == 'completed' && conclusion != 'success';
}

class ReleaseAssetModel {
  final int id;
  final String name;
  final String apiUrl;
  final int sizeBytes;

  const ReleaseAssetModel({
    required this.id,
    required this.name,
    required this.apiUrl,
    required this.sizeBytes,
  });

  factory ReleaseAssetModel.fromJson(Map<String, dynamic> json) {
    return ReleaseAssetModel(
      id: json['id'] as int,
      name: (json['name'] ?? 'file').toString(),
      apiUrl: (json['url'] ?? '').toString(),
      sizeBytes: (json['size'] ?? 0) as int,
    );
  }

  bool get isApk => name.toLowerCase().endsWith('.apk');
  bool get isWindowsZip => name.toLowerCase().endsWith('.zip');

  String get friendlyLabel {
    if (name.contains('arm64-v8a')) return 'Android (64-bit • ዘመናዊ ስልኮች)';
    if (name.contains('armeabi-v7a')) return 'Android (32-bit • ቀለል ያሉ ስልኮች)';
    if (name.contains('x86_64')) return 'Android (x86_64 • ታብሌት/Emulator)';
    if (isWindowsZip) return 'Windows Desktop (.exe በ Zip ውስጥ)';
    return name;
  }

  String get formattedSize {
    final mb = sizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

class ReleaseModel {
  final String tagName;
  final String name;
  final DateTime publishedAt;
  final List<ReleaseAssetModel> assets;

  const ReleaseModel({
    required this.tagName,
    required this.name,
    required this.publishedAt,
    required this.assets,
  });

  factory ReleaseModel.fromJson(Map<String, dynamic> json) {
    final rawAssets = (json['assets'] as List<dynamic>? ?? []);
    return ReleaseModel(
      tagName: (json['tag_name'] ?? '').toString(),
      name: (json['name'] ?? 'Release').toString(),
      publishedAt: DateTime.tryParse(json['published_at']?.toString() ?? '') ??
          DateTime.now(),
      assets: rawAssets
          .map((e) => ReleaseAssetModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

// ============================================================================
// 2. DATA SOURCES (ከ GitHub API ጋር የሚገናኙ ክፍሎች)
// ============================================================================

class GithubTreeApi {
  final GithubHttpClient _client;
  const GithubTreeApi(this._client);

  Future<List<FileNodeModel>> fetchFileTree({
    required String owner,
    required String repo,
    required String branch,
  }) async {
    final url = GithubEndpoints.repoTree(owner, repo, branch);
    final data = await _client.get(url) as Map<String, dynamic>;
    final rawTree = (data['tree'] as List<dynamic>? ?? []);
    return _buildHierarchy(rawTree);
  }

  List<FileNodeModel> _buildHierarchy(List<dynamic> flatItems) {
    final Map<String, FileNodeModel> folderMap = {};
    final List<FileNodeModel> roots = [];

    final sortedItems = List<Map<String, dynamic>>.from(
      flatItems.whereType<Map<String, dynamic>>(),
    )..sort((a, b) => (a['path'] as String).compareTo(b['path'] as String));

    for (final item in sortedItems) {
      final path = item['path'] as String;
      final type = item['type'] as String;
      final sha = (item['sha'] ?? '').toString();
      final parts = path.split('/');
      final name = parts.last;

      final node = FileNodeModel(
        name: name,
        path: path,
        sha: sha,
        isDirectory: type == 'tree',
      );

      if (node.isDirectory) {
        folderMap[path] = node;
      }

      if (parts.length == 1) {
        roots.add(node);
      } else {
        final parentPath = parts.sublist(0, parts.length - 1).join('/');
        final parent = folderMap[parentPath];
        if (parent != null) {
          parent.children.add(node);
        } else {
          roots.add(node);
        }
      }
    }

    _sortTree(roots);
    return roots;
  }

  void _sortTree(List<FileNodeModel> nodes) {
    nodes.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    for (final node in nodes) {
      if (node.isDirectory && node.children.isNotEmpty) {
        _sortTree(node.children);
      }
    }
  }
}

class GithubFileApi {
  final GithubHttpClient _client;
  const GithubFileApi(this._client);

  Future<FileContentModel> readFile({
    required String owner,
    required String repo,
    required String branch,
    required String path,
  }) async {
    final url = GithubEndpoints.fileContent(owner, repo, path, branch: branch);
    final data = await _client.get(url) as Map<String, dynamic>;

    final rawContent = (data['content'] ?? '').toString();
    final decoded = rawContent.isEmpty ? '' : Base64Converter.decode(rawContent);

    return FileContentModel(
      name: (data['name'] ?? path.split('/').last).toString(),
      path: (data['path'] ?? path).toString(),
      sha: (data['sha'] ?? '').toString(),
      content: decoded,
    );
  }

  Future<String> pushFile({
    required String owner,
    required String repo,
    required String branch,
    required String path,
    required String newContent,
    required String commitMessage,
    String? existingSha,
  }) async {
    final url = GithubEndpoints.fileContent(owner, repo, path);
    final body = <String, dynamic>{
      'message': commitMessage,
      'content': Base64Converter.encode(newContent),
      'branch': branch,
    };
    if (existingSha != null && existingSha.isNotEmpty) {
      body['sha'] = existingSha;
    }

    final response = await _client.put(url, body) as Map<String, dynamic>;
    final contentObj = response['content'] as Map<String, dynamic>?;
    return (contentObj?['sha'] ?? existingSha ?? '').toString();
  }
}

class GithubActionsApi {
  final GithubHttpClient _client;
  final String _token;

  const GithubActionsApi(this._client, this._token);

  Future<List<WorkflowRunModel>> fetchRuns({
    required String owner,
    required String repo,
  }) async {
    final url = GithubEndpoints.workflowRuns(owner, repo);
    final data = await _client.get(url) as Map<String, dynamic>;
    final runs = (data['workflow_runs'] as List<dynamic>? ?? []);
    return runs
        .map((e) => WorkflowRunModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> triggerBuild({
    required String owner,
    required String repo,
    required String branch,
    required String target,
  }) async {
    final url = GithubEndpoints.dispatchWorkflow(
      owner,
      repo,
      AppStrings.buildWorkflowFile,
    );
    await _client.post(url, {
      'ref': branch,
      'inputs': {'target': target},
    });
  }

  Future<List<ReleaseModel>> fetchReleases({
    required String owner,
    required String repo,
  }) async {
    final url = GithubEndpoints.releases(owner, repo);
    final data = await _client.get(url) as List<dynamic>;
    return data
        .map((e) => ReleaseModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<File> downloadAsset({
    required ReleaseAssetModel asset,
    required void Function(double progress) onProgress,
  }) async {
    final request = http.Request('GET', Uri.parse(asset.apiUrl));
    request.headers['Authorization'] = 'Bearer $_token';
    request.headers['Accept'] = 'application/octet-stream';
    request.headers['X-GitHub-Api-Version'] = '2022-11-28';

    final streamedResponse = await http.Client().send(request);
    if (streamedResponse.statusCode < 200 || streamedResponse.statusCode >= 300) {
      throw ApiException(
        'ፋይሉን ማውረድ አልተቻለም',
        statusCode: streamedResponse.statusCode,
      );
    }

    Directory saveDir;
    if (Platform.isWindows) {
      saveDir = (await getDownloadsDirectory()) ??
          await getApplicationDocumentsDirectory();
    } else {
      saveDir = await getApplicationDocumentsDirectory();
    }

    final file = File('${saveDir.path}${Platform.pathSeparator}${asset.name}');
    final sink = file.openWrite();

    final totalBytes = streamedResponse.contentLength ?? asset.sizeBytes;
    int receivedBytes = 0;

    await for (final chunk in streamedResponse.stream) {
      sink.add(chunk);
      receivedBytes += chunk.length;
      if (totalBytes > 0) {
        onProgress((receivedBytes / totalBytes).clamp(0.0, 1.0));
      }
    }

    await sink.flush();
    await sink.close();
    return file;
  }
}

// ============================================================================
// 3. REPOSITORY (ዋናው አቀናባሪ)
// ============================================================================

class OfficeRepository {
  final RepoConfigModel config;
  late final GithubTreeApi _treeApi;
  late final GithubFileApi _fileApi;
  late final GithubActionsApi _actionsApi;

  OfficeRepository({
    required String token,
    required this.config,
  }) {
    final client = GithubHttpClient(token: token);
    _treeApi = GithubTreeApi(client);
    _fileApi = GithubFileApi(client);
    _actionsApi = GithubActionsApi(client, token);
  }

  Future<List<FileNodeModel>> getProjectFiles() {
    return _treeApi.fetchFileTree(
      owner: config.owner,
      repo: config.repo,
      branch: config.branch,
    );
  }

  Future<FileContentModel> openFile(String path) {
    return _fileApi.readFile(
      owner: config.owner,
      repo: config.repo,
      branch: config.branch,
      path: path,
    );
  }

  Future<String> saveAndPushFile({
    required String path,
    required String content,
    required String commitMessage,
    String? sha,
  }) {
    return _fileApi.pushFile(
      owner: config.owner,
      repo: config.repo,
      branch: config.branch,
      path: path,
      newContent: content,
      commitMessage: commitMessage,
      existingSha: sha,
    );
  }

  Future<List<WorkflowRunModel>> getBuildRuns() {
    return _actionsApi.fetchRuns(owner: config.owner, repo: config.repo);
  }

  Future<void> startBuild(String target) {
    return _actionsApi.triggerBuild(
      owner: config.owner,
      repo: config.repo,
      branch: config.branch,
      target: target,
    );
  }

  Future<List<ReleaseModel>> getReleases() {
    return _actionsApi.fetchReleases(owner: config.owner, repo: config.repo);
  }

  Future<File> downloadReleaseAsset({
    required ReleaseAssetModel asset,
    required void Function(double progress) onProgress,
  }) {
    return _actionsApi.downloadAsset(asset: asset, onProgress: onProgress);
  }
}

import '../../core/constants/github_endpoints.dart';
import '../../core/network/github_http_client.dart';
import '../models/file_node_model.dart';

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

    // መጀመሪያ ፎልደሮችን በትክክል ለመደርደር path ርዝመት እንጠቀማለን
    final sortedItems = List<Map<String, dynamic>>.from(
      flatItems.whereType<Map<String, dynamic>>(),
    )..sort((a, b) => (a['path'] as String).compareTo(b['path'] as String));

    for (final item in sortedItems) {
      final path = item['path'] as String;
      final type = item['type'] as String; // 'tree' = folder, 'blob' = file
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
        return a.isDirectory ? -1 : 1; // ፎልደሮች ሁልጊዜ ከላይ ይሆናሉ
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
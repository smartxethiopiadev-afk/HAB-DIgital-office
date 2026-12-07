import '../../core/constants/github_endpoints.dart';
import '../../core/network/github_http_client.dart';
import '../../core/utils/base64_converter.dart';
import '../models/file_content_model.dart';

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

  /// ፋይል ለማስተካከል (Update) ወይም አዲስ ፋይል ለመፍጠር (Create)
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
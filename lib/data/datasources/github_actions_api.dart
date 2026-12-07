import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../../core/constants/app_strings.dart';
import '../../core/constants/github_endpoints.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/github_http_client.dart';
import '../models/release_asset_model.dart';
import '../models/workflow_run_model.dart';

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

  /// Build-ን በእጅ ለማስነሳት ('all', 'android_only', 'windows_only')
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

  /// የወረደውን .apk ወይም .zip ፋይል Progress እየላከ Save የሚያደርግ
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
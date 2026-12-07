class GithubEndpoints {
  GithubEndpoints._();

  static const String baseUrl = 'https://api.github.com';

  static String repoTree(String owner, String repo, String branch) =>
      '$baseUrl/repos/$owner/$repo/git/trees/$branch?recursive=1';

  static String fileContent(String owner, String repo, String path, {String? branch}) {
    final cleanPath = path.startsWith('/') ? path.substring(1) : path;
    final ref = branch != null ? '?ref=$branch' : '';
    return '$baseUrl/repos/$owner/$repo/contents/$cleanPath$ref';
  }

  static String workflowRuns(String owner, String repo) =>
      '$baseUrl/repos/$owner/$repo/actions/runs?per_page=10';

  static String dispatchWorkflow(String owner, String repo, String workflowFile) =>
      '$baseUrl/repos/$owner/$repo/actions/workflows/$workflowFile/dispatches';

  static String releases(String owner, String repo) =>
      '$baseUrl/repos/$owner/$repo/releases?per_page=5';
}
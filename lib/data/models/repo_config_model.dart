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
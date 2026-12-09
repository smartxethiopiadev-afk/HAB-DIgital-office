// Created with Virtual Office
class GithubUserModel {
  final String login;
  final String name;
  final String avatarUrl;

  const GithubUserModel({
    required this.login,
    required this.name,
    required this.avatarUrl,
  });

  factory GithubUserModel.fromJson(Map<String, dynamic> json) {
    return GithubUserModel(
      login: (json['login'] ?? '').toString(),
      name: (json['name'] ?? json['login'] ?? 'Developer').toString(),
      avatarUrl: (json['avatar_url'] ?? '').toString(),
    );
  }
}

class GithubRepoModel {
  final int id;
  final String name;
  final String fullName;
  final String ownerLogin;
  final String description;
  final String defaultBranch;
  final bool isPrivate;
  final String language;
  final int stars;
  final DateTime updatedAt;

  const GithubRepoModel({
    required this.id,
    required this.name,
    required this.fullName,
    required this.ownerLogin,
    required this.description,
    required this.defaultBranch,
    required this.isPrivate,
    required this.language,
    required this.stars,
    required this.updatedAt,
  });

  factory GithubRepoModel.fromJson(Map<String, dynamic> json) {
    final owner = (json['owner'] as Map<String, dynamic>? ?? {});
    return GithubRepoModel(
      id: (json['id'] ?? 0) as int,
      name: (json['name'] ?? '').toString(),
      fullName: (json['full_name'] ?? '').toString(),
      ownerLogin: (owner['login'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      defaultBranch: (json['default_branch'] ?? 'main').toString(),
      isPrivate: (json['private'] ?? false) as bool,
      language: (json['language'] ?? 'Code').toString(),
      stars: (json['stargazers_count'] ?? 0) as int,
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
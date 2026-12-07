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
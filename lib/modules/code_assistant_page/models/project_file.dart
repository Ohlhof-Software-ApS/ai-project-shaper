class ProjectFile {
  final String filePath;
  final String content;

  /// WP1: marks files originating from a read-only scope (e.g. cross-project
  /// context scopes). Consumed by payload builders and write policy in WP3.
  final bool isReadOnly;

  const ProjectFile({
    required this.filePath,
    required this.content,
    this.isReadOnly = false,
  });
}

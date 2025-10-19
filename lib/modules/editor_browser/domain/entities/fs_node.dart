class FsNode {
  final String path;
  final String name;
  final bool isDirectory;
  final int todoCount; // Number of lines containing //TODO or // TODO in this file or aggregated for directory

  const FsNode({
    required this.path,
    required this.name,
    required this.isDirectory,
    this.todoCount = 0,
  });
}

// lib/features/editor_browser/domain/entities/fs_node.dart
class FsNode {
  final String path;
  final String name;
  final bool isDirectory;

  const FsNode({
    required this.path,
    required this.name,
    required this.isDirectory,
  });
}

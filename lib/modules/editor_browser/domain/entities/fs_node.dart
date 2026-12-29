/// A file-system entry as shown by the editor file picker.
///
/// Shaper 2.0 / WP6: the TODO/QUESTION/PLAN marker counters are gone — the
/// picker is a plain file browser now.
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

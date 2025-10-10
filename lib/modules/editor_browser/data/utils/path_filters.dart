// file name: lib/modules/editor_browser/data/utils/path_filters.dart

/// Utilities to decide whether a filesystem path should be excluded from
/// display or processing because it represents development or metadata files.
///
/// Rules covered:
/// - Exclude any path segment that starts with '.' (e.g., .git, .vscode, .idea,
///   .DS_Store, .gitignore, etc.).
/// - Exclude common build/cache folders anywhere in the path
///   (e.g., build, .dart_tool, node_modules, .gradle, Pods, DerivedData).
/// - Exclude files that end with .lock (case-insensitive), such as pubspec.lock
///   or Podfile.lock.
/// - Exclude a few known noisy file names (case-insensitive), such as DS_Store,
///   Thumbs.db, .packages, .metadata.
class DevPathFilter {
  DevPathFilter._();

  static final Set<String> _excludedDirNames = <String>{
    // Hidden directories (covered by dot rule but left here for clarity)
    '.git', '.svn', '.hg', '.idea', '.vscode', '.dart_tool',
    // Common build/cache/vendor folders
    'build', 'node_modules', '.gradle', 'Pods', 'DerivedData',
  }.map((e) => e.toLowerCase()).toSet();

  static final Set<String> _excludedFileNames = <String>{
    'ds_store',
    'thumbs.db',
    '.packages',
    '.metadata',
  };

  /// Returns true if [path] should be excluded based on the rules above.
  /// If [isDirectory] is provided, certain rules (like excluding `build`) can be
  /// narrowed specifically to directories, but in practice we exclude them even
  /// if the type is unknown for simplicity and safety.
  static bool shouldExcludePath(String path, {bool? isDirectory}) {
    if (path.isEmpty) return false;

    final segments = _splitSegments(path);
    if (segments.isEmpty) return false;

    // Exclude anything with a hidden segment (starts with '.')
    for (final s in segments) {
      if (s.isNotEmpty && s[0] == '.') return true;
    }

    // Exclude if any segment matches common excluded directory names
    for (final s in segments) {
      if (_excludedDirNames.contains(s.toLowerCase())) return true;
    }

    // File-specific exclusions
    final nameLower = segments.last.toLowerCase();

    // .lock files (e.g., pubspec.lock, Podfile.lock)
    if (nameLower.endsWith('.lock')) return true;

    if (_excludedFileNames.contains(nameLower)) return true;

    return false;
  }

  static List<String> _splitSegments(String path) {
    // Normalize separators to '/'
    final normalized = path.replaceAll('\\', '/');
    return normalized.split('/').where((s) => s.isNotEmpty).toList(growable: false);
  }
}

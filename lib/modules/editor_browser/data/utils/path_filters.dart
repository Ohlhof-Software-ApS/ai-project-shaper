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
///
/// WP7 exception: exact FILE names registered via
/// [registerSessionAllowedFileNames] bypass the dot-prefix and noisy-name
/// exclusions for the LAST path segment only. Parent segments always follow
/// the normal rules (a Dockerfile inside .git/ or node_modules/ stays hidden),
/// dot-DIRECTORIES stay excluded, and `.lock` files can never be allowlisted.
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

  /// WP7: session-wide, additive registry of allowlisted exact file names
  /// (lowercase). Populated on every project config resolution.
  static final Set<String> _sessionAllowedFileNames = <String>{};

  /// WP7: registers file names that should stay visible despite the
  /// dot-prefix/noisy-name rules. Additive for the app session.
  static void registerSessionAllowedFileNames(Iterable<String> names) {
    for (final raw in names) {
      final n = raw.trim().toLowerCase();
      if (n.isEmpty) continue;
      if (n.endsWith('.lock')) continue; // .lock stays excluded, always
      _sessionAllowedFileNames.add(n);
    }
  }

  /// WP7: test/maintenance helper.
  static void clearSessionAllowedFileNames() => _sessionAllowedFileNames.clear();

  /// WP7: query used by helpers like the marker cleaner.
  static bool isSessionAllowedFileName(String fileName) {
    return _sessionAllowedFileNames.contains(fileName.trim().toLowerCase());
  }

  /// Returns true if [path] should be excluded based on the rules above.
  static bool shouldExcludePath(String path, {bool? isDirectory}) {
    if (path.isEmpty) return false;

    final segments = _splitSegments(path);
    if (segments.isEmpty) return false;

    // Parent segments ALWAYS follow the normal rules (never allowlisted).
    for (var i = 0; i < segments.length - 1; i++) {
      final s = segments[i];
      if (s.isNotEmpty && s[0] == '.') return true;
      if (_excludedDirNames.contains(s.toLowerCase())) return true;
    }

    final last = segments.last;
    final lastLower = last.toLowerCase();

    // WP7 allowlist exception: only for non-directory entries.
    if (isDirectory != true && _sessionAllowedFileNames.contains(lastLower) && !lastLower.endsWith('.lock')) {
      return false;
    }

    // Normal rules for the last segment.
    if (last.isNotEmpty && last[0] == '.') return true;
    if (_excludedDirNames.contains(lastLower)) return true;
    if (lastLower.endsWith('.lock')) return true;
    if (_excludedFileNames.contains(lastLower)) return true;

    return false;
  }

  static List<String> _splitSegments(String path) {
    final normalized = path.replaceAll('\\', '/');
    return normalized.split('/').where((s) => s.isNotEmpty).toList(growable: false);
  }
}

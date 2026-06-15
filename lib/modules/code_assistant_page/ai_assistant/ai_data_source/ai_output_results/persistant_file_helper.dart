import 'dart:io';

import 'package:ai_project_shaper/constants.dart';

/// Helper for all persistence-related concerns: directory resolution, timestamp
/// formatting, file/path normalization, and writing files.
class PersistantFileHelper {
  // Default path preserved from the original implementation
  static String defaultBasePath = '$currentGlobalEditorRootPath' '/ai_output';

  /// Resolves the base directory in the following priority:
  /// 1) [overridePath] if provided
  /// 2) [defaultBasePath]
  static Directory resolveBaseDir({String? overridePath}) {
    if (overridePath != null && overridePath.trim().isNotEmpty) {
      return Directory(overridePath);
    }

    return Directory(defaultBasePath);
  }

  /// Creates a timestamped directory "yyyyMMddHHmm" under the resolved base dir.
  static Future<Directory> createTimestampedOutputDirectory({
    String? basePath,
    DateTime? now,
  }) async {
    final baseDir = resolveBaseDir(overridePath: basePath);
    final ts = timestampYYYYMMddHHmmsss(now ?? DateTime.now());
    final outDir = Directory('${baseDir.path}/$ts');
    await outDir.create(recursive: true);
    return outDir;
  }

  /// Ensures a .dart extension on the last path segment (case-insensitive check).
  /// Works with relative paths that may include '/'.
  static String ensureDartExtension(String filePath) {
    final idx = filePath.lastIndexOf('/');
    final dir = idx == -1 ? '' : filePath.substring(0, idx + 1);
    final name = idx == -1 ? filePath : filePath.substring(idx + 1);
    final lower = name.toLowerCase();
    final ensured = lower.endsWith('.dart') ? name : '$name.dart';
    return '$dir$ensured';
  }

  /// Simple sanitizer for a single file name (segment). Does not permit path separators.
  static String sanitizeFileName(String name) {
    var n = name.trim();
    n = n.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    if (n.isEmpty || n == '.' || n == '..') return '';
    return n;
  }

  /// Sanitizes a relative path by cleaning each segment, while preserving '/'.
  /// Prevents path traversal by normalizing '.' and '..' to safe segment names.
  static String sanitizeRelativePath(String path) {
    final norm = path.replaceAll('\\\\', '/').replaceAll('\\', '/');
    final parts = norm.split('/');
    final cleaned = parts.map(sanitizeFileName).toList();
    // Remove potential leading empty segment created by absolute paths
    while (cleaned.isNotEmpty && cleaned.first.isEmpty) {
      cleaned.removeAt(0);
    }
    return cleaned.join('/');
  }

  /// Legacy helper used when writing into non-project `ai_output/` folders.
  ///
  /// For project-aware resolution use [ensureProjectRelative].
  static String ensureCorrectRelative(String path) {
    final startingFolder = path.endsWith('.dart') ? 'lib' : 'src';
    if (path.trim().isEmpty) return 'lib/unknown.dart';
    String p = path.trim().replaceAll('\\\\', '/').replaceAll('\\', '/');

    if (p.startsWith('$startingFolder/')) return p;

    final idx = p.indexOf('/$startingFolder/');
    if (idx >= 0) {
      return p.substring(idx + 1); // keep starting at '$startingFolder/'
    }
    final idx2 = p.indexOf('$startingFolder/');
    if (idx2 >= 0) {
      return p.substring(idx2);
    }

    if (p.startsWith('/')) p = p.substring(1);
    return '$startingFolder/$p';
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _three(int n) => n.toString().padLeft(3, '0');

  static String timestampYYYYMMddHHmmsss(DateTime dt) => '${dt.year.toString().padLeft(4, '0')}'
      '${_two(dt.month)}'
      '${_two(dt.day)}'
      '${_two(dt.hour)}'
      '${_two(dt.minute)}'
      '${_three(dt.microsecond)}';

  /// Project-aware resolver for AI-generated paths.
  ///
  /// - Accepts raw AI paths (absolute or relative).
  /// - Always returns a path *relative to* [projectRoot], without leading
  ///   separators.
  /// - Avoids creating obviously wrong lib/src prefixes for root files and
  ///   assets.
  /// - Detects a few common project layouts (Flutter vs web React/Tailwind).
  static String ensureProjectRelative(String rawPath, {required String projectRoot}) {
    final root = projectRoot.replaceAll('\\', '/').trim();
    if (root.isEmpty) {
      // Fall back to old behavior if root is not available.
      return sanitizeRelativePath(ensureCorrectRelative(rawPath));
    }

    String p = rawPath.trim();
    if (p.isEmpty) {
      return 'lib/unknown.dart';
    }

    p = p.replaceAll('\\\\', '/').replaceAll('\\', '/');

    // 1) If absolute and inside project root -> strip root prefix.
    if (_isAbsolute(p)) {
      final absNorm = File(p).absolute.path.replaceAll('\\', '/');
      final rootAbs = Directory(root).absolute.path.replaceAll('\\', '/');
      if (absNorm.startsWith(rootAbs)) {
        final rel = absNorm.substring(rootAbs.length).replaceFirst(RegExp(r'^/'), '');
        return sanitizeRelativePath(_dedupeLeadingSegments(rel, const ['lib', 'src']));
      }
      // If it's absolute but outside root, treat as filename only (root-level).
      p = _basename(p);
    }

    // From here `p` is treated as project-scoped (relative) candidate.
    final normRel = p.replaceAll('\\', '/');

    // Special rule: route markdown files without explicit folders to planning meta dir.
    final lowerNorm = normRel.toLowerCase();
    final isMarkdown =
        lowerNorm.endsWith('.md') || lowerNorm.endsWith('.markdown') || lowerNorm.endsWith('.mdown');
    if (isMarkdown) {
      final baseName = _basename(normRel);
      final lowerBase = baseName.toLowerCase();
      // Keep special markdown at root
      if (lowerBase == 'readme.md' || lowerBase == 'summary.md') {
        return sanitizeRelativePath(baseName);
      }
      // Respect explicit folders and existing meta dir
      if (normRel.contains('/')) {
        return sanitizeRelativePath(normRel);
      }
      if (normRel.startsWith('$kPlanningMetaDir/')) {
        return sanitizeRelativePath(normRel);
      }
      return sanitizeRelativePath('$kPlanningMetaDir/$baseName');
    }

    // Check for explicit test/integration_test folder paths to prevent lib/ prefixing
    // If the path looks like it belongs to test or integration_test, strip possible leading prefixes like lib/ or src/
    if (normRel.contains('/test/') ||
        normRel.contains('/integration_test/') ||
        normRel.startsWith('test/') ||
        normRel.startsWith('integration_test/')) {
      // Look for the index of test/ or integration_test/
      int testIdx = normRel.indexOf('/test/');
      if (testIdx != -1) {
        return sanitizeRelativePath(normRel.substring(testIdx + 1));
      }
      int integIdx = normRel.indexOf('/integration_test/');
      if (integIdx != -1) {
        return sanitizeRelativePath(normRel.substring(integIdx + 1));
      }
      // If it starts with them, it's fine
      if (normRel.startsWith('test/') || normRel.startsWith('integration_test/')) {
        return sanitizeRelativePath(normRel);
      }
    }

    // Early-accept if it already starts with an existing top-level folder.
    final projectKind = _detectProjectKind(root);
    final existingTop = _existingTopLevelDirs(root);

    // Known root files per project kind.
    final rootLike = <String>{
      'README.md',
      'readme.md',
      'SUMMARY.md',
      'summary.md',
      'pubspec.yaml',
      'pubspec.lock',
      'analysis_options.yaml',
      '.gitignore',
      'package.json',
      'tsconfig.json',
      'tailwind.config.js',
      'tailwind.config.cjs',
      'vite.config.js',
      'vite.config.ts',
      'next.config.js',
      'next.config.mjs',
    };

    final baseName = _basename(p);
    if (rootLike.contains(baseName)) {
      return sanitizeRelativePath(baseName);
    }

    for (final dir in existingTop) {
      if (normRel == dir || normRel.startsWith('$dir/')) {
        return sanitizeRelativePath(_dedupeLeadingSegments(normRel, const ['lib', 'src']));
      }
    }

    // Try to strip anything before lib/ or src/ if those exist in the project.
    final hasLib = existingTop.contains('lib');
    final hasSrc = existingTop.contains('src');

    if (hasLib && normRel.contains('/lib/')) {
      final idx = normRel.indexOf('/lib/');
      final rel = normRel.substring(idx + 1); // from 'lib/...'
      return sanitizeRelativePath(_dedupeLeadingSegments(rel, const ['lib', 'src']));
    }
    if (!normRel.startsWith('lib/') && hasLib && normRel.contains('lib/')) {
      final idx = normRel.indexOf('lib/');
      final rel = normRel.substring(idx);
      return sanitizeRelativePath(_dedupeLeadingSegments(rel, const ['lib', 'src']));
    }

    if (!hasLib && hasSrc) {
      if (normRel.contains('/src/')) {
        final idx = normRel.indexOf('/src/');
        final rel = normRel.substring(idx + 1);
        return sanitizeRelativePath(_dedupeLeadingSegments(rel, const ['src']));
      }
      if (normRel.contains('src/')) {
        final idx = normRel.indexOf('src/');
        final rel = normRel.substring(idx);
        return sanitizeRelativePath(_dedupeLeadingSegments(rel, const ['src']));
      }
    }

    // Framework-specific rules.
    switch (projectKind) {
      case _ProjectKind.flutterDart:
        return _resolveFlutterRelative(normRel, existingTop);
      case _ProjectKind.webReactLike:
        return _resolveWebRelative(normRel, existingTop);
      case _ProjectKind.generic:
      default:
        return _resolveGenericRelative(normRel, existingTop);
    }
  }

  /// Collapse repeated leading segments such as `lib/lib/foo.dart` -> `lib/foo.dart`.
  /// Safe to call on any relative path and preserves non-allowed segments.
  static String _dedupeLeadingSegments(String input, List<String> allowedSegments) {
    if (input.isEmpty) return input;
    final norm = input.replaceAll('\\', '/');
    final parts = norm.split('/');
    if (parts.isEmpty) return norm;

    final allowed = allowedSegments.toSet();
    final out = <String>[];

    for (final segment in parts) {
      if (out.isEmpty) {
        out.add(segment);
        continue;
      }
      final last = out.last;
      if (allowed.contains(segment) && allowed.contains(last) && segment == last) {
        // Skip duplicate consecutive allowed segments.
        continue;
      }
      out.add(segment);
    }

    // Special handling: collapse patterns like lib/src/lib/src at the very front.
    if (out.length >= 4 &&
        allowed.contains(out[0]) &&
        allowed.contains(out[1]) &&
        allowed.contains(out[2]) &&
        allowed.contains(out[3])) {
      final head = <String>[];
      final seen = <String>{};
      for (final s in out.take(4)) {
        if (!seen.contains(s)) {
          head.add(s);
          seen.add(s);
        }
      }
      head.addAll(out.skip(4));
      return head.join('/');
    }

    return out.join('/');
  }

  /// Public helper so other modules can reuse the de-duplication logic.
  static String dedupeLeadingSegments(String input, List<String> allowedSegments) =>
      _dedupeLeadingSegments(input, allowedSegments);

  static bool _isAbsolute(String p) {
    if (p.startsWith('/')) return true;
    if (RegExp(r'^[A-Za-z]:/').hasMatch(p)) return true;
    return false;
  }

  static String _basename(String p) {
    final norm = p.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    return idx == -1 ? norm : norm.substring(idx + 1);
  }

  /// Detects a basic project kind using cheap heuristics.
  static _ProjectKind _detectProjectKind(String root) {
    final rootDir = Directory(root);
    final pubspec = File('${rootDir.path}/pubspec.yaml');
    final packageJson = File('${rootDir.path}/package.json');

    if (pubspec.existsSync()) {
      return _ProjectKind.flutterDart;
    }
    if (packageJson.existsSync()) {
      return _ProjectKind.webReactLike;
    }
    return _ProjectKind.generic;
  }

  /// Returns existing top-level directory names under [root].
  ///
  /// Note: this could be cached per project root if we want to optimize many
  /// calls in one session.
  static Set<String> _existingTopLevelDirs(String root) {
    final dir = Directory(root);
    if (!dir.existsSync()) return <String>{};
    final set = <String>{};
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is Directory) {
        final name = _basename(entity.path);
        set.add(name);
      }
    }
    return set;
  }

  static String _resolveFlutterRelative(String normRel, Set<String> existingTop) {
    final lower = normRel.toLowerCase();

    // Assets and platform folders pass through untouched if folder exists.
    const assetRoots = [
      'assets',
      'web',
      'test',
      'integration_test',
      'test_driver',
      'android',
      'ios',
      'macos',
      'linux',
      'windows',
    ];

    for (final root in assetRoots) {
      if (normRel == root || normRel.startsWith('$root/')) {
        return sanitizeRelativePath(normRel);
      }
    }

    final isDart = lower.endsWith('.dart');
    if (isDart) {
      String rel = normRel;
      if (!rel.startsWith('lib/')) {
        rel = 'lib/${rel.replaceFirst(RegExp(r'^/'), '')}';
      }
      rel = _dedupeLeadingSegments(rel, const ['lib', 'src']);
      return sanitizeRelativePath(rel);
    }

    // Non-Dart files: if they start with a known top-level folder, keep as-is.
    for (final root in existingTop) {
      if (normRel == root || normRel.startsWith('$root/')) {
        return sanitizeRelativePath(normRel);
      }
    }

    // Otherwise keep at project root or relative subpath without forcing lib/src.
    return sanitizeRelativePath(normRel);
  }

  static String _resolveWebRelative(String normRel, Set<String> existingTop) {
    final lower = normRel.toLowerCase();

    const rootFiles = [
      'package.json',
      'tsconfig.json',
      'tailwind.config.js',
      'tailwind.config.cjs',
      'vite.config.js',
      'vite.config.ts',
      'next.config.js',
      'next.config.mjs',
    ];

    if (rootFiles.contains(_basename(normRel))) {
      return sanitizeRelativePath(_basename(normRel));
    }

    const allowedTops = ['src', 'public', 'assets'];
    for (final top in allowedTops) {
      if (normRel == top || normRel.startsWith('$top/')) {
        return sanitizeRelativePath(normRel);
      }
    }

    if (normRel.contains('/src/')) {
      final idx = normRel.indexOf('/src/');
      final rel = normRel.substring(idx + 1);
      return sanitizeRelativePath(rel);
    }
    if (normRel.contains('src/')) {
      final idx = normRel.indexOf('src/');
      final rel = normRel.substring(idx);
      return sanitizeRelativePath(rel);
    }

    final isTsLike =
        lower.endsWith('.js') || lower.endsWith('.jsx') || lower.endsWith('.ts') || lower.endsWith('.tsx');

    if (isTsLike) {
      final rel = 'src/${normRel.replaceFirst(RegExp(r'^/'), '')}';
      return sanitizeRelativePath(_dedupeLeadingSegments(rel, const ['src']));
    }

    return sanitizeRelativePath(normRel);
  }

  static String _resolveGenericRelative(String normRel, Set<String> existingTop) {
    // If already under an existing top-level directory, keep as-is.
    for (final top in existingTop) {
      if (normRel == top || normRel.startsWith('$top/')) {
        return sanitizeRelativePath(normRel);
      }
    }

    // Default to lib/ for Dart; otherwise keep at root.
    final lower = normRel.toLowerCase();
    if (lower.endsWith('.dart')) {
      final rel = 'lib/${normRel.replaceFirst(RegExp(r'^/'), '')}';
      return sanitizeRelativePath(_dedupeLeadingSegments(rel, const ['lib', 'src']));
    }

    return sanitizeRelativePath(normRel);
  }

  /// Convenience helper for callers (tasks, viewer, tests) that want the
  /// fully normalized project-relative path in one step.
  static String resolveProjectPath(String rawPath, {required String projectRoot}) {
    final rel = ensureProjectRelative(rawPath, projectRoot: projectRoot);
    return sanitizeRelativePath(rel);
  }

  /// Writes a file with [relativePath] (which may be a raw AI logical path)
  /// and [contents] under [dir].
  ///
  /// When [projectRoot] is non-null and non-empty, [relativePath] is first
  /// normalized via [ensureProjectRelative] for the given [projectRoot].
  /// Otherwise legacy [ensureCorrectRelative] behavior is used.
  ///
  /// Path traversal is prevented by checking that the final absolute file path
  /// starts with [dir].absolute.path.
  static Future<File> writeFile(
    Directory dir,
    String relativePath,
    String contents, {
    String? projectRoot,
  }) async {
    final String relPath;
    if (projectRoot != null && projectRoot.trim().isNotEmpty) {
      final projectRel = ensureProjectRelative(relativePath, projectRoot: projectRoot);
      relPath = sanitizeRelativePath(projectRel);
    } else {
      final libScoped = ensureCorrectRelative(relativePath);
      relPath = sanitizeRelativePath(libScoped);
    }

    final file = File('${dir.path}/$relPath').absolute;

    // Safety: prevent escaping the base directory
    final baseAbs = dir.absolute.path;
    if (!file.path.startsWith(baseAbs)) {
      throw StateError('Refusing to write outside of base directory: ${file.path}');
    }

    await file.parent.create(recursive: true);
    await file.writeAsString(contents);
    return file;
  }

  /// Returns a snake_case style folder/name from input: lower-case
  /// letters/numbers and underscores only. Multiple separators are collapsed,
  /// leading/trailing underscores removed. Ensures non-empty string.
  static String toSnakeSlug(String input) {
    var s = input.trim().toLowerCase();
    // Replace any non-alphanumeric with underscore
    s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    // Collapse multiple underscores
    s = s.replaceAll(RegExp(r'_+'), '_');
    // Trim leading/trailing underscores
    s = s.replaceAll(RegExp(r'^_+'), '').replaceAll(RegExp(r'_+\u0024'), '');
    if (s.isEmpty) return 'no_specific_style';
    return s;
  }

  /// Helper for tests and small harnesses to exercise the project-aware
  /// resolver directly.
  static String resolveForTest(String rawPath, String projectRoot) =>
      sanitizeRelativePath(ensureProjectRelative(rawPath, projectRoot: projectRoot));
}

enum _ProjectKind { flutterDart, webReactLike, generic }
//TODO In `ensureProjectRelative`: Add `/bin/`, `/tool/`, and `/example/` to the list of `stripPrefixes` (which already has `/test/` and `/integration_test/`). Also add `bin/`, `tool/`, and `example/` to the `exactStarts` list. In `_resolveFlutterRelative`: Rename `assetRoots` to `knownRoots` and add `bin`, `tool`, and `example` to it to ensure they bypass the `isDart` -> `lib/` prefix logic.

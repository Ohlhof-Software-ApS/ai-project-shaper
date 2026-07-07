import 'dart:io';

import 'package:ai_project_shaper/constants.dart';

class ScopedWritePathDecision {
  final bool isAllowed;
  final String normalizedRelativePath;
  final String reason;
  final String? matchingScopeRelPath;
  final String? matchingScopeFolderPath;

  const ScopedWritePathDecision({
    required this.isAllowed,
    required this.normalizedRelativePath,
    required this.reason,
    this.matchingScopeRelPath,
    this.matchingScopeFolderPath,
  });

  const ScopedWritePathDecision.allowed({
    required this.normalizedRelativePath,
    required this.reason,
    this.matchingScopeRelPath,
    this.matchingScopeFolderPath,
  }) : isAllowed = true;

  const ScopedWritePathDecision.blocked({
    required this.normalizedRelativePath,
    required this.reason,
    this.matchingScopeRelPath,
    this.matchingScopeFolderPath,
  }) : isAllowed = false;
}

class _StrictRelativePathResult {
  final String relativePath;
  final String? error;

  const _StrictRelativePathResult.allowed(this.relativePath) : error = null;
  const _StrictRelativePathResult.blocked(this.error) : relativePath = '';

  bool get isBlocked => error != null;
}

class PersistantFileHelper {
  static String defaultBasePath = '$currentGlobalEditorRootPath/ai_output';

  static Directory resolveBaseDir({String? overridePath}) {
    if (overridePath != null && overridePath.trim().isNotEmpty) {
      return Directory(overridePath);
    }
    return Directory(defaultBasePath);
  }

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

  static String ensureDartExtension(String filePath) {
    final idx = filePath.lastIndexOf('/');
    final dir = idx == -1 ? '' : filePath.substring(0, idx + 1);
    final name = idx == -1 ? filePath : filePath.substring(idx + 1);
    final lower = name.toLowerCase();
    final ensured = lower.endsWith('.dart') ? name : '$name.dart';
    return '$dir$ensured';
  }

  static String sanitizeFileName(String name) {
    var n = name.trim();
    n = n.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    if (n.isEmpty || n == '.' || n == '..') return '';
    return n;
  }

  static String sanitizeRelativePath(String path) {
    final norm = path.replaceAll('\\\\', '/').replaceAll('\\', '/');
    final rawParts = norm.split('/');
    final cleaned = <String>[];

    for (final raw in rawParts) {
      final part = sanitizeFileName(raw);
      if (part.isEmpty) continue;
      cleaned.add(part);
    }

    return cleaned.join('/');
  }

  static String ensureCorrectRelative(String path) {
    final startingFolder = path.endsWith('.dart') ? 'lib' : 'src';
    if (path.trim().isEmpty) return 'lib/unknown.dart';

    String p = path.trim().replaceAll('\\\\', '/').replaceAll('\\', '/');

    if (p.toLowerCase() == '_raw.json' || p.toLowerCase().endsWith('/_raw.json')) {
      if (p.startsWith('$kPlanningMetaDir/')) return sanitizeRelativePath(p);
      return '$kPlanningMetaDir/_raw.json';
    }

    if (p.startsWith('$startingFolder/')) return sanitizeRelativePath(p);

    final idx = p.indexOf('/$startingFolder/');
    if (idx >= 0) {
      return sanitizeRelativePath(p.substring(idx + 1));
    }

    final idx2 = p.indexOf('$startingFolder/');
    if (idx2 >= 0) {
      return sanitizeRelativePath(p.substring(idx2));
    }

    if (p.startsWith('/')) p = p.substring(1);
    return sanitizeRelativePath('$startingFolder/$p');
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _three(int n) => n.toString().padLeft(3, '0');

  static String timestampYYYYMMddHHmmsss(DateTime dt) => '${dt.year.toString().padLeft(4, '0')}'
      '${_two(dt.month)}${_two(dt.day)}${_two(dt.hour)}${_two(dt.minute)}${_three(dt.microsecond)}';

  /// Legacy/general resolver.
  ///
  /// Important:
  /// This method is intentionally still permissive for old/manual flows.
  /// New generated-code persistence should use [inspectStrictInsideScopes] or
  /// [tryResolveInsideScopes] instead.
  static String ensureProjectRelative(
    String rawPath, {
    required String projectRoot,
    List<String>? scopeFolderPaths,
  }) {
    final root = _normalizePath(projectRoot);
    if (root.isEmpty) {
      return sanitizeRelativePath(ensureCorrectRelative(rawPath));
    }

    String p = rawPath.trim();
    if (p.isEmpty) {
      return 'lib/unknown.dart';
    }

    p = p.replaceAll('\\\\', '/').replaceAll('\\', '/');
    if (p.startsWith('./')) {
      p = p.substring(2);
    }

    final rootNoLeading = root.startsWith('/') ? root.substring(1) : root;

    if (root.isNotEmpty && p.startsWith(root)) {
      p = p.substring(root.length);
    } else if (rootNoLeading.isNotEmpty && p.startsWith(rootNoLeading)) {
      p = p.substring(rootNoLeading.length);
    }

    while (p.startsWith('/')) {
      p = p.substring(1);
    }

    if (p.isEmpty) {
      return 'lib/unknown.dart';
    }

    if (_isAbsolute(p)) {
      p = _basename(p);
    }

    final normRel = p.replaceAll('\\', '/');
    final lowerNorm = normRel.toLowerCase();

    final isMarkdown =
        lowerNorm.endsWith('.md') || lowerNorm.endsWith('.markdown') || lowerNorm.endsWith('.mdown');

    if (isMarkdown) {
      final baseName = _basename(normRel);
      final lowerBase = baseName.toLowerCase();

      if (lowerBase == 'readme.md' || lowerBase == 'summary.md') {
        return sanitizeRelativePath(baseName);
      }

      if (normRel.startsWith('$kPlanningMetaDir/')) {
        return sanitizeRelativePath(normRel);
      }

      if (!normRel.contains('/')) {
        return sanitizeRelativePath('$kPlanningMetaDir/$baseName');
      }
    }

    if (lowerNorm == '_raw.json' || lowerNorm.endsWith('/_raw.json')) {
      if (normRel.startsWith('$kPlanningMetaDir/')) {
        return sanitizeRelativePath(normRel);
      }
      return sanitizeRelativePath('$kPlanningMetaDir/${_basename(normRel)}');
    }

    final normalizedScopes = normalizeScopeRelPaths(
      projectRoot: root,
      scopeFolderPaths: scopeFolderPaths,
      keepProjectRootScope: true,
    );

    if (normalizedScopes.isNotEmpty) {
      return _resolveToScopes(normRel, normalizedScopes);
    }

    final projectKind = _detectProjectKind(root);
    final existingTop = _existingTopLevelDirs(root);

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
    if (rootLike.contains(baseName)) return sanitizeRelativePath(baseName);

    for (final dir in existingTop) {
      if (normRel == dir || normRel.startsWith('$dir/')) {
        return sanitizeRelativePath(_dedupeLeadingSegments(normRel, const ['lib', 'src']));
      }
    }

    final hasLib = existingTop.contains('lib');
    final hasSrc = existingTop.contains('src');

    if (hasLib && normRel.contains('/lib/')) {
      final idx = normRel.indexOf('/lib/');
      return sanitizeRelativePath(_dedupeLeadingSegments(normRel.substring(idx + 1), const ['lib', 'src']));
    }

    if (!normRel.startsWith('lib/') && hasLib && normRel.contains('lib/')) {
      final idx = normRel.indexOf('lib/');
      return sanitizeRelativePath(_dedupeLeadingSegments(normRel.substring(idx), const ['lib', 'src']));
    }

    if (!hasLib && hasSrc) {
      if (normRel.contains('/src/')) {
        final idx = normRel.indexOf('/src/');
        return sanitizeRelativePath(_dedupeLeadingSegments(normRel.substring(idx + 1), const ['src']));
      }

      if (normRel.contains('src/')) {
        final idx = normRel.indexOf('src/');
        return sanitizeRelativePath(_dedupeLeadingSegments(normRel.substring(idx), const ['src']));
      }
    }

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

  /// Strict generated-code resolver.
  ///
  /// This is intentionally fail-closed:
  /// - suspicious raw paths are blocked before sanitization,
  /// - `.` / `..` / empty path segments are blocked,
  /// - absolute paths outside the project root are blocked,
  /// - the normalized path must begin with one selected scope,
  /// - suspicious nested selected-scope paths are blocked,
  /// - no fallback to first scope,
  /// - no fallback to planning-meta out-of-scope bucket.
  static ScopedWritePathDecision inspectStrictInsideScopes(
    String rawPath, {
    required String projectRoot,
    required List<String>? scopeFolderPaths,
    bool allowPlanningMetaFiles = false,
  }) {
    final root = _normalizePath(projectRoot);
    final raw = rawPath.trim();

    if (raw.isEmpty) {
      return const ScopedWritePathDecision.blocked(
        normalizedRelativePath: '',
        reason: 'Empty output file path.',
      );
    }

    final strictRel = _strictNormalizeRawToProjectRelative(
      raw,
      projectRoot: root,
    );

    if (strictRel.isBlocked) {
      return ScopedWritePathDecision.blocked(
        normalizedRelativePath: '',
        reason: strictRel.error ?? 'Output file path is unsafe.',
      );
    }

    final rel = strictRel.relativePath;

    if (rel.isEmpty) {
      return const ScopedWritePathDecision.blocked(
        normalizedRelativePath: '',
        reason: 'Output file path could not be normalized to a safe project-relative path.',
      );
    }

    if (allowPlanningMetaFiles && isPlanningMetaPath(rel)) {
      return ScopedWritePathDecision.allowed(
        normalizedRelativePath: rel,
        reason: 'Allowed planning metadata file.',
      );
    }

    final scopeRelPaths = normalizeScopeRelPaths(
      projectRoot: root,
      scopeFolderPaths: scopeFolderPaths,
      keepProjectRootScope: false,
    );

    if (scopeRelPaths.isEmpty) {
      return ScopedWritePathDecision.blocked(
        normalizedRelativePath: rel,
        reason:
            'No selected scope folders were provided. Strict generated-code writes require explicit config scopes.',
      );
    }

    final nested = nestedSelectedScopeInsideAnother(
      relPath: rel,
      selectedScopeRelPaths: scopeRelPaths,
    );

    if (nested != null) {
      return ScopedWritePathDecision.blocked(
        normalizedRelativePath: rel,
        reason:
            'Suspicious nested selected-scope path. The path appears to nest selected scope "$nested" inside another selected scope.',
      );
    }

    final matchingScopeRel = matchingScopeRelPathForRelativePath(
      rel,
      selectedScopeRelPaths: scopeRelPaths,
    );

    if (matchingScopeRel == null) {
      return ScopedWritePathDecision.blocked(
        normalizedRelativePath: rel,
        reason:
            'Output file path is outside the selected scope folders. Generated code must use an explicit path beginning with one selected scope.',
      );
    }

    final matchingScopeAbs = matchingScopeRel.isEmpty ? root : _normalizePath('$root/$matchingScopeRel');

    return ScopedWritePathDecision.allowed(
      normalizedRelativePath: rel,
      matchingScopeRelPath: matchingScopeRel,
      matchingScopeFolderPath: matchingScopeAbs,
      reason: 'Output file path is inside selected scope "$matchingScopeRel".',
    );
  }

  static String? tryResolveInsideScopes(
    String rawPath, {
    required String projectRoot,
    required List<String>? scopeFolderPaths,
    bool allowPlanningMetaFiles = false,
  }) {
    final decision = inspectStrictInsideScopes(
      rawPath,
      projectRoot: projectRoot,
      scopeFolderPaths: scopeFolderPaths,
      allowPlanningMetaFiles: allowPlanningMetaFiles,
    );

    if (!decision.isAllowed) return null;
    return decision.normalizedRelativePath;
  }

  static String? matchingScopeFolderPathForRelativePath(
    String relativePath, {
    required String projectRoot,
    required List<String>? scopeFolderPaths,
  }) {
    final root = _normalizePath(projectRoot);
    final scopeRelPaths = normalizeScopeRelPaths(
      projectRoot: root,
      scopeFolderPaths: scopeFolderPaths,
      keepProjectRootScope: true,
    );

    if (scopeRelPaths.isEmpty) return null;

    final rel = _normalizeRelative(relativePath);
    final matchingRel = matchingScopeRelPathForRelativePath(
      rel,
      selectedScopeRelPaths: scopeRelPaths,
    );

    if (matchingRel == null) return null;
    if (matchingRel.isEmpty) return root;

    return _normalizePath('$root/$matchingRel');
  }

  static String? matchingScopeRelPathForRelativePath(
    String relativePath, {
    required List<String> selectedScopeRelPaths,
  }) {
    final rel = _normalizeRelative(relativePath);

    final matches = selectedScopeRelPaths
        .map(_normalizeRelative)
        .where((s) => _isInsideScope(rel, s))
        .toList(growable: false)
      ..sort((a, b) => b.length.compareTo(a.length));

    if (matches.isEmpty) return null;
    return matches.first;
  }

  static String? nestedSelectedScopeInsideAnother({
    required String relPath,
    required List<String> selectedScopeRelPaths,
  }) {
    final rel = _normalizeRelative(relPath);
    final scopes = selectedScopeRelPaths.map(_normalizeRelative).where((s) => s.isNotEmpty).toList();

    for (final outer in scopes) {
      if (!_isInsideScope(rel, outer)) continue;

      final tail = rel == outer ? '' : rel.substring(outer.length + 1);
      if (tail.isEmpty) continue;

      for (final inner in scopes) {
        if (inner == outer) continue;

        if (tail == inner || tail.startsWith('$inner/')) {
          return inner;
        }
      }
    }

    return null;
  }

  static bool isPlanningMetaPath(String path) {
    final rel = _normalizeRelative(sanitizeRelativePath(path));
    return rel == kPlanningMetaDir || rel.startsWith('$kPlanningMetaDir/');
  }

  static bool looksLikeUnscopedResultArtifact(String path) {
    final rel = _normalizeRelative(sanitizeRelativePath(path));
    if (rel.isEmpty) return false;
    if (isPlanningMetaPath(rel)) return true;

    // Only unscoped files are considered generic result artifacts.
    if (rel.contains('/')) return false;

    final lower = rel.toLowerCase();

    if (lower == '_raw.json') return true;
    if (lower == 'image_requests.json') return true;
    if (lower == 'result.json') return true;
    if (lower == 'diagnostics.json') return true;
    if (lower == 'status_code.txt') return true;

    return lower.endsWith('.md') ||
        lower.endsWith('.markdown') ||
        lower.endsWith('.mdown') ||
        lower.endsWith('.txt');
  }

  static String resolvePlanningMetaPath(String rawPath) {
    final rel = _normalizeRelative(sanitizeRelativePath(rawPath));
    if (rel.isEmpty) return '$kPlanningMetaDir/unknown.txt';

    if (isPlanningMetaPath(rel)) return rel;

    return sanitizeRelativePath('$kPlanningMetaDir/${_basename(rel)}');
  }

  static List<String> normalizeScopeRelPaths({
    required String projectRoot,
    required List<String>? scopeFolderPaths,
    bool keepProjectRootScope = true,
  }) {
    if (scopeFolderPaths == null || scopeFolderPaths.isEmpty) return const <String>[];

    final root = _normalizePath(projectRoot);
    final out = <String>[];
    final seen = <String>{};

    for (final raw in scopeFolderPaths) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;

      var scope = trimmed.replaceAll('\\\\', '/').replaceAll('\\', '/').trim();

      if (_isAbsolute(scope)) {
        scope = _toProjectRelativePath(scope, root);
      } else {
        while (scope.startsWith('/')) {
          scope = scope.substring(1);
        }
      }

      scope = _normalizeRelative(sanitizeRelativePath(scope));

      if (scope.isEmpty && !keepProjectRootScope) continue;

      if (seen.add(scope)) {
        out.add(scope);
      }
    }

    out.sort((a, b) => b.length.compareTo(a.length));
    return out;
  }

  /// Dissects the path string by / elements and ensures it is securely nested inside one of the given scopes.
  ///
  /// Legacy behavior: this is intentionally permissive and still used by older/manual flows.
  /// New generated-code writes should use [inspectStrictInsideScopes] instead.
  static String _resolveToScopes(String normRel, List<String> scopes) {
    final parts = normRel.split('/').where((p) => p.trim().isNotEmpty).toList();

    for (final scope in scopes) {
      final scopeParts = scope.split('/').where((p) => p.trim().isNotEmpty).toList();

      if (scopeParts.isEmpty) {
        return sanitizeRelativePath(normRel);
      }

      for (int i = 0; i < parts.length; i++) {
        bool match = true;

        for (int j = 0; j < scopeParts.length; j++) {
          if (i + j >= parts.length) {
            match = false;
            break;
          }

          if (parts[i + j] != scopeParts[j]) {
            match = false;
            break;
          }
        }

        if (match) {
          final resolved = parts.sublist(i).join('/');
          return sanitizeRelativePath(resolved);
        }
      }
    }

    for (final scope in scopes) {
      final scopeParts = scope.split('/').where((p) => p.trim().isNotEmpty).toList();
      if (scopeParts.isEmpty) continue;

      for (int overlap = scopeParts.length; overlap > 0; overlap--) {
        if (parts.length >= overlap) {
          bool match = true;

          for (int k = 0; k < overlap; k++) {
            if (scopeParts[scopeParts.length - overlap + k] != parts[k]) {
              match = false;
              break;
            }
          }

          if (match) {
            final missingPrefix = scopeParts.sublist(0, scopeParts.length - overlap);
            final fullParts = [...missingPrefix, ...parts];
            return sanitizeRelativePath(fullParts.join('/'));
          }
        }
      }
    }

    if (parts.length == 1 && scopes.isNotEmpty) {
      return sanitizeRelativePath('${scopes.first}/${parts.first}');
    }

    return sanitizeRelativePath('$kPlanningMetaDir/out_of_scope/${parts.join('_')}');
  }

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
        continue;
      }

      out.add(segment);
    }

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

  static String dedupeLeadingSegments(String input, List<String> allowedSegments) {
    return _dedupeLeadingSegments(input, allowedSegments);
  }

  static bool _isAbsolute(String p) {
    if (p.startsWith('/')) return true;
    return RegExp(r'^[A-Za-z]:/').hasMatch(p);
  }

  static String _basename(String p) {
    final norm = p.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    return idx == -1 ? norm : norm.substring(idx + 1);
  }

  static _ProjectKind _detectProjectKind(String root) {
    final rootDir = Directory(root);
    final pubspec = File('${rootDir.path}/pubspec.yaml');
    final packageJson = File('${rootDir.path}/package.json');

    if (pubspec.existsSync()) return _ProjectKind.flutterDart;
    if (packageJson.existsSync()) return _ProjectKind.webReactLike;

    return _ProjectKind.generic;
  }

  static Set<String> _existingTopLevelDirs(String root) {
    final dir = Directory(root);
    if (!dir.existsSync()) return <String>{};

    final set = <String>{};
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is Directory) {
        set.add(_basename(entity.path));
      }
    }

    return set;
  }

  static String _resolveFlutterRelative(String normRel, Set<String> existingTop) {
    final lower = normRel.toLowerCase();

    const knownRoots = [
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
      'bin',
      'tool',
      'example',
    ];

    for (final root in knownRoots) {
      if (normRel == root || normRel.startsWith('$root/')) {
        return sanitizeRelativePath(normRel);
      }
    }

    final isDart = lower.endsWith('.dart');
    if (isDart) {
      String rel = normRel;
      if (!rel.startsWith('lib/')) rel = 'lib/${rel.replaceFirst(RegExp(r'^/'), '')}';
      return sanitizeRelativePath(_dedupeLeadingSegments(rel, const ['lib', 'src']));
    }

    for (final root in existingTop) {
      if (normRel == root || normRel.startsWith('$root/')) {
        return sanitizeRelativePath(normRel);
      }
    }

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
      return sanitizeRelativePath(normRel.substring(normRel.indexOf('/src/') + 1));
    }

    if (normRel.contains('src/')) {
      return sanitizeRelativePath(normRel.substring(normRel.indexOf('src/')));
    }

    final isTsLike =
        lower.endsWith('.js') || lower.endsWith('.jsx') || lower.endsWith('.ts') || lower.endsWith('.tsx');

    if (isTsLike) {
      return sanitizeRelativePath(
        _dedupeLeadingSegments('src/${normRel.replaceFirst(RegExp(r'^/'), '')}', const ['src']),
      );
    }

    return sanitizeRelativePath(normRel);
  }

  static String _resolveGenericRelative(String normRel, Set<String> existingTop) {
    for (final top in existingTop) {
      if (normRel == top || normRel.startsWith('$top/')) {
        return sanitizeRelativePath(normRel);
      }
    }

    if (normRel.toLowerCase().endsWith('.dart')) {
      return sanitizeRelativePath(
        _dedupeLeadingSegments('lib/${normRel.replaceFirst(RegExp(r'^/'), '')}', const ['lib', 'src']),
      );
    }

    return sanitizeRelativePath(normRel);
  }

  static String resolveProjectPath(
    String rawPath, {
    required String projectRoot,
    List<String>? scopeFolderPaths,
  }) {
    final rel = ensureProjectRelative(
      rawPath,
      projectRoot: projectRoot,
      scopeFolderPaths: scopeFolderPaths,
    );

    return sanitizeRelativePath(rel);
  }

  static Future<File> writeFile(
    Directory dir,
    String relativePath,
    String contents, {
    String? projectRoot,
    List<String>? scopeFolderPaths,
  }) async {
    final String relPath;

    if (projectRoot != null && projectRoot.trim().isNotEmpty) {
      final projectRel = ensureProjectRelative(
        relativePath,
        projectRoot: projectRoot,
        scopeFolderPaths: scopeFolderPaths,
      );
      relPath = sanitizeRelativePath(projectRel);
    } else {
      final libScoped = ensureCorrectRelative(relativePath);
      relPath = sanitizeRelativePath(libScoped);
    }

    return writeProjectRelativeFile(
      dir,
      relPath,
      contents,
    );
  }

  static Future<File> writeProjectRelativeFile(
    Directory dir,
    String projectRelativePath,
    String contents,
  ) async {
    final relPath = sanitizeRelativePath(projectRelativePath);

    if (relPath.trim().isEmpty) {
      throw StateError('Refusing to write empty relative path.');
    }

    final file = File('${dir.path}/$relPath').absolute;

    final baseAbs = _normalizePath(dir.absolute.path);
    final fileAbs = _normalizePath(file.path);

    if (fileAbs != baseAbs && !fileAbs.startsWith('$baseAbs/')) {
      throw StateError('Refusing to write outside of base directory: ${file.path}');
    }

    await file.parent.create(recursive: true);
    await file.writeAsString(contents);

    return file;
  }

  static String toSnakeSlug(String input) {
    var s = input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+'), '')
        .replaceAll(RegExp(r'_+\u0024'), '');

    return s.isEmpty ? 'no_specific_style' : s;
  }

  static String resolveForTest(String rawPath, String projectRoot) {
    return sanitizeRelativePath(ensureProjectRelative(rawPath, projectRoot: projectRoot));
  }

  static _StrictRelativePathResult _strictNormalizeRawToProjectRelative(
    String rawPath, {
    required String projectRoot,
  }) {
    final root = _normalizePath(projectRoot);
    var p = rawPath.trim().replaceAll('\\\\', '/').replaceAll('\\', '/');

    if (p.isEmpty) {
      return const _StrictRelativePathResult.blocked('Empty output file path.');
    }

    if (p.contains('\u0000')) {
      return const _StrictRelativePathResult.blocked('Output file path contains a NUL byte.');
    }

    if (RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*://').hasMatch(p)) {
      return const _StrictRelativePathResult.blocked('Output file path must not be a URL.');
    }

    if (p.startsWith('~')) {
      return const _StrictRelativePathResult.blocked(
          'Output file path must not use home-directory shorthand.');
    }

    while (p.startsWith('./')) {
      p = p.substring(2);
    }

    if (_isAbsolute(p)) {
      if (root.isNotEmpty && p.startsWith('$root/')) {
        p = p.substring(root.length + 1);
      } else if (root.isNotEmpty && p == root) {
        return const _StrictRelativePathResult.blocked(
            'Output file path points to the project root, not a file.');
      } else {
        return _StrictRelativePathResult.blocked(
          'Absolute output file path is outside the project root: "$rawPath".',
        );
      }
    } else if (root.isNotEmpty && p.startsWith('$root/')) {
      p = p.substring(root.length + 1);
    }

    if (p.startsWith('/')) {
      return const _StrictRelativePathResult.blocked(
        'Output file path must be project-relative or an absolute path inside the project root.',
      );
    }

    if (p.isEmpty) {
      return const _StrictRelativePathResult.blocked('Output file path resolved to an empty path.');
    }

    if (p.endsWith('/')) {
      return _StrictRelativePathResult.blocked(
        'Output file path must point to a file, not a folder: "$rawPath".',
      );
    }

    if (p.contains('//')) {
      return _StrictRelativePathResult.blocked(
        'Output file path contains repeated slash segments: "$rawPath".',
      );
    }

    final parts = p.split('/');

    for (final part in parts) {
      if (part.trim().isEmpty) {
        return _StrictRelativePathResult.blocked(
          'Output file path contains an empty path segment: "$rawPath".',
        );
      }

      if (part == '.' || part == '..') {
        return _StrictRelativePathResult.blocked(
          'Output file path must not contain "." or ".." segments: "$rawPath".',
        );
      }

      final sanitized = sanitizeFileName(part);
      if (sanitized != part) {
        return _StrictRelativePathResult.blocked(
          'Output file path contains unsupported characters in segment "$part".',
        );
      }
    }

    final rel = _normalizeRelative(p);
    if (rel.isEmpty) {
      return const _StrictRelativePathResult.blocked('Output file path resolved to an empty path.');
    }

    return _StrictRelativePathResult.allowed(rel);
  }

  static String _normalizeRawToProjectRelative(
    String rawPath, {
    required String projectRoot,
  }) {
    final root = _normalizePath(projectRoot);
    var p = rawPath.trim().replaceAll('\\\\', '/').replaceAll('\\', '/');

    if (p.startsWith('./')) {
      p = p.substring(2);
    }

    if (root.isNotEmpty && p == root) {
      p = '';
    } else if (root.isNotEmpty && p.startsWith('$root/')) {
      p = p.substring(root.length + 1);
    }

    while (p.startsWith('/')) {
      p = p.substring(1);
    }

    return _normalizeRelative(sanitizeRelativePath(p));
  }

  static String _toProjectRelativePath(String maybeAbsolutePath, String projectRoot) {
    final root = _normalizePath(projectRoot);
    var p = _normalizePath(maybeAbsolutePath);

    if (p == root) return '';
    if (p.startsWith('$root/')) {
      return p.substring(root.length + 1);
    }

    return p;
  }

  static bool _isInsideScope(String targetRelPath, String scopeRelPath) {
    final target = _normalizeRelative(targetRelPath);
    final scope = _normalizeRelative(scopeRelPath);

    if (target.isEmpty) return false;
    if (scope.isEmpty) return true;

    return target == scope || target.startsWith('$scope/');
  }

  static String _normalizeRelative(String value) {
    var v = value.replaceAll('\\\\', '/').replaceAll('\\', '/').trim();

    while (v.startsWith('/')) {
      v = v.substring(1);
    }

    while (v.endsWith('/') && v.length > 1) {
      v = v.substring(0, v.length - 1);
    }

    return v;
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\\\', '/').replaceAll('\\', '/').trim();

    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }

    return p;
  }
}

enum _ProjectKind { flutterDart, webReactLike, generic }

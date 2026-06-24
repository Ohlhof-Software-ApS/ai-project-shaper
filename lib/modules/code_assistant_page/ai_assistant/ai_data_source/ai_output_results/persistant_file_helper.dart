// lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart

import 'dart:io';
import 'package:ai_project_shaper/constants.dart';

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
    final parts = norm.split('/');
    final cleaned = parts.map(sanitizeFileName).toList();
    while (cleaned.isNotEmpty && cleaned.first.isEmpty) {
      cleaned.removeAt(0);
    }
    return cleaned.join('/');
  }

  static String ensureCorrectRelative(String path) {
    final startingFolder = path.endsWith('.dart') ? 'lib' : 'src';
    if (path.trim().isEmpty) return 'lib/unknown.dart';
    String p = path.trim().replaceAll('\\\\', '/').replaceAll('\\', '/');

    // --- NEW: Special rule for raw JSON logs in legacy paths ---
    if (p.toLowerCase() == '_raw.json' || p.toLowerCase().endsWith('/_raw.json')) {
      if (p.startsWith('$kPlanningMetaDir/')) return p;
      return '$kPlanningMetaDir/_raw.json';
    }
    // -----------------------------------------------------------

    if (p.startsWith('$startingFolder/')) return p;

    final idx = p.indexOf('/$startingFolder/');
    if (idx >= 0) {
      return p.substring(idx + 1);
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
      '${_two(dt.month)}${_two(dt.day)}${_two(dt.hour)}${_two(dt.minute)}${_three(dt.microsecond)}';

  static String ensureProjectRelative(String rawPath,
      {required String projectRoot, List<String>? scopeFolderPaths}) {
    final root = projectRoot.replaceAll('\\', '/').trim();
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

    // Safely and aggressively strip project root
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

    // Special rule: Markdown routing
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

    // --- NEW: Special rule: Raw JSON routing (Log files) ---
    if (lowerNorm == '_raw.json' || lowerNorm.endsWith('/_raw.json')) {
      if (normRel.startsWith('$kPlanningMetaDir/')) {
        return sanitizeRelativePath(normRel);
      }
      return sanitizeRelativePath('$kPlanningMetaDir/${_basename(normRel)}');
    }
    // -------------------------------------------------------

    // Determine target scopes dynamically
    List<String> normalizedScopes = [];
    if (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) {
      for (final s in scopeFolderPaths) {
        String sNorm = s.replaceAll('\\', '/');
        if (sNorm.startsWith(root)) {
          sNorm = sNorm.substring(root.length);
        }
        while (sNorm.startsWith('/')) sNorm = sNorm.substring(1);
        if (sNorm.isNotEmpty) {
          normalizedScopes.add(sNorm);
        }
      }
    }

    // 1. Strictly enforce target folder scopes
    if (normalizedScopes.isNotEmpty) {
      return _resolveToScopes(normRel, normalizedScopes);
    }

    // 2. Fallback to generic project-kind detection if no explicit scopes are given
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

  /// Dissects the path string by / elements and ensures it is securely nested inside one of the given scopes.
  static String _resolveToScopes(String normRel, List<String> scopes) {
    final parts = normRel.split('/');

    // Attempt 1: Direct match (AI hallucinated absolute path that contains the scope as a sub-chain)
    for (final scope in scopes) {
      final scopeParts = scope.split('/');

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

    // Attempt 2: Partial overlap match (AI output started right after a piece of the scope)
    for (final scope in scopes) {
      final scopeParts = scope.split('/');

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

    // Fallback: If it's a completely arbitrary folder path that isn't picked (e.g. moduleB instead of moduleA)
    // we block the overwriting functionality by dumping it securely in an out of scope bucket!
    if (parts.length == 1) {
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

  static String dedupeLeadingSegments(String input, List<String> allowedSegments) =>
      _dedupeLeadingSegments(input, allowedSegments);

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
      'example'
    ];
    for (final root in knownRoots) {
      if (normRel == root || normRel.startsWith('$root/')) return sanitizeRelativePath(normRel);
    }
    final isDart = lower.endsWith('.dart');
    if (isDart) {
      String rel = normRel;
      if (!rel.startsWith('lib/')) rel = 'lib/${rel.replaceFirst(RegExp(r'^/'), '')}';
      return sanitizeRelativePath(_dedupeLeadingSegments(rel, const ['lib', 'src']));
    }
    for (final root in existingTop) {
      if (normRel == root || normRel.startsWith('$root/')) return sanitizeRelativePath(normRel);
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
      'next.config.mjs'
    ];
    if (rootFiles.contains(_basename(normRel))) return sanitizeRelativePath(_basename(normRel));
    const allowedTops = ['src', 'public', 'assets'];
    for (final top in allowedTops) {
      if (normRel == top || normRel.startsWith('$top/')) return sanitizeRelativePath(normRel);
    }
    if (normRel.contains('/src/'))
      return sanitizeRelativePath(normRel.substring(normRel.indexOf('/src/') + 1));
    if (normRel.contains('src/')) return sanitizeRelativePath(normRel.substring(normRel.indexOf('src/')));
    final isTsLike =
        lower.endsWith('.js') || lower.endsWith('.jsx') || lower.endsWith('.ts') || lower.endsWith('.tsx');
    if (isTsLike)
      return sanitizeRelativePath(
          _dedupeLeadingSegments('src/${normRel.replaceFirst(RegExp(r'^/'), '')}', const ['src']));
    return sanitizeRelativePath(normRel);
  }

  static String _resolveGenericRelative(String normRel, Set<String> existingTop) {
    for (final top in existingTop) {
      if (normRel == top || normRel.startsWith('$top/')) return sanitizeRelativePath(normRel);
    }
    if (normRel.toLowerCase().endsWith('.dart')) {
      return sanitizeRelativePath(
          _dedupeLeadingSegments('lib/${normRel.replaceFirst(RegExp(r'^/'), '')}', const ['lib', 'src']));
    }
    return sanitizeRelativePath(normRel);
  }

  static String resolveProjectPath(String rawPath,
      {required String projectRoot, List<String>? scopeFolderPaths}) {
    final rel = ensureProjectRelative(rawPath, projectRoot: projectRoot, scopeFolderPaths: scopeFolderPaths);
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
      final projectRel =
          ensureProjectRelative(relativePath, projectRoot: projectRoot, scopeFolderPaths: scopeFolderPaths);
      relPath = sanitizeRelativePath(projectRel);
    } else {
      final libScoped = ensureCorrectRelative(relativePath);
      relPath = sanitizeRelativePath(libScoped);
    }

    final file = File('${dir.path}/$relPath').absolute;
    final baseAbs = dir.absolute.path;
    if (!file.path.startsWith(baseAbs)) {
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

  static String resolveForTest(String rawPath, String projectRoot) =>
      sanitizeRelativePath(ensureProjectRelative(rawPath, projectRoot: projectRoot));
}

enum _ProjectKind { flutterDart, webReactLike, generic }

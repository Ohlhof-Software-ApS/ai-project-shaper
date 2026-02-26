import 'dart:convert';
import 'dart:io';

class RuntimeSnapshotFileEntry {
  final String relativePath;
  final String content;

  const RuntimeSnapshotFileEntry({
    required this.relativePath,
    required this.content,
  });
}

/// Lightweight runtime snapshot builder used by exploratory QA runtime providers.
///
/// Canonical contract:
/// - deterministic per-file entries sorted by relative path
/// - one logical file entry corresponds to one payload entry
/// - OpenAI entry text format:
///   //beginning of new file. file name: <relative_path>\n\n<file content>
///
/// Both OpenAI and Gemini payloads derive from the same canonical file list so
/// provider context parity remains stable across runtime turns.
class AiRuntimeProjectSnapshotBuilder {
  AiRuntimeProjectSnapshotBuilder._();

  static const Set<String> _allowedExtensions = {
    '.dart',
    '.md',
    '.markdown',
    '.mdown',
    '.yaml',
    '.yml',
    '.json',
    '.txt',
    '.js',
    '.jsx',
    '.ts',
    '.tsx',
    '.html',
    '.css',
    '.arb',
  };

  static const Set<String> _excludedDirectoryNames = {
    '.git',
    '.svn',
    '.hg',
    '.idea',
    '.vscode',
    '.dart_tool',
    'build',
    'node_modules',
    '.gradle',
    'pods',
    'deriveddata',
    'screenshots',
    '_ai_planning_meta_files',
  };

  static const List<String> _excludedPathFragments = [
    '/integration_test/qa_runtime_reports/',
    '/screenshots/qa_runtime/',
  ];

  static const int _maxFileBytes = 512 * 1024;
  static const int _maxTotalBytes = 4 * 1024 * 1024;

  static Future<List<RuntimeSnapshotFileEntry>> buildCanonicalFileEntries({String? projectRoot}) async {
    final collected = await _collectSnapshot(projectRoot: projectRoot);
    return collected.entries;
  }

  static Future<List<Map<String, dynamic>>> buildOpenAiFileEntries({String? projectRoot}) async {
    final collected = await _collectSnapshot(projectRoot: projectRoot);

    final out = <Map<String, dynamic>>[];
    for (final entry in collected.entries) {
      out.add({
        'type': 'input_text',
        'text': '//beginning of new file. file name: ${entry.relativePath}\n\n${entry.content}',
      });
    }

    if (collected.omittedCount > 0) {
      out.add({
        'type': 'input_text',
        'text':
            '## PROJECT SNAPSHOT NOTE\nRuntime snapshot omitted ${collected.omittedCount} file(s) to stay within safe payload limits.',
      });
    }

    return out;
  }

  static Future<List<Map<String, dynamic>>> buildGeminiTextParts({String? projectRoot}) async {
    final openAi = await buildOpenAiFileEntries(projectRoot: projectRoot);
    return openAi
        .map((e) => {
              'text': (e['text'] ?? '').toString(),
            })
        .where((e) => (e['text'] ?? '').toString().trim().isNotEmpty)
        .toList(growable: false);
  }

  static Future<_CollectedSnapshot> _collectSnapshot({String? projectRoot}) async {
    final rootDir = Directory(projectRoot ?? Directory.current.path).absolute;
    if (!await rootDir.exists()) {
      return const _CollectedSnapshot(entries: <RuntimeSnapshotFileEntry>[], omittedCount: 0);
    }

    final rootPath = rootDir.path.replaceAll('\\', '/');
    final filesByRelativePath = <String, String>{};

    final stack = <Directory>[rootDir];
    final visited = <String>{};

    int runningBytes = 0;
    int omittedCount = 0;

    while (stack.isNotEmpty) {
      final dir = stack.removeLast();
      final dirPath = dir.path.replaceAll('\\', '/');
      if (!visited.add(dirPath)) continue;

      try {
        await for (final entity in dir.list(recursive: false, followLinks: false)) {
          final path = entity.path.replaceAll('\\', '/');
          final type = await FileSystemEntity.type(path, followLinks: false);

          if (type == FileSystemEntityType.directory) {
            if (_shouldExcludeDirectory(path, rootPath)) continue;
            stack.add(Directory(path));
            continue;
          }

          if (type != FileSystemEntityType.file) continue;
          if (_shouldExcludeFile(path, rootPath)) continue;
          if (!_isAllowedTextFile(path)) continue;

          final file = File(path);
          final stat = await file.stat();
          if (stat.size <= 0 || stat.size > _maxFileBytes) {
            omittedCount += 1;
            continue;
          }

          String content;
          try {
            content = await file.readAsString();
          } catch (_) {
            omittedCount += 1;
            continue;
          }

          final contentBytes = utf8.encode(content).length;
          if ((runningBytes + contentBytes) > _maxTotalBytes) {
            omittedCount += 1;
            continue;
          }

          runningBytes += contentBytes;

          final rel = _relativeToRoot(path, rootPath);
          filesByRelativePath[rel] = content;
        }
      } catch (_) {
        continue;
      }
    }

    final sortedRelativePaths = filesByRelativePath.keys.toList(growable: false)
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    final entries = sortedRelativePaths
        .map((rel) => RuntimeSnapshotFileEntry(
              relativePath: rel,
              content: filesByRelativePath[rel] ?? '',
            ))
        .toList(growable: false);

    return _CollectedSnapshot(entries: entries, omittedCount: omittedCount);
  }

  static bool _isAllowedTextFile(String filePath) {
    final lower = filePath.toLowerCase();
    final dot = lower.lastIndexOf('.');
    if (dot < 0) return false;
    final ext = lower.substring(dot);
    return _allowedExtensions.contains(ext);
  }

  static bool _shouldExcludeDirectory(String dirPath, String rootPath) {
    final rel = _relativeToRoot(dirPath, rootPath).toLowerCase();
    final segments = rel.split('/').where((e) => e.trim().isNotEmpty);

    for (final raw in segments) {
      final s = raw.trim();
      if (s.isEmpty) continue;
      if (s.startsWith('.')) return true;
      if (_excludedDirectoryNames.contains(s)) return true;
    }

    final normalized = '/${dirPath.replaceAll('\\', '/').toLowerCase()}/';
    for (final fragment in _excludedPathFragments) {
      if (normalized.contains(fragment)) return true;
    }

    return false;
  }

  static bool _shouldExcludeFile(String filePath, String rootPath) {
    final normalized = filePath.replaceAll('\\', '/');
    final lower = normalized.toLowerCase();
    final rel = _relativeToRoot(normalized, rootPath).toLowerCase();

    final name = lower.split('/').last;
    if (name.endsWith('.lock')) return true;
    if (name.startsWith('.')) return true;

    final segments = rel.split('/').where((e) => e.trim().isNotEmpty);
    for (final raw in segments) {
      final s = raw.trim().toLowerCase();
      if (s.startsWith('.')) return true;
      if (_excludedDirectoryNames.contains(s)) return true;
    }

    final wrapped = '/$lower/';
    for (final fragment in _excludedPathFragments) {
      if (wrapped.contains(fragment)) return true;
    }

    return false;
  }

  static String _relativeToRoot(String absolutePath, String rootPath) {
    final abs = absolutePath.replaceAll('\\', '/');
    final root = rootPath.replaceAll('\\', '/');

    if (abs == root) return '';
    if (abs.startsWith('$root/')) return abs.substring(root.length + 1);
    return abs;
  }
}

class _CollectedSnapshot {
  final List<RuntimeSnapshotFileEntry> entries;
  final int omittedCount;

  const _CollectedSnapshot({
    required this.entries,
    required this.omittedCount,
  });
}

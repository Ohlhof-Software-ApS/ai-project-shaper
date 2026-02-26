import 'dart:io';

/// Lightweight runtime snapshot builder used by exploratory QA runtime providers.
///
/// It walks the target project root at runtime, filters obvious dev/metadata paths,
/// reads text files safely, and emits deterministic per-file OpenAI `input_text`
/// entries in the canonical app format:
///
///   //beginning of new file. file name: <relative_path>\n\n<file content>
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
    'Pods',
    'DerivedData',
  };

  static const int _maxFileBytes = 350 * 1024;

  static Future<List<Map<String, dynamic>>> buildOpenAiFileEntries({String? projectRoot}) async {
    final rootDir = Directory(projectRoot ?? Directory.current.path).absolute;
    if (!await rootDir.exists()) return const [];

    final rootPath = rootDir.path.replaceAll('\\', '/');
    final filesByRelativePath = <String, String>{};

    final stack = <Directory>[rootDir];
    final visited = <String>{};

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
          if (_shouldExcludeFile(path)) continue;
          if (!_isAllowedTextFile(path)) continue;

          final file = File(path);
          final stat = await file.stat();
          if (stat.size <= 0 || stat.size > _maxFileBytes) continue;

          try {
            final content = await file.readAsString();
            final rel = _relativeToRoot(path, rootPath);
            filesByRelativePath[rel] = content;
          } catch (_) {
            // Skip non-text or unreadable files.
            continue;
          }
        }
      } catch (_) {
        // Directory traversal errors are non-fatal in runtime snapshots.
        continue;
      }
    }

    final sortedRelativePaths = filesByRelativePath.keys.toList(growable: false)
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return sortedRelativePaths
        .map((rel) => {
              'type': 'input_text',
              'text': '//beginning of new file. file name: $rel\n\n${filesByRelativePath[rel] ?? ''}',
            })
        .toList(growable: false);
  }

  static bool _isAllowedTextFile(String filePath) {
    final lower = filePath.toLowerCase();
    final dot = lower.lastIndexOf('.');
    if (dot < 0) return false;
    final ext = lower.substring(dot);
    return _allowedExtensions.contains(ext);
  }

  static bool _shouldExcludeDirectory(String dirPath, String rootPath) {
    final rel = _relativeToRoot(dirPath, rootPath);
    final segments = rel.split('/').where((e) => e.trim().isNotEmpty);

    for (final raw in segments) {
      final s = raw.trim();
      if (s.isEmpty) continue;
      if (s.startsWith('.')) return true;
      if (_excludedDirectoryNames.contains(s)) return true;
      if (_excludedDirectoryNames.contains(s.toLowerCase())) return true;
    }

    return false;
  }

  static bool _shouldExcludeFile(String filePath) {
    final normalized = filePath.replaceAll('\\', '/');
    final name = normalized.split('/').last.toLowerCase();

    if (name.endsWith('.lock')) return true;
    if (name.startsWith('.')) return true;

    final segments = normalized.split('/').where((e) => e.trim().isNotEmpty);
    for (final s in segments) {
      if (s.startsWith('.')) return true;
      if (_excludedDirectoryNames.contains(s) || _excludedDirectoryNames.contains(s.toLowerCase())) {
        return true;
      }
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

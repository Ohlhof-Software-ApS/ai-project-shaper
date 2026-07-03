import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';

class TaskApplyReport {
  final int appliedCount;
  final List<String> createdFiles;
  final List<String> failures; // human-readable failures
  final Map<String, List<String>> tasksPerFile; // abs path -> list of tasks added
  final String rootPath;

  const TaskApplyReport({
    required this.appliedCount,
    required this.createdFiles,
    required this.failures,
    required this.tasksPerFile,
    required this.rootPath,
  });

  String toMarkdown() {
    final sb = StringBuffer();
    sb.writeln('# Applied tasks report');
    sb.writeln();
    sb.writeln('- Applied tasks: $appliedCount');
    sb.writeln('- Created files: ${createdFiles.length}');

    if (createdFiles.isNotEmpty) {
      for (final f in createdFiles) {
        sb.writeln('  - ${_relPath(f)}');
      }
    }

    if (failures.isNotEmpty) {
      sb.writeln();
      sb.writeln('## Failures');
      for (final f in failures) {
        sb.writeln('- $f');
      }
    }

    if (tasksPerFile.isNotEmpty) {
      sb.writeln();
      sb.writeln('## Details by file');
      for (final entry in tasksPerFile.entries) {
        sb.writeln('- ${_relPath(entry.key)}');
        for (final t in entry.value) {
          sb.writeln('  - $t');
        }
      }
    }

    return sb.toString();
  }

  String _relPath(String absolute) {
    final root = rootPath.replaceAll('\\', '/');
    final a = absolute.replaceAll('\\', '/');
    if (a.startsWith('$root/')) return a.substring(root.length + 1);
    if (a == root) return '.';
    return absolute;
  }
}

/// Utility responsible for applying textual tasks as //TODO lines to project files.
///
/// Important scope behavior:
/// - Existing-file basename search is restricted to [scopeFolderPaths] when provided.
/// - New files are resolved using the same scope list.
/// - This prevents an ambiguous file label like `types.ts` from resolving to an
///   unrelated `playground/.../types.ts` outside the selected workflow scope.
class TaskApplicator {
  TaskApplicator._();

  static Future<TaskApplyReport> apply({
    required List<String> tasks,
    required List<String> fileNames,
    required String rootPath,
    List<String>? scopeFolderPaths,
  }) async {
    final createdFiles = <String>[];
    final failures = <String>[];
    final tasksPerFile = <String, List<String>>{};

    int applied = 0;
    final n = tasks.length;

    for (int i = 0; i < n; i++) {
      final taskRaw = tasks[i];
      final fileLabel = i < fileNames.length ? fileNames[i] : '';
      final task = sanitizeTask(taskRaw);

      try {
        String? targetPath = await locateFilePathSmart(
          fileLabel,
          rootPath: rootPath,
          scopeFolderPaths: scopeFolderPaths,
        );

        if (targetPath == null) {
          final logical = fileLabel.isEmpty ? 'lib/new_file.dart' : fileLabel;
          final rel = PersistantFileHelper.resolveProjectPath(
            logical,
            projectRoot: rootPath,
            scopeFolderPaths: scopeFolderPaths,
          );
          final abs = _absPath(
            rootPath,
            rel,
            scopeFolderPaths: scopeFolderPaths,
          );

          await File(abs).parent.create(recursive: true);
          await File(abs).writeAsString('');
          createdFiles.add(abs);
          targetPath = abs;
        }

        await appendTodoToFile(targetPath, task);
        tasksPerFile.putIfAbsent(targetPath, () => <String>[]).add(task);
        applied += 1;
      } catch (e) {
        failures.add('Failed to add task to "$fileLabel": $e');
      }
    }

    return TaskApplyReport(
      appliedCount: applied,
      createdFiles: createdFiles,
      failures: failures,
      tasksPerFile: tasksPerFile,
      rootPath: rootPath,
    );
  }

  static String sanitizeTask(String task) {
    return task.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static Future<void> appendTodoToFile(String absolutePath, String task) async {
    final f = File(absolutePath);
    final String existing = await f.exists() ? await f.readAsString() : '';
    final line = '//TODO ${sanitizeTask(task)}\n';
    final String updated = existing.endsWith('\n') ? existing + line : existing + '\n' + line;
    await f.writeAsString(updated);
  }

  /// Resolves [proposed] to an existing file under [rootPath].
  ///
  /// Strategy:
  /// 1. Accept an absolute path only if it exists and, when scopes are provided,
  ///    it is inside one of those scopes.
  /// 2. Normalize using the project-aware resolver and test that candidate.
  /// 3. Search by basename, but only inside selected scopes when provided.
  static Future<String?> locateFilePathSmart(
    String proposed, {
    required String rootPath,
    List<String>? scopeFolderPaths,
  }) async {
    final trimmed = proposed.trim();
    final root = rootPath.replaceAll('\\', '/');

    if (trimmed.isNotEmpty) {
      final p = trimmed.replaceAll('\\', '/');
      if (_isAbsolute(p)) {
        final f = File(p);
        if (await f.exists()) {
          if (_hasScopes(scopeFolderPaths) && !_isInsideAnyScopeAbs(p, root, scopeFolderPaths!)) {
            return null;
          }
          return f.path;
        }
      }
    }

    final logical = trimmed.isEmpty ? 'lib/main.dart' : trimmed;
    final rel = PersistantFileHelper.resolveProjectPath(
      logical,
      projectRoot: rootPath,
      scopeFolderPaths: scopeFolderPaths,
    );

    final candidate = '$root/$rel';
    if (await File(candidate).exists()) {
      if (_hasScopes(scopeFolderPaths) && !_isInsideAnyScopeAbs(candidate, root, scopeFolderPaths!)) {
        return null;
      }
      return candidate;
    }

    final baseName = _basename(rel);
    return _searchByFileName(
      root,
      baseName,
      scopeFolderPaths: scopeFolderPaths,
    );
  }

  static String _absPath(
    String root,
    String relative, {
    List<String>? scopeFolderPaths,
  }) {
    final r = root.replaceAll('\\', '/');
    final rel = PersistantFileHelper.resolveProjectPath(
      relative,
      projectRoot: root,
      scopeFolderPaths: scopeFolderPaths,
    );
    return '$r/$rel';
  }

  static String _basename(String p) {
    final norm = p.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    return idx == -1 ? norm : norm.substring(idx + 1);
  }

  static bool _isAbsolute(String p) {
    if (p.startsWith('/')) return true;
    return RegExp(r'^[A-Za-z]:/').hasMatch(p);
  }

  static bool _hasScopes(List<String>? scopeFolderPaths) {
    return scopeFolderPaths != null && scopeFolderPaths.isNotEmpty;
  }

  static Future<String?> _searchByFileName(
    String root,
    String baseName, {
    List<String>? scopeFolderPaths,
  }) async {
    try {
      final queue = <Directory>[];
      final visited = <String>{};

      final searchRoots = await _searchRoots(
        root,
        scopeFolderPaths: scopeFolderPaths,
      );

      queue.addAll(searchRoots);

      while (queue.isNotEmpty) {
        final dir = queue.removeLast();
        final dirPath = dir.path.replaceAll('\\', '/');
        if (!visited.add(dirPath)) continue;

        await for (final entity in dir.list(recursive: false, followLinks: false)) {
          final p = entity.path.replaceAll('\\', '/');
          final type = await FileSystemEntity.type(p, followLinks: false);

          if (type == FileSystemEntityType.directory) {
            if (DevPathFilter.shouldExcludePath(p, isDirectory: true)) continue;
            queue.add(Directory(p));
          } else if (type == FileSystemEntityType.file) {
            if (DevPathFilter.shouldExcludePath(p, isDirectory: false)) continue;
            if (_basename(p) == baseName) {
              return p;
            }
          }
        }
      }
    } catch (_) {}

    return null;
  }

  static Future<List<Directory>> _searchRoots(
    String root, {
    List<String>? scopeFolderPaths,
  }) async {
    final roots = <Directory>[];

    if (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) {
      for (final raw in scopeFolderPaths) {
        final abs = _scopeToAbsolute(raw, root);
        final dir = Directory(abs);
        if (await dir.exists()) {
          roots.add(dir);
        }
      }
    }

    if (roots.isEmpty) {
      roots.add(Directory(root));
    }

    return roots;
  }

  static String _scopeToAbsolute(String rawScope, String root) {
    final normalizedRoot = _normalizePath(root);
    var s = _normalizePath(rawScope);

    if (!_isAbsolute(s)) {
      s = _normalizePath('$normalizedRoot/$s');
    }

    return s;
  }

  static bool _isInsideAnyScopeAbs(
    String absolutePath,
    String root,
    List<String> scopeFolderPaths,
  ) {
    final p = _normalizePath(absolutePath);
    for (final raw in scopeFolderPaths) {
      final scopeAbs = _scopeToAbsolute(raw, root);
      if (p == scopeAbs || p.startsWith('$scopeAbs/')) {
        return true;
      }
    }
    return false;
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
//TODO Update task application so plan/review tasks are applied only inside the frozen active config folder list. Accept a `ProjectConfigSnapshot` or equivalent policy instead of manually picked `scopeFolderPaths`; restrict existing-file basename searches to configured folders; reject absolute paths outside configured folders; reject missing/bare targets that cannot be resolved explicitly inside a configured folder; and create new files only when the requested project-relative path is inside a configured folder and has an allowed extension. Remove `lib/new_file.dart`, first-scope, root, and out-of-scope fallbacks. Failure reports must say exactly which task/target was skipped and why.

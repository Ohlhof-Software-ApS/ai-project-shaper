import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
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
/// WP3 semantics:
/// - [apply]'s rootPath is the EFFECTIVE root (snapshot.effectiveRootPath).
///   For legacy configs this equals the project root (unchanged behavior).
/// - Default scopes are the snapshot's WRITE scopes only; read-only scopes
///   never receive //TODO writes.
///
/// Fail-closed behavior (unchanged):
/// - Task target file names must explicitly resolve inside selected scopes.
/// - No bare filename fallback, no first-scope fallback, no out_of_scope rerouting.
/// - Extension policy is checked against the captured snapshot.
class TaskApplicator {
  TaskApplicator._();

  static Future<TaskApplyReport> apply({
    required List<String> tasks,
    required List<String> fileNames,
    required String rootPath,
    List<String>? scopeFolderPaths,
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    final createdFiles = <String>[];
    final failures = <String>[];
    final tasksPerFile = <String, List<String>>{};

    final root = _normalizePath(rootPath);

    // WP3: default to WRITE scopes only.
    final effectiveScopeFolderPaths = scopeFolderPaths ?? configSnapshot?.activeWriteFolderAbsPaths;

    if (effectiveScopeFolderPaths == null || effectiveScopeFolderPaths.isEmpty) {
      throw const ProjectConfigException(
        'Cannot apply plan tasks because no writable config scope folders were provided. '
        'Read-only scopes never accept task writes.',
      );
    }

    int applied = 0;
    final n = tasks.length;

    for (int i = 0; i < n; i++) {
      final taskRaw = tasks[i];
      final fileLabel = i < fileNames.length ? fileNames[i] : '';
      final task = sanitizeTask(taskRaw);

      try {
        final decision = PersistantFileHelper.inspectStrictInsideScopes(
          fileLabel,
          projectRoot: root,
          scopeFolderPaths: effectiveScopeFolderPaths,
          allowPlanningMetaFiles: false,
        );

        if (!decision.isAllowed) {
          var reason = decision.reason;

          // WP3: explicit read-only feedback when the target matched a RO scope.
          if (configSnapshot != null && decision.normalizedRelativePath.trim().isNotEmpty) {
            final policy =
                configSnapshot.matchingFolderPolicyForRelativePath(decision.normalizedRelativePath);
            if (policy != null && policy.isReadOnly) {
              reason =
                  'Target is inside READ-ONLY scope "${policy.folderRelPath}"; read-only scopes never accept writes. $reason';
            }
          }

          failures.add(
            'Skipped task #${i + 1} for "$fileLabel": $reason',
          );
          continue;
        }

        final relativePath = decision.normalizedRelativePath;

        if (configSnapshot != null) {
          final allowed = await ProjectConfigProvider.isAllowedExtension(
            root,
            relativePath,
            scopeFolderPath: decision.matchingScopeFolderPath,
            snapshot: configSnapshot,
          );

          if (!allowed) {
            failures.add(
              'Skipped task #${i + 1} for "$fileLabel": extension is not allowed by captured config '
              '"${configSnapshot.configName}" for path "$relativePath".',
            );
            continue;
          }
        }

        final abs = _absProjectRelative(root, relativePath);

        if (!_isInsideAnyScopeAbs(abs, root, effectiveScopeFolderPaths)) {
          failures.add(
            'Skipped task #${i + 1} for "$fileLabel": resolved path is outside writable scope folders.',
          );
          continue;
        }

        final file = File(abs);
        if (!await file.exists()) {
          await file.parent.create(recursive: true);
          await file.writeAsString('');
          createdFiles.add(abs);
        }

        await appendTodoToFile(abs, task);
        tasksPerFile.putIfAbsent(abs, () => <String>[]).add(task);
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
      rootPath: root,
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

  /// Legacy resolver retained for older/manual code paths.
  ///
  /// Do not use this for plan-origin task application. [apply] now performs
  /// strict scope inspection directly.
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

    if (_hasScopes(scopeFolderPaths)) {
      final decision = PersistantFileHelper.inspectStrictInsideScopes(
        trimmed,
        projectRoot: root,
        scopeFolderPaths: scopeFolderPaths,
        allowPlanningMetaFiles: false,
      );

      if (!decision.isAllowed) return null;

      final candidate = '$root/${decision.normalizedRelativePath}';
      if (await File(candidate).exists()) {
        return candidate;
      }

      return null;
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

  static String _absProjectRelative(String root, String relative) {
    final r = _normalizePath(root);
    final rel = relative.replaceAll('\\', '/').trim();

    if (rel.isEmpty) {
      throw StateError('Refusing to resolve empty relative path.');
    }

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

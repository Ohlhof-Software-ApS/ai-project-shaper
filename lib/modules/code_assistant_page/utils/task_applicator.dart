import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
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
    final root = rootPath.replaceAll('\\', '/'); // Use the injected rootPath
    final a = absolute.replaceAll('\\', '/');
    if (a.startsWith(root)) return a.substring(root.length + 1);
    return absolute;
  }
}

/// Utility responsible for applying textual tasks as //TODO lines to project files.
/// It now uses framework-aware path resolution via [PersistantFileHelper.ensureProjectRelative]
/// so that Flutter root files (pubspec.yaml, assets/ etc.) are not incorrectly prefixed
/// with lib/src and web projects behave consistently.
class TaskApplicator {
  TaskApplicator._();

  static Future<TaskApplyReport> apply({
    required List<String> tasks,
    required List<String> fileNames,
    required String rootPath,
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
        String? targetPath = await locateFilePathSmart(fileLabel, rootPath: rootPath);
        if (targetPath == null) {
          // Create a new file suggestion using project-aware rules. This prevents
          // creating src/pubspec.yaml, src/assets/... etc. in Flutter projects.
          final logical = fileLabel.isEmpty ? 'lib/new_file.dart' : fileLabel;
          final rel = PersistantFileHelper.resolveProjectPath(logical, projectRoot: rootPath);
          final abs = _absPath(rootPath, rel);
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

  /// Resolves [proposed] (which may be absolute or relative and may contain
  /// lib/src/assets prefixes) to an existing file under [rootPath] using the
  /// shared project-aware resolver. If the file cannot be found, returns null.
  static Future<String?> locateFilePathSmart(String proposed, {required String rootPath}) async {
    // 1) Absolute path check first.
    if (proposed.trim().isNotEmpty) {
      final p = proposed.replaceAll('\\', '/');
      if (p.startsWith('/') || RegExp(r'^[A-Za-z]:/').hasMatch(p)) {
        final f = File(p);
        if (await f.exists()) return f.path;
      }
    }

    final root = rootPath.replaceAll('\\', '/');

    // 2) Use project-aware resolver to compute a candidate relative path.
    final logical = proposed.trim().isEmpty ? 'lib/main.dart' : proposed;
    final rel = PersistantFileHelper.resolveProjectPath(logical, projectRoot: rootPath);
    final candidate = '$root/$rel';
    if (await File(candidate).exists()) return candidate;

    // 3) Fallback: scan by basename, skipping dev/metadata paths.
    final baseName = _basename(rel);
    return _searchByFileName(root, baseName);
  }

  static String _absPath(String root, String relative) {
    final r = root.replaceAll('\\', '/');
    final rel = PersistantFileHelper.resolveProjectPath(relative, projectRoot: root);
    return '$r/$rel';
  }

  static String _basename(String p) {
    final norm = p.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    return idx == -1 ? norm : norm.substring(idx + 1);
  }

  static Future<String?> _searchByFileName(String root, String baseName) async {
    try {
      final queue = <Directory>[Directory(root)];
      final visited = <String>{};
      while (queue.isNotEmpty) {
        final dir = queue.removeLast();
        final dirPath = dir.path;
        if (!visited.add(dirPath)) continue;
        await for (final entity in dir.list(recursive: false, followLinks: false)) {
          final p = entity.path;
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
}

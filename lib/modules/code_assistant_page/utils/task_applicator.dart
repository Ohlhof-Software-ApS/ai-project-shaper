import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';

class TaskApplyReport {
  final int appliedCount;
  final List<String> createdFiles;
  final List<String> failures; // human-readable failures
  final Map<String, List<String>> tasksPerFile; // abs path -> list of tasks added

  const TaskApplyReport({
    required this.appliedCount,
    required this.createdFiles,
    required this.failures,
    required this.tasksPerFile,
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
    final root = currentGlobalEditorRootPath.replaceAll('\\', '/');
    final a = absolute.replaceAll('\\', '/');
    if (a.startsWith(root)) return a.substring(root.length + 1);
    return absolute;
  }
}

/// Utility responsible for applying textual tasks as //TODO lines to project files.
/// It attempts to map each task to the corresponding target file name.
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
          // Create a new file suggestion under lib/
          final rel = PersistantFileHelper.ensureCorrectRelative(
              fileLabel.isEmpty ? 'lib/new_file.dart' : fileLabel);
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

  static Future<String?> locateFilePathSmart(String proposed, {required String rootPath}) async {
    // Absolute path check
    if (proposed.trim().isNotEmpty) {
      final p = proposed.replaceAll('\\', '/');
      if (p.startsWith('/') || RegExp(r'^[A-Za-z]:/').hasMatch(p)) {
        final f = File(p);
        if (await f.exists()) return f.path;
      }
    }

    final root = rootPath.replaceAll('\\', '/');

    // Try direct relative lookup
    String rel = PersistantFileHelper.ensureCorrectRelative(
        proposed.trim().isEmpty ? 'lib/main.dart' : proposed);
    rel = _dedupeLibSrc(rel);
    String candidate = '$root/$rel';
    if (await File(candidate).exists()) return candidate;

    // Fallback: scan for basename
    final baseName = _basename(rel);
    return _searchByFileName(root, baseName);
  }

  static String _absPath(String root, String relative) {
    final r = root.replaceAll('\\', '/');
    final rel = PersistantFileHelper.ensureCorrectRelative(relative);
    return '$r/$rel';
  }

  static String _basename(String p) {
    final norm = p.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    return idx == -1 ? norm : norm.substring(idx + 1);
  }

  static String _dedupeLibSrc(String input) {
    final parts = input.replaceAll('\\', '/').split('/');
    final List<String> out = [];
    for (final p in parts) {
      if (out.isNotEmpty && (p == out.last) && (p == 'lib' || p == 'src')) {
        continue;
      }
      out.add(p);
    }

    for (int i = 0; i < out.length - 3; i++) {
      if (out[i] == 'lib' && out[i + 1] == 'src' && out[i + 2] == 'lib' && out[i + 3] == 'src') {
        out.removeRange(i + 2, i + 4);
        break;
      }
    }
    return out.join('/');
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

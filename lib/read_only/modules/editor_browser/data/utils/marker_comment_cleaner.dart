import 'dart:io';

import 'package:ai_project_shaper/read_only/modules/editor_browser/data/utils/path_filters.dart';
import 'package:ai_project_shaper/read_only/modules/editor_browser/data/utils/plan_detector.dart';
import 'package:ai_project_shaper/read_only/modules/editor_browser/data/utils/question_detector.dart';
import 'package:ai_project_shaper/read_only/modules/editor_browser/data/utils/todo_detector.dart';

/// Marker kinds that can be removed by [MarkerCommentCleaner].
enum MarkerKind { todo, question, plan }

/// Aggregated report for a cleanup run.
class MarkerCleanupReport {
  int filesScanned = 0;
  int filesModified = 0;
  int removedTodo = 0;
  int removedQuestion = 0;
  int removedPlan = 0;
  final List<String> errors = <String>[];

  String summary() {
    final parts = <String>[
      'Scanned: $filesScanned files',
      'Modified: $filesModified files',
      'Removed TODO: $removedTodo',
      'Removed QUESTION: $removedQuestion',
      'Removed PLAN: $removedPlan',
    ];
    if (errors.isNotEmpty) parts.add('Errors: ${errors.length}');
    return parts.join(' • ');
  }
}

/// Utility that removes full-line marker comments (// TODO, // QUESTION, // PLAN) across a project.
///
/// Notes:
/// - Only full-line single-line comments are removed. Detectors ensure the line starts with `//` or `///`
///   (ignoring leading whitespace) and contains the respective marker token followed by some content.
/// - The file traversal skips dev/metadata folders and hidden paths using [DevPathFilter.shouldExcludePath].
/// - Supported text file extensions are declared in [allowedExt].
/// - Per-file line endings (CRLF vs LF) are preserved.
class MarkerCommentCleaner {
  MarkerCommentCleaner._();

  static const List<String> allowedExt = <String>[
    '.dart',
    '.md',
    '.markdown',
    '.mdown',
    '.yaml',
    '.yml',
    '.json',
    '.js',
    '.jsx',
    '.tsx',
    '.ts',
    '.html',
    '.css'
  ];

  static Future<MarkerCleanupReport> cleanProject({
    required String rootPath,
    required Set<MarkerKind> kinds,
  }) async {
    final report = MarkerCleanupReport();
    final root = Directory(rootPath);
    if (!await root.exists()) {
      report.errors.add('Root path does not exist: $rootPath');
      return report;
    }

    final visited = <String>{};
    final stack = <Directory>[root];

    while (stack.isNotEmpty) {
      final dir = stack.removeLast();
      final dirPath = dir.path;
      if (!visited.add(dirPath)) continue;

      try {
        await for (final entity in dir.list(recursive: false, followLinks: false)) {
          final path = entity.path;
          FileSystemEntityType type;
          try {
            type = await FileSystemEntity.type(path, followLinks: false);
          } catch (_) {
            report.errors.add('Failed to inspect path: $path');
            continue;
          }

          if (type == FileSystemEntityType.directory) {
            if (!DevPathFilter.shouldExcludePath(path, isDirectory: true)) {
              stack.add(Directory(path));
            }
            continue;
          }

          if (type != FileSystemEntityType.file) continue;
          if (DevPathFilter.shouldExcludePath(path, isDirectory: false)) continue;

          final lower = path.toLowerCase();
          if (!allowedExt.any((e) => lower.endsWith(e))) continue;

          report.filesScanned += 1;
          try {
            final file = File(path);
            final content = await file.readAsString();
            final eol = content.contains('\r\n') ? '\r\n' : '\n';
            final lines = content.split(RegExp(r'\r?\n', multiLine: true));
            bool changed = false;

            int removedTodo = 0;
            int removedQuestion = 0;
            int removedPlan = 0;

            final kept = <String>[];
            for (final raw in lines) {
              final trimmedLeft = raw.replaceFirst(RegExp(r'^[ \t]*'), '');
              bool remove = false;

              if (!remove && kinds.contains(MarkerKind.todo) && TodoDetector.isTodoLine(trimmedLeft)) {
                removedTodo += 1;
                remove = true;
              }
              if (!remove &&
                  kinds.contains(MarkerKind.question) &&
                  QuestionDetector.isQuestionLine(trimmedLeft)) {
                removedQuestion += 1;
                remove = true;
              }
              if (!remove && kinds.contains(MarkerKind.plan) && PlanDetector.isPlanLine(trimmedLeft)) {
                removedPlan += 1;
                remove = true;
              }

              if (!remove) kept.add(raw);
            }

            if (removedTodo > 0 || removedQuestion > 0 || removedPlan > 0) {
              changed = true;
              report.removedTodo += removedTodo;
              report.removedQuestion += removedQuestion;
              report.removedPlan += removedPlan;
            }

            if (changed) {
              // Preserve original line endings
              final updated = kept.join(eol);
              await file.writeAsString(updated);
              report.filesModified += 1;
            }
          } catch (e) {
            report.errors.add('Failed to process file: $path -> $e');
          }
        }
      } catch (e) {
        report.errors.add('Failed to traverse directory: $dirPath -> $e');
      }
    }

    return report;
  }
}

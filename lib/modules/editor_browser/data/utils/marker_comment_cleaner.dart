import 'dart:io';

import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/plan_detector.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/question_detector.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/todo_detector.dart';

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

/// Utility that removes full-line marker comments (// TODO, // QUESTION, // PLAN).
///
/// Behavior:
/// - By default, traverses from [rootPath].
/// - If [scopeFolderPaths] is provided and non-empty, traversal is constrained
///   to those folders only (fail-safe against root-wide cleanup).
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
    List<String>? scopeFolderPaths,
  }) async {
    final report = MarkerCleanupReport();
    final root = Directory(rootPath);
    if (!await root.exists()) {
      report.errors.add('Root path does not exist: $rootPath');
      return report;
    }

    final startDirs = <Directory>[];

    if (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) {
      for (final raw in scopeFolderPaths) {
        final abs = _resolveScopePath(raw, rootPath);

        if (!_isWithinRoot(rootPath, abs)) {
          report.errors.add('Scope path is outside root and was ignored: $raw');
          continue;
        }

        final d = Directory(abs);
        if (!await d.exists()) {
          report.errors.add('Scope path does not exist and was ignored: $abs');
          continue;
        }

        startDirs.add(d);
      }

      if (startDirs.isEmpty) {
        report.errors.add('No valid scope folders available for cleanup.');
        return report;
      }
    } else {
      startDirs.add(root);
    }

    final visited = <String>{};
    final stack = <Directory>[...startDirs];

    while (stack.isNotEmpty) {
      final dir = stack.removeLast();
      final dirPath = _normalizePath(dir.path);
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

          final lower = path.toLowerCase().replaceAll('\\', '/');
          final baseName = lower.split('/').last;

          // WP7: also clean marker lines in session-allowlisted extensionless
          // files (e.g. Dockerfile) so leftover //TODO markers don't survive.
          final extAllowed = allowedExt.any((e) => lower.endsWith(e));
          if (!extAllowed && !DevPathFilter.isSessionAllowedFileName(baseName)) continue;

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

  static String _resolveScopePath(String raw, String rootPath) {
    final normalizedRoot = _normalizePath(rootPath);
    final scope = _normalizePath(raw);

    if (_isAbsolute(scope)) return scope;
    return _normalizePath('$normalizedRoot/$scope');
  }

  static bool _isWithinRoot(String rootPath, String path) {
    final root = _normalizePath(rootPath);
    final p = _normalizePath(path);

    if (p == root) return true;
    return p.startsWith('$root/');
  }

  static bool _isAbsolute(String p) {
    if (p.startsWith('/')) return true;
    return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(p);
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();

    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }

    return p;
  }
}

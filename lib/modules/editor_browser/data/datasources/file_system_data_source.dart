import 'dart:io';
import 'dart:convert';

import '../../domain/entities/fs_node.dart';
import '../utils/todo_detector.dart';
import '../utils/path_filters.dart';
import '../utils/question_detector.dart';
import '../utils/comment_markers_count.dart';
import '../utils/plan_detector.dart';

abstract class FileSystemDataSource {
  Future<List<FsNode>> listDirectory(String path);
  Future<FsNode?> getNode(String path);
}

class FileSystemDataSourceIo implements FileSystemDataSource {
  const FileSystemDataSourceIo();

  @override
  Future<FsNode?> getNode(String path) async {
    return _createNode(path);
  }

  @override
  Future<List<FsNode>> listDirectory(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) {
      return const <FsNode>[];
    }

    final List<FileSystemEntity> rawEntities = await dir.list(recursive: false, followLinks: false).toList();

    final List<FsNode> nodes = [];

    for (final entity in rawEntities) {
      final node = await _createNode(entity.path);
      if (node != null) {
        nodes.add(node);
      }
    }

    // Sort: directories first, then files; alphabetical within groups
    nodes.sort((a, b) {
      if (a.isDirectory && !b.isDirectory) return -1;
      if (!a.isDirectory && b.isDirectory) return 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return nodes;
  }

  Future<FsNode?> _createNode(String entityPath) async {
    FileSystemEntityType type;
    try {
      type = await FileSystemEntity.type(entityPath, followLinks: false);
    } catch (_) {
      return null;
    }

    if (type == FileSystemEntityType.notFound) return null;

    final isDir = type == FileSystemEntityType.directory;

    if (DevPathFilter.shouldExcludePath(entityPath, isDirectory: isDir)) {
      return null;
    }

    final name = _basename(entityPath);

    int todoCount = 0;
    int questionCount = 0;
    int planCount = 0;
    try {
      if (isDir) {
        final c = await _countMarkersInDir(entityPath);
        todoCount = c.todoCount;
        questionCount = c.questionCount;
        planCount = c.planCount;
      } else {
        final c = await _countMarkersInFile(entityPath);
        todoCount = c.todoCount;
        questionCount = c.questionCount;
        planCount = c.planCount;
      }
    } catch (_) {
      // Ignore counting errors per file/dir
      todoCount = 0;
      questionCount = 0;
      planCount = 0;
    }

    return FsNode(
      path: entityPath,
      name: name,
      isDirectory: isDir,
      todoCount: todoCount,
      questionCount: questionCount,
      planCount: planCount,
    );
  }

  // Updated to exclude common development/metadata files and folders.
  // - Any path segment that starts with '.' (e.g., .git, .vscode, .idea, .DS_Store, .gitignore)
  // - Well-known build/cache folders (e.g., build, .dart_tool, node_modules)
  // - Any file that ends with .lock (e.g., pubspec.lock, Podfile.lock)
  bool isDevMetaDataFile(String entityPath) {
    return DevPathFilter.shouldExcludePath(entityPath);
  }

  String _basename(String fullPath) {
    if (fullPath.isEmpty) return fullPath;
    final sep = Platform.pathSeparator;
    final normalized =
        fullPath.endsWith(sep) ? fullPath.substring(0, fullPath.length - sep.length) : fullPath;
    final idx = normalized.lastIndexOf(sep);
    if (idx == -1) return normalized;
    return normalized.substring(idx + sep.length);
  }

  Future<CommentMarkersCount> _countMarkersInDir(String dirPath) async {
    final root = Directory(dirPath);
    if (!await root.exists()) return const CommentMarkersCount();

    int totalTodo = 0;
    int totalQuestion = 0;
    int totalPlan = 0;
    final visited = <String>{};
    final stack = <Directory>[root];

    try {
      while (stack.isNotEmpty) {
        final current = stack.removeLast();
        final currentPath = current.path;
        if (!visited.add(currentPath)) continue;

        await for (final entity in current.list(recursive: false, followLinks: false)) {
          final entityPath = entity.path;
          FileSystemEntityType type;
          try {
            type = await FileSystemEntity.type(entityPath, followLinks: false);
          } catch (_) {
            continue; // skip unreadable entries
          }

          if (type == FileSystemEntityType.directory) {
            if (DevPathFilter.shouldExcludePath(entityPath, isDirectory: true)) {
              continue;
            }
            stack.add(Directory(entityPath));
          } else if (type == FileSystemEntityType.file) {
            if (DevPathFilter.shouldExcludePath(entityPath, isDirectory: false)) {
              continue;
            }
            final c = await _countMarkersInFile(entityPath);
            totalTodo += c.todoCount;
            totalQuestion += c.questionCount;
            totalPlan += c.planCount;
          } else {
            // Skip links and other types for safety
            continue;
          }
        }
      }
    } catch (_) {
      // ignore errors in traversal
    }

    return CommentMarkersCount(todoCount: totalTodo, questionCount: totalQuestion, planCount: totalPlan);
  }

  Future<CommentMarkersCount> _countMarkersInFile(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return const CommentMarkersCount();
      // Read as UTF8 lines; if it fails due to binary, catch and return 0.
      final stream = file.openRead().transform(utf8.decoder).transform(const LineSplitter());
      int todo = 0;
      int question = 0;
      int plan = 0;
      await for (final line in stream) {
        if (TodoDetector.isTodoLine(line)) {
          todo += 1;
          continue; // likely mutually exclusive per line
        }
        if (QuestionDetector.isQuestionLine(line)) {
          question += 1;
          continue;
        }
        if (PlanDetector.isPlanLine(line)) {
          plan += 1;
        }
      }
      return CommentMarkersCount(todoCount: todo, questionCount: question, planCount: plan);
    } catch (_) {
      return const CommentMarkersCount();
    }
  }
}

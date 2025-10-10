// file name: lib/modules/editor_browser/data/datasources/file_system_data_source.dart

import 'dart:io';
import 'dart:convert';

import '../../domain/entities/fs_node.dart';
import '../utils/todo_detector.dart';
import '../utils/path_filters.dart';

abstract class FileSystemDataSource {
  Future<List<FsNode>> listDirectory(String path);
}

class FileSystemDataSourceIo implements FileSystemDataSource {
  const FileSystemDataSourceIo();

  @override
  Future<List<FsNode>> listDirectory(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) {
      return const <FsNode>[];
    }

    final List<FileSystemEntity> rawEntities =
        await dir.list(recursive: false, followLinks: false).toList();

    final List<FsNode> nodes = [];

    for (final entity in rawEntities) {
      final entityPath = entity.path;

      // Determine type first, then apply exclusion rules with knowledge of file/dir.
      final type = await FileSystemEntity.type(entityPath, followLinks: false);
      final isDir = type == FileSystemEntityType.directory;

      if (DevPathFilter.shouldExcludePath(entityPath, isDirectory: isDir)) {
        continue;
      }

      final name = _basename(entityPath);

      int todoCount = 0;
      try {
        if (isDir) {
          todoCount = await _countTodosInDir(entityPath);
        } else {
          todoCount = await _countTodosInFile(entityPath);
        }
      } catch (_) {
        // Ignore counting errors per file/dir
        todoCount = 0;
      }

      nodes.add(
        FsNode(path: entityPath, name: name, isDirectory: isDir, todoCount: todoCount),
      );
    }

    // Sort: directories first, then files; alphabetical within groups
    nodes.sort((a, b) {
      if (a.isDirectory && !b.isDirectory) return -1;
      if (!a.isDirectory && b.isDirectory) return 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return nodes;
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

  Future<int> _countTodosInDir(String dirPath) async {
    final root = Directory(dirPath);
    if (!await root.exists()) return 0;

    int total = 0;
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
            total += await _countTodosInFile(entityPath);
          } else {
            // Skip links and other types for safety
            continue;
          }
        }
      }
    } catch (_) {
      // ignore errors in traversal
    }

    return total;
  }

  Future<int> _countTodosInFile(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return 0;
      // Read as UTF8 lines; if it fails due to binary, catch and return 0.
      final stream = file.openRead().transform(utf8.decoder).transform(const LineSplitter());
      int count = 0;
      await for (final line in stream) {
        if (TodoDetector.isTodoLine(line)) {
          count += 1;
        }
      }
      return count;
    } catch (_) {
      return 0;
    }
  }
}

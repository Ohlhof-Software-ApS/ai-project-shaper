// file name: lib/modules/editor_browser/data/datasources/file_system_data_source.dart

import 'dart:io';
import 'dart:convert';

import '../../domain/entities/fs_node.dart';
import '../utils/todo_detector.dart';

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

    final List<FileSystemEntity> rawEntities = await dir.list(recursive: false, followLinks: false).toList();

    final List<FsNode> nodes = [];

    for (final entity in rawEntities) {
      final entityPath = entity.path;
      var skipFile = isDevMetaDataFile(entityPath);
      if (skipFile) {
        continue;
      }
      final type = await FileSystemEntity.type(entityPath, followLinks: false);
      final isDir = type == FileSystemEntityType.directory;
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

  //TODO update check for development files to include a whole bunch of files and whole folders to exclude. Like any file or folder starting with '.' like .vscode or .gitignore and the build folder as well as all files with .lock like pubspec.lock or podfile.lock (not sure if uppercase for ios or not)

  bool isDevMetaDataFile(String entityPath) {
    return entityPath.toLowerCase().contains(
          'DS_STORE'.toLowerCase(),
        );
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
    final dir = Directory(dirPath);
    if (!await dir.exists()) return 0;
    int total = 0;
    try {
      final entities = await dir.list(recursive: true, followLinks: false).toList();
      for (final e in entities) {
        if (e is File) {
          final p = e.path;
          if (isDevMetaDataFile(p)) continue;
          total += await _countTodosInFile(p);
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
        // Only count lines that begin with a comment (//, ///, etc.) followed by an uppercase TODO
        // with at least some message text afterwards. Lines with inline code before // are ignored.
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

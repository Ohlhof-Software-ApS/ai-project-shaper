import 'dart:io';

import '../../domain/entities/fs_node.dart';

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
      nodes.add(
        FsNode(path: entityPath, name: name, isDirectory: isDir),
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
}

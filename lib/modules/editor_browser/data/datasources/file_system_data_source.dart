import 'dart:io';

import '../../domain/entities/fs_node.dart';
import '../utils/path_filters.dart';

abstract class FileSystemDataSource {
  Future<List<FsNode>> listDirectory(String path);
  Future<FsNode?> getNode(String path);
}

/// Plain directory listing with the dev/meta path filter applied.
/// Directories first, then files; alphabetical within groups.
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

    final nodes = <FsNode>[];

    for (final entity in rawEntities) {
      final node = await _createNode(entity.path);
      if (node != null) {
        nodes.add(node);
      }
    }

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

    return FsNode(
      path: entityPath,
      name: _basename(entityPath),
      isDirectory: isDir,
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

import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';

/// Shared, testable path resolver for JobResultViewer and related flows.
///
/// Important scope behavior:
/// - If [scopeFolderPaths] are provided, path resolution is strict.
/// - Existing absolute paths outside selected scopes are rejected.
/// - Bare filename fallback is disabled when scopes are present.
/// - This avoids false matches like resolving a plan task for `types.ts` into
///   an unrelated `playground/.../types.ts`.
class JobPathResolver {
  final String projectRoot;
  final List<String>? scopeFolderPaths;

  JobPathResolver(this.projectRoot, {this.scopeFolderPaths});

  Future<String?> locateFilePathSmart(String proposed) async {
    final trimmed = proposed.trim();
    final root = projectRoot.replaceAll('\\', '/');

    if (_hasScopes) {
      if (trimmed.isEmpty) return null;

      final p = trimmed.replaceAll('\\', '/');

      if (_isAbsolute(p)) {
        final f = File(p);
        if (await f.exists() && _isInsideAnyScopeAbs(p)) {
          return f.path;
        }
      }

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

    if (trimmed.isNotEmpty) {
      final p = trimmed.replaceAll('\\', '/');
      if (_isAbsolute(p)) {
        final f = File(p);
        if (await f.exists()) {
          return f.path;
        }
      }
    }

    final logical = trimmed.isNotEmpty ? trimmed : 'lib/main.dart';
    final rel = PersistantFileHelper.resolveProjectPath(
      logical,
      projectRoot: root,
      scopeFolderPaths: scopeFolderPaths,
    );

    final candidate = '$root/$rel';
    if (await File(candidate).exists()) {
      return candidate;
    }

    final baseName = _basename(rel);
    return _searchByFileName(baseName);
  }

  String absPath(String relative) {
    final root = projectRoot.replaceAll('\\', '/');

    if (_hasScopes) {
      final decision = PersistantFileHelper.inspectStrictInsideScopes(
        relative,
        projectRoot: root,
        scopeFolderPaths: scopeFolderPaths,
        allowPlanningMetaFiles: false,
      );

      if (!decision.isAllowed) {
        throw StateError('Path is outside selected scopes: ${decision.reason}');
      }

      return '$root/${decision.normalizedRelativePath}';
    }

    final rel = PersistantFileHelper.resolveProjectPath(
      relative,
      projectRoot: root,
      scopeFolderPaths: scopeFolderPaths,
    );

    return '$root/$rel';
  }

  bool get _hasScopes => scopeFolderPaths != null && scopeFolderPaths!.isNotEmpty;

  bool _isAbsolute(String p) {
    if (p.startsWith('/')) return true;
    return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(p);
  }

  String _basename(String p) {
    final norm = p.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    return idx == -1 ? norm : norm.substring(idx + 1);
  }

  Future<String?> _searchByFileName(String baseName) async {
    try {
      final queue = <Directory>[];
      final visited = <String>{};

      final roots = await _searchRoots();
      queue.addAll(roots);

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
    } catch (_) {
      // Swallow traversal errors; caller will treat as not found.
    }

    return null;
  }

  Future<List<Directory>> _searchRoots() async {
    final roots = <Directory>[];
    final root = projectRoot.replaceAll('\\', '/');

    if (_hasScopes) {
      for (final raw in scopeFolderPaths!) {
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

  String _scopeToAbsolute(String rawScope, String root) {
    final normalizedRoot = _normalizePath(root);
    var s = _normalizePath(rawScope);

    if (!_isAbsolute(s)) {
      s = _normalizePath('$normalizedRoot/$s');
    }

    return s;
  }

  bool _isInsideAnyScopeAbs(String absolutePath) {
    if (!_hasScopes) return true;

    final root = projectRoot.replaceAll('\\', '/');
    final p = _normalizePath(absolutePath);

    for (final raw in scopeFolderPaths!) {
      final scopeAbs = _scopeToAbsolute(raw, root);
      if (p == scopeAbs || p.startsWith('$scopeAbs/')) {
        return true;
      }
    }

    return false;
  }

  String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}

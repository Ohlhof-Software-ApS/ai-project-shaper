import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';

/// Shared, testable path resolver for JobResultViewer and related flows.
///
/// Behavior mirrors the inline helpers that previously lived inside
/// JobResultViewer:
/// - Accepts absolute or relative paths.
/// - Uses PersistantFileHelper.resolveProjectPath for project-aware
///   normalization (Flutter vs web, root configs, assets, Dart under lib/).
/// - Falls back to a basename scan across the project, skipping
///   dev/metadata paths via DevPathFilter.
class JobPathResolver {
// Inside JobPathResolver constructor/fields:
  final String projectRoot;
  final List<String>? scopeFolderPaths;

  JobPathResolver(this.projectRoot, {this.scopeFolderPaths});

  /// Locate a file in [projectRoot] using a "smart" strategy:
  ///
  /// 1. If [proposed] is an absolute path inside the project and exists,
  ///    return it as-is.
  /// 2. Otherwise, normalize [proposed] into a project-relative path using
  ///    [PersistantFileHelper.resolveProjectPath] and test that candidate
  ///    under [projectRoot].
  /// 3. If still not found, search by basename across the project tree,
  ///    skipping dev/metadata folders.
  Future<String?> locateFilePathSmart(String proposed) async {
    final trimmed = proposed.trim();

    // 1) Accept absolute paths directly if they exist.
    if (trimmed.isNotEmpty) {
      final p = trimmed.replaceAll('\\', '/');
      if (_isAbsolute(p)) {
        final f = File(p);
        if (await f.exists()) return f.path;
      }
    }

    final root = projectRoot.replaceAll('\\', '/');

    // 2) Normalize using shared project-aware resolver.
    final logical = trimmed.isNotEmpty ? trimmed : 'lib/main.dart';
    final rel = PersistantFileHelper.resolveProjectPath(logical,
        projectRoot: root, scopeFolderPaths: scopeFolderPaths);
    final candidate = '$root/$rel';
    if (await File(candidate).exists()) return candidate;

    // 3) Basename scan, excluding dev/metadata locations.
    final baseName = _basename(rel);
    return _searchByFileName(root, baseName);
  }

  /// Returns an absolute path inside [projectRoot] for the given [relative]
  /// logical path, applying the same project-aware normalization as
  /// [locateFilePathSmart].
  String absPath(String relative) {
    final root = projectRoot.replaceAll('\\', '/');
    final rel = PersistantFileHelper.resolveProjectPath(relative,
        projectRoot: root, scopeFolderPaths: scopeFolderPaths);
    return '$root/$rel';
  }

  bool _isAbsolute(String p) {
    if (p.startsWith('/')) return true;
    // Windows drive letter pattern, e.g. C:/...
    return RegExp(r'^[A-Za-z]:/').hasMatch(p);
  }

  String _basename(String p) {
    final norm = p.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    return idx == -1 ? norm : norm.substring(idx + 1);
  }

  Future<String?> _searchByFileName(String root, String baseName) async {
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
    } catch (_) {
      // Swallow traversal errors; caller will treat as not found.
    }
    return null;
  }
}

import 'dart:async';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/file_path_comment_line_cleaner.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';

/// Utility: produce a single string snapshot of a project suitable for prompting.
/// - Traverses [rootPath] (defaults to currentGlobalEditorRootPath)
/// - Skips development/metadata via DevPathFilter
/// - Includes files with extensions allowed by scoped config
/// - For each file: removes header lines that reference the file path when commented
///   and prepends a header marker used elsewhere in the app.
class ProjectSnapshotBuilder {
  ProjectSnapshotBuilder._();

  static Future<Directory?> _resolveCoreDirectory(
    String base, {
    String? scopeFolderPath,
  }) async {
    try {
      final resolved = await ProjectConfigProvider.getCoreProjectFolderPath(
        base,
        scopeFolderPath: scopeFolderPath,
      );
      final coreDir = Directory(resolved);
      if (await coreDir.exists()) return coreDir;
    } catch (_) {
      // ignore and fallback to root below
    }

    final rootDir = Directory(base);
    if (await rootDir.exists()) return rootDir;

    return null;
  }

  static Future<List<ProjectFile>> buildStructuredCoreSnapshot({
    String? rootPath,
    String? explicitCorePath,
    String? scopeFolderPath,
  }) async {
    final base = (rootPath ?? currentGlobalEditorRootPath).replaceAll('\\', '/');
    final files = <ProjectFile>[];

    Directory? coreDir;
    final explicit = (explicitCorePath ?? '').trim();
    if (explicit.isNotEmpty) {
      final abs = _isAbsolutePath(explicit) ? explicit : '$base/$explicit';
      coreDir = Directory(abs);
      if (!await coreDir.exists()) {
        return files;
      }
    } else {
      coreDir = await _resolveCoreDirectory(
        base,
        scopeFolderPath: scopeFolderPath,
      );
      if (coreDir == null) {
        return files;
      }
    }

    final visited = <String>{};
    final dirs = <Directory>[coreDir];

    while (dirs.isNotEmpty) {
      final dir = dirs.removeLast();
      final dirPath = dir.path;
      if (!visited.add(dirPath)) continue;

      try {
        await for (final entity in dir.list(recursive: false, followLinks: false)) {
          final path = entity.path;
          FileSystemEntityType type;
          try {
            type = await FileSystemEntity.type(path, followLinks: false);
          } catch (_) {
            continue;
          }

          if (type == FileSystemEntityType.directory) {
            if (!DevPathFilter.shouldExcludePath(path, isDirectory: true)) {
              dirs.add(Directory(path));
            }
            continue;
          }
          if (type != FileSystemEntityType.file) continue;
          if (DevPathFilter.shouldExcludePath(path, isDirectory: false)) continue;

          bool allowedFileExtension = true;
          try {
            allowedFileExtension = await ProjectConfigProvider.isAllowedExtension(
              base,
              path,
              scopeFolderPath: scopeFolderPath,
            );
          } catch (_) {
            allowedFileExtension = true; // legacy compatibility fallback
          }
          if (!allowedFileExtension) continue;

          try {
            final file = File(path);
            final raw = await file.readAsString();
            final cleaned = FilePathCommentLineCleaner.removeLinesWithFilePathComments(raw, path);
            files.add(ProjectFile(filePath: path, content: cleaned));
          } catch (_) {
            // Skip unreadable files (binary or encoding issues)
          }
        }
      } catch (_) {
        // ignore folder read errors
      }
    }

    return files;
  }

  /// Scans the {rootPath}/assets directory recursively.
  /// Excludes any folder named 'generated' but explicitly includes 'generated_in_flow'.
  /// Returns a formatted string listing existing assets.
  static Future<String> buildAssetListSnapshot({required String rootPath, String? header}) async {
    final base = rootPath.replaceAll('\\', '/');
    final assetsDir = Directory('$base/assets');

    if (!await assetsDir.exists()) return '';

    final buffer = StringBuffer();
    final List<String> assetFiles = [];
    final visited = <String>{};
    final dirs = <Directory>[assetsDir];

    while (dirs.isNotEmpty) {
      final dir = dirs.removeLast();
      final dirPath = dir.path;
      if (!visited.add(dirPath)) continue;

      final dirName = dir.path.split(Platform.pathSeparator).last;
      // Exclude 'generated', but allow 'generated_in_flow' or others.
      // 'generated' usually contains bulk output that we might not want to re-feed as context,
      // whereas 'generated_in_flow' contains assets specifically made for the current task.
      if (dirName == 'generated') continue;

      try {
        await for (final entity in dir.list(recursive: false, followLinks: false)) {
          final path = entity.path;
          final type = await FileSystemEntity.type(path, followLinks: false);
          if (type == FileSystemEntityType.directory) {
            if (!DevPathFilter.shouldExcludePath(path, isDirectory: true)) {
              dirs.add(Directory(path));
            }
            continue;
          }
          if (type != FileSystemEntityType.file) continue;
          if (DevPathFilter.shouldExcludePath(path, isDirectory: false)) continue;

          // Calculate relative path for display
          String relPath = path.replaceAll('\\', '/');
          if (relPath.startsWith('$base/')) {
            relPath = relPath.substring(base.length + 1);
          }
          assetFiles.add(relPath);
        }
      } catch (_) {
        // ignore
      }
    }

    if (assetFiles.isEmpty) return '';

    // Sort for consistency
    assetFiles.sort();

    buffer.writeln(header ??
        'LIST OF ALREADY EXISTING ASSETS. These do not need to be re-generated, UNLESS they explicitly are tasked to be re-done:');
    for (final f in assetFiles) {
      buffer.writeln(' - $f');
    }

    print('asset list debug: $buffer');

    return buffer.toString();
  }

  static bool _isAbsolutePath(String p) {
    if (p.startsWith('/')) return true;
    return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(p);
  }
}
//TODO Modify `buildAssetListSnapshot` to recursively traverse the entire `rootPath` (using `Directory(base)` and skipping directories flagged by `DevPathFilter.shouldExcludePath`). Collect all files that possess a standard image extension ('.png', '.jpg', '.jpeg', '.webp', '.gif', '.svg', '.ico') OR are located anywhere inside a folder named 'assets', 'asset', 'images', 'image', or 'public'. Return the formatted list string. Add a private helper `static String _extensionOf(String path)` to extract extensions safely.

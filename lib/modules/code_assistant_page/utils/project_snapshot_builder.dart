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

  /// Scans the {rootPath} directory recursively.
  /// Collects any files that have a standard image extension or live inside
  /// an 'assets', 'asset', 'images', 'image', or 'public' folder.
  /// Excludes any folder named 'generated' but explicitly includes 'generated_in_flow'.
  /// Returns a formatted string listing existing assets.
  static Future<String> buildAssetListSnapshot({required String rootPath, String? header}) async {
    final base = rootPath.replaceAll('\\', '/');
    final rootDir = Directory(base);

    if (!await rootDir.exists()) return '';

    final buffer = StringBuffer();
    final List<String> assetFiles = [];
    final visited = <String>{};
    final dirs = <Directory>[rootDir];

    final validExtensions = {'.png', '.jpg', '.jpeg', '.webp', '.gif', '.svg', '.ico'};
    final validFolders = {'assets', 'asset', 'images', 'image', 'public'};

    while (dirs.isNotEmpty) {
      final dir = dirs.removeLast();
      final dirPath = dir.path;
      if (!visited.add(dirPath)) continue;

      final dirName = dir.path.split(Platform.pathSeparator).last.toLowerCase();
      // Exclude 'generated' but allow 'generated_in_flow'. We also need to check DevPathFilter inside loop.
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

          // Check if valid image extension
          final ext = _extensionOf(path).toLowerCase();
          bool isAsset = validExtensions.contains(ext);

          // OR if inside valid folder
          if (!isAsset) {
            final normalizedPath = path.replaceAll('\\', '/').toLowerCase();
            final segments = normalizedPath.split('/');
            for (final folder in validFolders) {
              if (segments.contains(folder)) {
                isAsset = true;
                break;
              }
            }
          }

          if (isAsset) {
            String relPath = path.replaceAll('\\', '/');
            if (relPath.startsWith('$base/')) {
              relPath = relPath.substring(base.length + 1);
            }
            assetFiles.add(relPath);
          }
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

  static String _extensionOf(String path) {
    final slash = path.replaceAll('\\', '/').lastIndexOf('/');
    final name = slash == -1 ? path : path.substring(slash + 1);
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return '';
    return name.substring(dot);
  }

  static bool _isAbsolutePath(String p) {
    if (p.startsWith('/')) return true;
    return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(p);
  }
}
//TODO Update `buildStructuredCoreSnapshot` method signature to accept `List<String>? scopeFolderPaths` instead of `String? explicitCorePath` and `String? scopeFolderPath`. Change the directory collection logic: - If `scopeFolderPaths` is provided and not empty, iterate through it and add each valid absolute directory to `dirs`. - Else, fallback to `_resolveCoreDirectory` (passing `scopeFolderPath: null`) and add it to `dirs`.
//TODO Update `buildStructuredCoreSnapshot` method signature to accept `List<String>? scopeFolderPaths` instead of `String? explicitCorePath` and `String? scopeFolderPath`. Change the directory collection logic: If `scopeFolderPaths` is provided and not empty, iterate through it and add each valid absolute directory to `dirs`. Else, fallback to `_resolveCoreDirectory` (passing `scopeFolderPath: null`) and add it to `dirs`. Use `scopeFolderPaths?.isNotEmpty == true ? scopeFolderPaths!.first : null` as the `scopeFolderPath` param for `ProjectConfigProvider.isAllowedExtension`.

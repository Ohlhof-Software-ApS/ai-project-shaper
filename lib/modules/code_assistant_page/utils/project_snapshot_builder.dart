import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/file_path_comment_line_cleaner.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';

/// Utility: produce a single string snapshot of a project suitable for prompting.
/// - Traverses [rootPath] (defaults to currentGlobalEditorRootPath)
/// - Skips development/metadata via DevPathFilter
/// - Includes files with extensions: .dart, .md, .yaml, .yml, .json
/// - For each file: removes header lines that reference the file path when commented
///   and prepends a header marker used elsewhere in the app.
class ProjectSnapshotBuilder {
  ProjectSnapshotBuilder._();

  static Future<String> buildWholeCoreProjectFolderSnapshot({String? rootPath}) async {
    final base = (rootPath ?? currentGlobalEditorRootPath).replaceAll('\\', '/');
    final coreProjectFolder = await ProjectConfigProvider.getCoreProjectFolderPath(base);
    final buffer = StringBuffer();

    final visited = <String>{};
    final dirs = <Directory>[Directory(coreProjectFolder)];

    while (dirs.isNotEmpty) {
      final dir = dirs.removeLast();
      final dirPath = dir.path;
      if (!visited.add(dirPath)) continue;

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
          final allowedFileExtension = await ProjectConfigProvider.isAllowedExtension(base, path);
          if (!allowedFileExtension) continue;

          try {
            final file = File(path);
            final raw = await file.readAsString();
            final cleaned = FilePathCommentLineCleaner.removeLinesWithFilePathComments(raw, path);
            buffer.writeln('//beginning of new file. file name: $path');
            buffer.writeln();
            buffer.writeln(cleaned);
            buffer.writeln();
            print('added $path');
          } catch (_) {
            // Skip unreadable files (binary or encoding issues)
          }
        }
      } catch (_) {
        // ignore folder read errors
      }
    }

    return buffer.toString();
  }

  static Future<List<ProjectFile>> buildStructuredCoreSnapshot({String? rootPath}) async {
    final base = (rootPath ?? currentGlobalEditorRootPath).replaceAll('\\', '/');
    final coreProjectFolder = await ProjectConfigProvider.getCoreProjectFolderPath(base);
    final files = <ProjectFile>[];

    final visited = <String>{};
    final dirs = <Directory>[Directory(coreProjectFolder)];

    while (dirs.isNotEmpty) {
      final dir = dirs.removeLast();
      final dirPath = dir.path;
      if (!visited.add(dirPath)) continue;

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
          final allowedFileExtension = await ProjectConfigProvider.isAllowedExtension(base, path);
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

    return buffer.toString();
  }

  /// Scans `test` and `integration_test` folders for .dart files and creates a snapshot.
  static Future<String> buildTestFolderSnapshot({String? rootPath}) async {
    final base = (rootPath ?? currentGlobalEditorRootPath).replaceAll('\\', '/');
    final buffer = StringBuffer();

    for (final folder in ['test', 'integration_test']) {
      final dir = Directory('$base/$folder');
      if (!await dir.exists()) continue;

      // Simple recursive walk via Directory.list(recursive: true)
      try {
        await for (final entity in dir.list(recursive: true, followLinks: false)) {
          if (entity is File) {
            final path = entity.path;
            if (!path.toLowerCase().endsWith('.dart')) continue;
            if (DevPathFilter.shouldExcludePath(path, isDirectory: false)) continue;

            try {
              final content = await entity.readAsString();
              final cleaned = FilePathCommentLineCleaner.removeLinesWithFilePathComments(content, path);
              buffer.writeln('//beginning of new file. file name: $path');
              buffer.writeln();
              buffer.writeln(cleaned);
              buffer.writeln();
            } catch (_) {
              // Ignore read errors
            }
          }
        }
      } catch (_) {
        // Ignore directory listing errors
      }
    }
    return buffer.toString();
  }

  static Future<ProjectSnapshotContext> buildProjectSnapshotContext({required String rootPath}) async {
    final coreFiles = await buildStructuredCoreSnapshot(rootPath: rootPath);
    final testsSnapshot = await buildTestFolderSnapshot(rootPath: rootPath);
    final assetsSnapshot = await buildAssetListSnapshot(rootPath: rootPath);

    return ProjectSnapshotContext(
      coreFiles: coreFiles.isEmpty ? null : coreFiles,
      testsSnapshot: testsSnapshot.trim().isEmpty ? null : testsSnapshot,
      assetsSnapshot: assetsSnapshot.trim().isEmpty ? null : assetsSnapshot,
    );
  }
}

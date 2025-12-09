import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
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
}

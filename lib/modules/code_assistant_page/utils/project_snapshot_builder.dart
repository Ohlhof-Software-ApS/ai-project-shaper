import 'dart:async';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/file_path_comment_line_cleaner.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';

/// Utility: produce a structured snapshot of a project suitable for prompting.
/// - Traverses explicit selected scope folders when provided.
/// - Otherwise traverses the effective core project folder.
/// - Skips development/metadata via DevPathFilter.
/// - Includes files with extensions allowed by the effective config for the
///   owning selected scope.
/// - Emits project-relative file paths in [ProjectFile.filePath] to make AI
///   output path matching more deterministic.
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
        useOverrideCoreFolder: false,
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
    List<String>? scopeFolderPaths,
    ProjectConfigSnapshot? snapshot,
  }) async {
    final base = _normalizePath(rootPath ?? currentGlobalEditorRootPath);
    final files = <ProjectFile>[];

    final dirsToProcess = <Directory>[];

    if (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) {
      for (final raw in scopeFolderPaths) {
        final abs = _scopeToAbsolute(raw, base);
        final d = Directory(abs);
        if (await d.exists()) {
          dirsToProcess.add(d);
        }
      }
    } else {
      final coreDir = await _resolveCoreDirectory(
        base,
        scopeFolderPath: null,
      );
      if (coreDir != null) {
        dirsToProcess.add(coreDir);
      }
    }

    final visited = <String>{};
    final queue = <Directory>[...dirsToProcess.reversed];

    while (queue.isNotEmpty) {
      final dir = queue.removeLast();
      final dirPath = _normalizePath(dir.path);
      if (!visited.add(dirPath)) continue;

      try {
        await for (final entity in dir.list(recursive: false, followLinks: false)) {
          final path = _normalizePath(entity.path);

          FileSystemEntityType type;
          try {
            type = await FileSystemEntity.type(path, followLinks: false);
          } catch (_) {
            continue;
          }

          if (type == FileSystemEntityType.directory) {
            if (!DevPathFilter.shouldExcludePath(path, isDirectory: true)) {
              queue.add(Directory(path));
            }
            continue;
          }

          if (type != FileSystemEntityType.file) continue;
          if (DevPathFilter.shouldExcludePath(path, isDirectory: false)) continue;

          final owningScope = _owningScopeForPath(
            filePath: path,
            rootPath: base,
            scopeFolderPaths: scopeFolderPaths,
          );

          bool allowedFileExtension = true;
          try {
            allowedFileExtension = await ProjectConfigProvider.isAllowedExtension(
              base,
              path,
              scopeFolderPath: owningScope,
              snapshot: snapshot,
            );
          } catch (_) {
            // Legacy compatibility fallback: if config lookup itself breaks,
            // don't make snapshot generation catastrophically fail.
            allowedFileExtension = true;
          }

          if (!allowedFileExtension) continue;

          try {
            final file = File(path);
            final raw = await file.readAsString();
            final cleaned = FilePathCommentLineCleaner.removeLinesWithFilePathComments(raw, path);
            files.add(
              ProjectFile(
                filePath: _toProjectRelativePath(path, base),
                content: cleaned,
              ),
            );
          } catch (_) {
            // Skip unreadable files (binary or encoding issues)
          }
        }
      } catch (_) {
        // ignore folder read errors
      }
    }

    files.sort((a, b) => a.filePath.toLowerCase().compareTo(b.filePath.toLowerCase()));
    return files;
  }

  /// Scans the {rootPath} directory recursively.
  /// Collects any files that have a standard image extension or live inside
  /// an 'assets', 'asset', 'images', 'image', or 'public' folder.
  /// Excludes any folder named 'generated' but explicitly includes 'generated_in_flow'.
  /// Returns a formatted string listing existing assets.
  static Future<String> buildAssetListSnapshot({required String rootPath, String? header}) async {
    final base = _normalizePath(rootPath);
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
      final dirPath = _normalizePath(dir.path);
      if (!visited.add(dirPath)) continue;

      final dirName = dir.path.split(Platform.pathSeparator).last.toLowerCase();

      // Exclude generated asset history, but allow in-flow generated assets
      // because those are directly relevant to the current implementation loop.
      if (dirName == 'generated') continue;

      try {
        await for (final entity in dir.list(recursive: false, followLinks: false)) {
          final path = _normalizePath(entity.path);
          final type = await FileSystemEntity.type(path, followLinks: false);

          if (type == FileSystemEntityType.directory) {
            if (!DevPathFilter.shouldExcludePath(path, isDirectory: true)) {
              dirs.add(Directory(path));
            }
            continue;
          }

          if (type != FileSystemEntityType.file) continue;
          if (DevPathFilter.shouldExcludePath(path, isDirectory: false)) continue;

          final ext = _extensionOf(path).toLowerCase();
          bool isAsset = validExtensions.contains(ext);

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
            assetFiles.add(_toProjectRelativePath(path, base));
          }
        }
      } catch (_) {
        // ignore
      }
    }

    if (assetFiles.isEmpty) return '';

    assetFiles.sort();

    buffer.writeln(
      header ??
          'LIST OF ALREADY EXISTING ASSETS. These do not need to be re-generated, UNLESS they explicitly are tasked to be re-done:',
    );

    for (final f in assetFiles) {
      buffer.writeln(' - $f');
    }

    print('asset list debug: $buffer');

    return buffer.toString();
  }

  static String? _owningScopeForPath({
    required String filePath,
    required String rootPath,
    required List<String>? scopeFolderPaths,
  }) {
    if (scopeFolderPaths == null || scopeFolderPaths.isEmpty) return null;

    final file = _normalizePath(filePath);
    final root = _normalizePath(rootPath);

    String? best;

    for (final rawScope in scopeFolderPaths) {
      final scope = _scopeToAbsolute(rawScope, root);

      final matches = file == scope || file.startsWith('$scope/');
      if (!matches) continue;

      if (best == null || scope.length > best.length) {
        best = scope;
      }
    }

    return best;
  }

  static String _scopeToAbsolute(String rawScope, String rootPath) {
    final root = _normalizePath(rootPath);
    var scope = _normalizePath(rawScope);

    if (!_isAbsolutePath(scope)) {
      scope = _normalizePath('$root/$scope');
    }

    return scope;
  }

  static String _toProjectRelativePath(String path, String rootPath) {
    final root = _normalizePath(rootPath);
    var p = _normalizePath(path);

    if (p == root) return '';
    if (p.startsWith('$root/')) {
      return p.substring(root.length + 1);
    }

    return p;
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

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}
//TODO Make project snapshot and prompt-scope resolution fail closed instead of silently falling back. In `ProjectSnapshotBuilder`, remove the root fallback in `_resolveCoreDirectory`, remove `allowedFileExtension = true` on config lookup failure, and do not silently ignore configured scope folders that do not exist or cannot be read; throw a `ProjectConfigException`/clear exception message instead. When no explicit `scopeFolderPaths` are supplied, resolve and use the active `ProjectConfigSnapshot` folder policies rather than traversing root. Keep skipping individual binary/unreadable files only when reading file contents fails, but configuration/folder readability failures must fail the job. Then update the OpenAI/Gemini prompt-scope helpers and `PlanHostScopeGuard` to stop falling back to root config or hard-coded `'lib'`: empty or unresolved scope policy should throw/block with a clear message, and scope labels/allowed extensions should come from the captured snapshot whenever provided.

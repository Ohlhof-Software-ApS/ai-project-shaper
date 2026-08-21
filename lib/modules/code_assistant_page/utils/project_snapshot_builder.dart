import 'dart:async';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/file_path_comment_line_cleaner.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';

/// Utility: produce a structured snapshot of a project suitable for prompting.
///
/// WP3: all traversal and relative-path math is anchored at the config
/// snapshot's [ProjectConfigSnapshot.effectiveRootPath]:
/// - legacy configs: effective root == project root (identical behavior),
/// - workspace configs: effective root == the ai_projects workspace folder and
///   file paths carry the owning project as their first segment.
///
/// Each [ProjectFile] carries [ProjectFile.isReadOnly] derived from the
/// matching folder policy so payload builders and write policy can act on it.
///
/// Fail-closed behavior:
/// - Selected/configured scope folders must exist and be readable.
/// - Missing/unreadable scope folders throw [ProjectConfigException].
/// - Extension policy lookup failures throw [ProjectConfigException].
/// - Individual unreadable/binary files are skipped only when reading file text fails.
class ProjectSnapshotBuilder {
  ProjectSnapshotBuilder._();

  static Future<List<ProjectFile>> buildStructuredCoreSnapshot({
    String? rootPath,
    List<String>? scopeFolderPaths,
    ProjectConfigSnapshot? snapshot,
  }) async {
    final anchor = _normalizePath(rootPath ?? currentGlobalEditorRootPath);
    final effectiveSnapshot = snapshot ?? await ProjectConfigProvider.resolveActiveConfigSnapshot(anchor);

    // Effective root drives traversal and relative paths.
    final base = _normalizePath(effectiveSnapshot.effectiveRootPath);

    final files = <ProjectFile>[];
    final dirsToProcess = <Directory>[];

    if (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) {
      for (final raw in scopeFolderPaths) {
        final abs = _scopeToAbsolute(raw, base);

        if (!_isWithinRoot(base, abs)) {
          throw ProjectConfigException(
            'Selected scope folder is outside the effective root "$base": $raw',
          );
        }

        final d = Directory(abs);
        if (!await d.exists()) {
          throw ProjectConfigException('Selected scope folder does not exist: $abs');
        }

        await _assertDirectoryReadable(
          d,
          folderRelPath: _toProjectRelativePath(abs, base),
        );

        dirsToProcess.add(d);
      }
    } else {
      if (effectiveSnapshot.folderPolicies.isEmpty) {
        throw ProjectConfigException(
          'Active config "${effectiveSnapshot.configName}" has no configured core folders.',
        );
      }

      for (final policy in effectiveSnapshot.folderPolicies) {
        final d = Directory(policy.folderAbsPath);
        if (!await d.exists()) {
          throw ProjectConfigException(
            'Configured folder "${policy.folderRelPath}" does not exist for active config "${effectiveSnapshot.configName}".',
          );
        }

        await _assertDirectoryReadable(d, folderRelPath: policy.folderRelPath);
        dirsToProcess.add(d);
      }
    }

    if (dirsToProcess.isEmpty) {
      throw const ProjectConfigException('No scope folders were resolved for snapshot generation.');
    }

    final visited = <String>{};
    final queue = <Directory>[...dirsToProcess.reversed];

    while (queue.isNotEmpty) {
      final dir = queue.removeLast();
      final dirPath = _normalizePath(dir.path);
      if (!visited.add(dirPath)) continue;

      Stream<FileSystemEntity> entities;
      try {
        entities = dir.list(recursive: false, followLinks: false);
      } catch (e) {
        throw ProjectConfigException(
          'Failed to traverse scope folder "${_toProjectRelativePath(dirPath, base)}": $e',
        );
      }

      await for (final entity in entities) {
        final path = _normalizePath(entity.path);

        FileSystemEntityType type;
        try {
          type = await FileSystemEntity.type(path, followLinks: false);
        } catch (e) {
          throw ProjectConfigException('Failed to inspect path "$path" while building snapshot: $e');
        }

        if (type == FileSystemEntityType.directory) {
          if (!DevPathFilter.shouldExcludePath(path, isDirectory: true)) {
            queue.add(Directory(path));
          }
          continue;
        }

        if (type != FileSystemEntityType.file) continue;
        if (DevPathFilter.shouldExcludePath(path, isDirectory: false)) continue;

        final rel = _toProjectRelativePath(path, base);

        // WP7: READ eligibility — extension match OR exact-name allowlist.
        if (!effectiveSnapshot.isReadEligibleRelativePath(rel)) continue;

        try {
          final file = File(path);
          final raw = await file.readAsString();
          final cleaned = FilePathCommentLineCleaner.removeLinesWithFilePathComments(raw, path);

          final matchedPolicy = effectiveSnapshot.matchingFolderPolicyForRelativePath(rel);

          // WP7: dot-named files (e.g. .gitignore) are ALWAYS read-only context.
          final baseName = rel.split('/').last;
          final forceReadOnly = baseName.startsWith('.');

          files.add(
            ProjectFile(
              filePath: rel,
              content: cleaned,
              isReadOnly: forceReadOnly || (matchedPolicy?.isReadOnly ?? false),
            ),
          );
        } catch (_) {
          // Keep tolerant here: unreadable/binary file contents are skipped.
        }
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
  ///
  /// Note: intentionally still anchored at the ANCHOR project root, because
  /// generated assets are always written into the anchor project.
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

  static Future<void> _assertDirectoryReadable(
    Directory dir, {
    required String folderRelPath,
  }) async {
    try {
      await dir.list(recursive: false, followLinks: false).take(1).toList();
    } catch (e) {
      throw ProjectConfigException('Configured folder "$folderRelPath" is not readable: $e');
    }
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

  static bool _isWithinRoot(String root, String path) {
    final normalizedRoot = _normalizePath(root);
    final normalizedPath = _normalizePath(path);

    if (normalizedPath == normalizedRoot) return true;
    return normalizedPath.startsWith('$normalizedRoot/');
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

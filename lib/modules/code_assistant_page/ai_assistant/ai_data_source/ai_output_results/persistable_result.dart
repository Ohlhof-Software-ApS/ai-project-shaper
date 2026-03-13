import 'dart:io';

import '../../../utils/project_config.dart';
import 'persistant_file_helper.dart';

/// Base class that provides a uniform, clean way to persist result objects
/// to disk. Subclasses only need to implement [filesToPersist] to declare
/// which files should be written and with what contents.
abstract class PersistableResult {
  final String commitMessage;
  String? rawJson;

  PersistableResult({required this.commitMessage, this.rawJson});

  /// Subclasses declare the files to write: key = relative or logical path
  /// (can include subfolders), value = contents.
  Map<String, String> filesToPersist();

  Map<String, String> filesToPersistWithRaw() {
    final map = Map<String, String>.from(filesToPersist());
    if (rawJson != null && rawJson!.trim().isNotEmpty) {
      map['_raw.json'] = rawJson!;
    }
    return map;
  }

  /// Saves all files returned by [filesToPersist] into [basePath].
  ///
  /// When [treatBaseAsProjectRoot] is true (default), [basePath] is assumed
  /// to be the root of a real project (Flutter, React, etc.) and
  /// [PersistantFileHelper.ensureProjectRelative] is used to normalize
  /// AI-generated paths so that:
  ///
  /// - Root files like `pubspec.yaml`, `analysis_options.yaml`, `package.json`
  ///   stay at project root.
  /// - Dart files default under `lib/`.
  /// - Assets remain under `assets/`.
  ///
  /// When false, [basePath] is treated as a generic AI output directory and
  /// the legacy lib/src-focused behavior is used instead.
  Future<String> saveToDisk({
    required String basePath,
    bool treatBaseAsProjectRoot = true,
  }) async {
    final outDir = Directory(basePath);
    final files = filesToPersistWithRaw();
    final scopedFolderPath = ProjectConfigProvider.getCurrentScopeFolderPath(basePath);
    print('save to disk scoped folder path is: $scopedFolderPath');
    for (final entry in files.entries) {
      if (treatBaseAsProjectRoot) {
        final shouldBypassGate = entry.key == '_raw.json';

        // Optional extension gating via project config
        final allowed = shouldBypassGate
            ? true
            : await ProjectConfigProvider.isAllowedExtension(basePath, entry.key,
                scopeFolderPath: scopedFolderPath);
        if (!allowed) {
          // skip writing this file
          continue;
        }
        await PersistantFileHelper.writeFile(
          outDir,
          entry.key,
          entry.value,
          projectRoot: basePath,
        );
      } else {
        await PersistantFileHelper.writeFile(outDir, entry.key, entry.value);
      }
    }

    // ignore: avoid_print
    print('output dir: ${outDir.path}');
    return outDir.path;
  }
}

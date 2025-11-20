import 'dart:io';

import 'persistant_file_helper.dart';

/// Base class that provides a uniform, clean way to persist result objects
/// to disk. Subclasses only need to implement [filesToPersist] to declare
/// which files should be written and with what contents.
abstract class PersistableResult {
  const PersistableResult();

  /// Subclasses declare the files to write: key = relative or logical path
  /// (can include subfolders), value = contents.
  Map<String, String> filesToPersist();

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
    final files = filesToPersist();

    for (final entry in files.entries) {
      if (treatBaseAsProjectRoot) {
        // Let the project-aware resolver normalize the raw logical path.
        await PersistantFileHelper.writeFile(
          outDir,
          entry.key,
          entry.value,
          projectRoot: basePath,
        );
      } else {
        // Legacy ai_output behavior: delegate to writeFile without projectRoot,
        // which uses ensureCorrectRelative internally.
        await PersistantFileHelper.writeFile(outDir, entry.key, entry.value);
      }
    }

    // ignore: avoid_print
    print('output dir: ${outDir.path}');
    return outDir.path;
  }
}

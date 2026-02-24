import 'dart:io';

import '../../../utils/project_config.dart';
import 'persistant_file_helper.dart';

/// Base class that provides a uniform, clean way to persist result objects
/// to disk. Subclasses only need to implement [filesToPersist] to declare
/// which files should be written and with what contents.
abstract class PersistableResult {
  final String commitMessage;
  const PersistableResult({required this.commitMessage});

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
        // Optional extension gating via project config
        final allowed = await ProjectConfigProvider.isAllowedExtension(basePath, entry.key);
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
//TODO Update the `PersistableResult` base class. Add a `final String? rawJson;` property and update the constructor to accept it. Add a concrete method `Map<String, String> getFilesToPersistWithRaw()` that calls the abstract `filesToPersist()`. If `rawJson` is not null, add `'_raw.json': rawJson!` to the map and return it. Update `saveToDisk` in `PersistableResult` to use `getFilesToPersistWithRaw()` instead of `filesToPersist()`. Update all subclass constructors (CodeUpdateResult, CodePlanResult, etc.) and their `fromJson` factories to accept and pass `String? rawJson` to `super`.
//TODO Add `final String? rawJson;` to PersistableResult. Create `Map<String, String> getFilesToPersistWithRaw()` that includes `_raw.json` if present. Use it in `saveToDisk`.

import 'dart:io';
import 'persistant_file_helper.dart';

/// Base class that provides a uniform, clean way to persist result objects
/// to disk. Subclasses only need to implement [filesToPersist] to declare
/// which files should be written and with what contents.
abstract class PersistableResult {
  const PersistableResult();

  /// Subclasses declare the files to write: key = relative path (can include subfolders), value = contents.
  Map<String, String> filesToPersist();

  /// Saves all files returned by [filesToPersist] into a timestamped directory
  /// under the resolved base directory. Returns the absolute path to the
  /// created output directory.
  Future<String> saveToDisk({required String basePath}) async {
    // final outDir = await PersistantFileHelper.createTimestampedOutputDirectory(
    //   basePath: basePath,
    // );
    final outDir = Directory(basePath);

    final files = filesToPersist();

    for (final entry in files.entries) {
      // Allow '/' to create subfolders by sanitizing each path segment.
      final relativePath = PersistantFileHelper.sanitizeRelativePath(entry.key);
      final file = await PersistantFileHelper.writeFile(outDir, relativePath, entry.value);
      // ignore: avoid_print
      print('saved: ${file.path}');
    }

    // ignore: avoid_print
    print('output dir: ${outDir.path}');
    return outDir.path;
  }
}

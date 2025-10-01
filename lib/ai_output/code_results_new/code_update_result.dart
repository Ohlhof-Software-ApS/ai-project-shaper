import 'persistable_result.dart';
import 'persistant_file_helper.dart';

/// A generic result for updated code that can produce multiple files.
/// - Accepts relative paths with '/' to create nested folders on disk.
/// - Ensures each file name ends with .dart.
class CodeUpdateResult extends PersistableResult {
  final List<String> classes; // each entry = file contents
  final List<String> fileNames; // each entry = corresponding relative file name/path

  CodeUpdateResult({
    required this.classes,
    required this.fileNames,
  });

  factory CodeUpdateResult.fromJson(Map<String, dynamic> json) {
    return CodeUpdateResult(
      classes: (json['classes'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      fileNames: (json['fileNames'] as List?)?.map((e) => e.toString()).toList() ?? const [],
    );
  }

  Map<String, dynamic> toJson() => {
        'classes': classes,
        'fileNames': fileNames,
      };

  // Convenience forwarder; base class already implements the logic.
  @override
  Future<String> saveToDisk({String? basePath}) => super.saveToDisk(basePath: basePath);

  @override
  Map<String, String> filesToPersist() {
    if (classes.length != fileNames.length) {
      throw StateError(
        'classes and fileNames length mismatch: ${classes.length} vs ${fileNames.length}',
      );
    }

    final Map<String, String> files = {};

    for (var i = 0; i < classes.length; i++) {
      final rawPath = fileNames[i].trim();
      final sanitizedPath = PersistantFileHelper.sanitizeRelativePath(rawPath);
      final finalPath = PersistantFileHelper.ensureDartExtension(sanitizedPath);
      files[finalPath] = classes[i];
    }

    return files;
  }
}

import 'package:ai_project_shaper/project_planning/open_ai/open_ai_json_property.dart';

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

  static List<JsonPropery> payloadProperties() => [
        ArrayPropery('classes', itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 9999999),
        ArrayPropery('fileNames', itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 1500),
      ];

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
    if (fileNames.length < classes.length) {
      var index = fileNames.length;
      while (fileNames.length < classes.length) {
        fileNames.add('unknown_$index.dart');
        index++;
      }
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

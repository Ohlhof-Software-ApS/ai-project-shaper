import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';

import 'persistable_result.dart';
import 'persistant_file_helper.dart';

/// A generic result for updated code that can produce multiple files.
/// - Accepts relative paths with '/' to create nested folders on disk.
/// - Ensures each file name ends with .dart.
class CodeUpdateResult extends PersistableResult {
  final List<String> code; // each entry = file contents
  final List<String> fileNames; // each entry = corresponding relative file name/path

  CodeUpdateResult({required this.code, required this.fileNames, String? commitMessage})
      : super(commitMessage: commitMessage);

  static List<JsonPropery> payloadProperties() => [
        ArrayPropery('code', itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 9999999),
        ArrayPropery('fileNames', itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 3000),
        ArrayPropery('imageAssetNames',
            itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 3000),
        ArrayPropery('imagePrompts',
            itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 9999999),
      ];

  factory CodeUpdateResult.fromJson(Map<String, dynamic> json) {
    final cm = (json['commit_message'] ?? '').toString();
    return CodeUpdateResult(
      code: (json['code'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      fileNames: (json['fileNames'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      commitMessage: cm.isEmpty ? null : cm,
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'fileNames': fileNames,
      };

  @override
  Map<String, String> filesToPersist() {
    if (fileNames.length < code.length) {
      var index = fileNames.length;
      while (fileNames.length < code.length) {
        fileNames.add('unknown_$index.unknown');
        index++;
      }
    }

    final Map<String, String> files = {};

    for (var i = 0; i < code.length; i++) {
      final rawPath = fileNames[i].trim();
      final sanitizedPath = PersistantFileHelper.sanitizeRelativePath(rawPath);
      files[sanitizedPath] = code[i];
    }

    return files;
  }
}

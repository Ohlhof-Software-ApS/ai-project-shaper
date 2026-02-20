import 'dart:convert';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';

import 'persistable_result.dart';
import 'persistant_file_helper.dart';

/// A generic result for updated code that can produce multiple files.
/// - Accepts relative paths with '/' to create nested folders on disk.
/// - Ensures each file name ends with .dart.
class CodeUpdateResult extends PersistableResult {
  final List<String> code; // each entry = file contents
  final List<String> fileNames; // each entry = corresponding relative file name/path
  final List<String> imageAssetNames;
  final List<String> imagePrompts;
  final List<String> imageAssetAspectRatios;

  CodeUpdateResult({
    required this.code,
    required this.fileNames,
    required super.commitMessage,
    this.imageAssetNames = const [],
    this.imagePrompts = const [],
    this.imageAssetAspectRatios = const [],
  });

  static List<JsonPropery> payloadProperties() => [
        ArrayPropery('code', itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 9999999),
        ArrayPropery('fileNames', itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 3000),
        ArrayPropery('imageAssetNames',
            itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 3000),
        ArrayPropery('imagePrompts',
            itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 9999999),
        ArrayPropery('imageAssetAspectRatios',
            itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 20),
      ];

  factory CodeUpdateResult.fromJson(Map<String, dynamic> json) {
    final cm = (json['commit_message'] ?? kEmptyCm).toString();
    return CodeUpdateResult(
      code: (json['code'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      fileNames: (json['fileNames'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      imageAssetNames: (json['imageAssetNames'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      imagePrompts: (json['imagePrompts'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      imageAssetAspectRatios:
          (json['imageAssetAspectRatios'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      commitMessage: cm,
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'fileNames': fileNames,
        'imageAssetNames': imageAssetNames,
        'imagePrompts': imagePrompts,
        'imageAssetAspectRatios': imageAssetAspectRatios,
      };

  @override
  Map<String, String> filesToPersist() {
    if (fileNames.length < code.length) {
      throw AiApiException(400, "File names length and code length do not match");
    }

    final Map<String, String> files = {};

    for (var i = 0; i < code.length; i++) {
      final rawPath = fileNames[i].trim();
      final sanitizedPath = PersistantFileHelper.sanitizeRelativePath(rawPath);
      files[sanitizedPath] = code[i];
    }

    if (imageAssetNames.isNotEmpty) {
      final requests = <Map<String, String>>[];
      for (int i = 0; i < imageAssetNames.length; i++) {
        requests.add({
          'asset': imageAssetNames[i],
          'prompt': (i < imagePrompts.length) ? imagePrompts[i] : '',
          'aspect_ratio': (i < imageAssetAspectRatios.length) ? imageAssetAspectRatios[i] : 'square',
        });
      }
      files['image_requests.json'] = jsonEncode(requests);
    }

    return files;
  }
}

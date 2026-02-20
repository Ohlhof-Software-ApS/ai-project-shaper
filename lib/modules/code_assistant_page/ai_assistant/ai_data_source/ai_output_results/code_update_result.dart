import 'dart:convert';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';

import 'persistable_result.dart';
import 'persistant_file_helper.dart';

class GeneratedCodeFile {
  final String fileName;
  final String code;

  GeneratedCodeFile({required this.fileName, required this.code});

  factory GeneratedCodeFile.fromJson(Map<String, dynamic> json) {
    return GeneratedCodeFile(
      fileName: (json['fileName'] ?? '').toString(),
      code: (json['code'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {'fileName': fileName, 'code': code};
}

class GeneratedImageAsset {
  final String name;
  final String prompt;
  final String aspectRatio;

  GeneratedImageAsset({
    required this.name,
    required this.prompt,
    this.aspectRatio = 'square',
  });

  factory GeneratedImageAsset.fromJson(Map<String, dynamic> json) {
    return GeneratedImageAsset(
      name: (json['name'] ?? '').toString(),
      prompt: (json['prompt'] ?? '').toString(),
      aspectRatio: (json['aspectRatio'] ?? 'square').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'prompt': prompt,
        'aspectRatio': aspectRatio,
      };
}

/// A generic result for updated code that produces multiple files.
/// Uses a list of objects to ensure file names and content stay synchronized.
class CodeUpdateResult extends PersistableResult {
  final List<GeneratedCodeFile> files;
  final List<GeneratedImageAsset> imageAssets;

  // Backward compatibility getters if needed by other parts of the app
  // List<String> get code => files.map((f) => f.code).toList();
  // List<String> get fileNames => files.map((f) => f.fileName).toList();
  // List<String> get imageAssetNames => imageAssets.map((a) => a.name).toList();
  // List<String> get imagePrompts => imageAssets.map((a) => a.prompt).toList();
  // List<String> get imageAssetAspectRatios => imageAssets.map((a) => a.aspectRatio).toList();

  CodeUpdateResult({
    required this.files,
    required super.commitMessage,
    this.imageAssets = const [],
  });

  /// Defines the JSON Schema for strict structured output.
  static List<JsonPropery> payloadProperties() => [
        ArrayPropery(
          'files',
          itemsType: JsonPropertyType.object,
          maxItems: 999,
          objectProperties: {
            'fileName': StringPropery('fileName', maxLength: 3000),
            'code': StringPropery('code', maxLength: 9999999),
          },
          requiredItemProperties: ['fileName', 'code'],
        ),
        ArrayPropery(
          'imageAssets',
          itemsType: JsonPropertyType.object,
          maxItems: 999,
          objectProperties: {
            'name': StringPropery('name', maxLength: 3000),
            'prompt': StringPropery('prompt', maxLength: 9999999),
            'aspectRatio': StringPropery('aspectRatio', maxLength: 20),
          },
          // aspectRatio can be optional, defaulting to square in factory
          requiredItemProperties: ['name', 'prompt'],
        ),
      ];

  factory CodeUpdateResult.fromJson(Map<String, dynamic> json) {
    final cm = (json['commit_message'] ?? kEmptyCm).toString();

    final rawFiles = json['files'] as List?;
    final filesList =
        rawFiles?.map((e) => GeneratedCodeFile.fromJson(Map<String, dynamic>.from(e))).toList() ?? [];

    // Fallback: Support legacy structure (parallel arrays) if the API returns old format during migration
    if (filesList.isEmpty && json.containsKey('code') && json.containsKey('fileNames')) {
      final codes = (json['code'] as List).map((e) => e.toString()).toList();
      final names = (json['fileNames'] as List).map((e) => e.toString()).toList();
      if (codes.length == names.length) {
        for (int i = 0; i < codes.length; i++) {
          filesList.add(GeneratedCodeFile(fileName: names[i], code: codes[i]));
        }
      }
    }

    final rawAssets = json['imageAssets'] as List?;
    final assetsList =
        rawAssets?.map((e) => GeneratedImageAsset.fromJson(Map<String, dynamic>.from(e))).toList() ?? [];

    return CodeUpdateResult(
      files: filesList,
      imageAssets: assetsList,
      commitMessage: cm,
    );
  }

  Map<String, dynamic> toJson() => {
        'files': files.map((e) => e.toJson()).toList(),
        'imageAssets': imageAssets.map((e) => e.toJson()).toList(),
      };

  @override
  Map<String, String> filesToPersist() {
    final Map<String, String> persistedFiles = {};

    for (var file in files) {
      final rawPath = file.fileName.trim();
      final sanitizedPath = PersistantFileHelper.sanitizeRelativePath(rawPath);
      persistedFiles[sanitizedPath] = file.code;
    }

    if (imageAssets.isNotEmpty) {
      final requests = imageAssets.map((a) => a.toJson()).toList();
      persistedFiles['image_requests.json'] = jsonEncode(requests);
    }

    return persistedFiles;
  }
}

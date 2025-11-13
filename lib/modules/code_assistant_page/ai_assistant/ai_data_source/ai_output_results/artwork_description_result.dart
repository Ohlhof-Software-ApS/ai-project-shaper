import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';

/// Result of an "imagine artwork" step. Contains a single rich description
/// used to seed subsequent prompt engineering and image generation steps.
class ArtworkDescriptionResult extends PersistableResult {
  final String description;

  ArtworkDescriptionResult({required this.description});

  factory ArtworkDescriptionResult.fromJson(Map<String, dynamic> json) =>
      ArtworkDescriptionResult(description: (json['description'] ?? '').toString());

  Map<String, dynamic> toJson() => {
        'description': description,
      };

  @override
  Map<String, String> filesToPersist() {
    return {
      'imagined_description.md': description,
    };
  }
}

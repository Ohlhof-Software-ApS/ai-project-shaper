import 'package:ai_project_shaper/read_only/constants.dart';
import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';

/// Result of crafting a Black Forest artwork prompt.
/// Contains a concise [name] and the actual Flux-optimized prompt [bfPrompt].
class ArtworkPromptResult extends PersistableResult {
  final String name;
  final String bfPrompt;

  ArtworkPromptResult({required this.name, required this.bfPrompt, required super.commitMessage});

  factory ArtworkPromptResult.fromJson(Map<String, dynamic> json) {
    final cm = (json['commit_message'] ?? kEmptyCm).toString();
    return ArtworkPromptResult(
      name: (json['name'] ?? '').toString(),
      bfPrompt: (json['bfPrompt'] ?? '').toString(),
      commitMessage: cm,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'bfPrompt': bfPrompt,
      };

  @override
  Map<String, String> filesToPersist() {
    final md = StringBuffer()
      ..writeln('# Artwork Prompt')
      ..writeln()
      ..writeln('**Name:** $name')
      ..writeln()
      ..writeln('## Flux Prompt')
      ..writeln('```')
      ..writeln(bfPrompt)
      ..writeln('```');

    return {
      'artwork_prompt.md': md.toString(),
      'prompt.txt': bfPrompt,
    };
  }
}

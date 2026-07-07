import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';

class MarketingAssistantResult extends PersistableResult {
  final String executiveSummary;
  final List<String> genericTodos;
  final List<Map<String, dynamic>> campaignUpdates;
  final List<ContextImage> contextImages;

  MarketingAssistantResult({
    required this.executiveSummary,
    required this.genericTodos,
    required this.campaignUpdates,
    required this.contextImages,
    required super.commitMessage,
    super.rawJson,
  });

  static List<JsonPropery> payloadProperties() => [
        StringPropery('executive_summary'),
        ArrayPropery('generic_todos', itemsType: JsonPropertyType.string),
        ArrayPropery(
          'campaign_updates',
          itemsType: JsonPropertyType.object,
          objectProperties: {
            'budget_and_bids': StringPropery('budget_and_bids'),
            'keywords': ArrayPropery('keywords', itemsType: JsonPropertyType.string),
            'ad_copy': StringPropery('ad_copy'),
          },
          requiredItemProperties: const [
            'budget_and_bids',
            'keywords',
            'ad_copy',
          ],
        ),
      ];

  factory MarketingAssistantResult.fromJson(
    Map<String, dynamic> json, {
    required List<ContextImage> contextImages,
    String? rawJson,
  }) {
    final cm = (json['commit_message'] ?? kEmptyCm).toString();

    return MarketingAssistantResult(
      executiveSummary: (json['executive_summary'] ?? '').toString(),
      genericTodos: (json['generic_todos'] as List?)?.map((e) => e.toString()).toList() ?? [],
      campaignUpdates: (json['campaign_updates'] as List?)?.cast<Map<String, dynamic>>() ?? [],
      contextImages: contextImages,
      commitMessage: cm,
      rawJson: rawJson,
    );
  }

  @override
  Map<String, String> filesToPersist() {
    final sb = StringBuffer();

    sb.writeln('# Executive Summary');
    sb.writeln(executiveSummary);
    sb.writeln();

    sb.writeln('## Generic Todos');
    for (final todo in genericTodos) {
      sb.writeln('- $todo');
    }

    sb.writeln();
    sb.writeln('## Campaign Updates');

    for (int i = 0; i < campaignUpdates.length; i++) {
      final camp = campaignUpdates[i];
      final budget = camp['budget_and_bids'];
      final kw = (camp['keywords'] as List?)?.join(', ');
      final adCopy = camp['ad_copy'];

      sb.writeln('### Campaign ${i + 1}');
      sb.writeln('**Budget & Bids:** $budget');
      sb.writeln('**Keywords:** $kw');
      sb.writeln('**Ad Copy:** $adCopy');
      sb.writeln();
    }

    return {
      'marketing_plan.md': sb.toString(),
      'result.json': jsonEncode({
        'executive_summary': executiveSummary,
        'generic_todos': genericTodos,
        'campaign_updates': campaignUpdates,
      }),
    };
  }

  @override
  Future<String> saveToDisk({
    required String basePath,
    bool treatBaseAsProjectRoot = true,
    List<String>? scopeFolderPaths,
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    // Marketing assistant output intentionally lives in its own project-level
    // artifact directory. It is not generated code and is therefore not subject
    // to selected code-scope persistence.
    final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
    final outDir = Directory('$basePath/ai_marketing_assistant/$ts');
    await outDir.create(recursive: true);

    final files = filesToPersistWithRaw();

    for (final entry in files.entries) {
      final rel = PersistantFileHelper.sanitizeRelativePath(entry.key);
      if (rel.trim().isEmpty) continue;

      await PersistantFileHelper.writeProjectRelativeFile(
        outDir,
        rel,
        entry.value,
      );
    }

    for (int i = 0; i < contextImages.length; i++) {
      final img = contextImages[i];
      final srcFile = File(img.path);

      if (await srcFile.exists()) {
        final ext = img.path.split('.').last;
        final destFile = File('${outDir.path}/context_image_$i.$ext');
        await srcFile.copy(destFile.path);

        try {
          await srcFile.delete();
        } catch (_) {
          // Best-effort cleanup only.
        }
      }
    }

    return outDir.path;
  }
}

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/input_entry_splitter.dart';

export 'coding_orchestration_ai_requests_payloads.dart';
export 'generic_prompt_ai_requests_payload.dart';

abstract class OpenAiRequestPayload implements BaseRequestPayload {
  final String instructions;
  final String input;
  final String outputName;
  final String outputObjectDescription;
  final String model;
  final List<JsonPropery> properties;
  final List<Map<String, dynamic>>? images;

  /// Optional: conversation history messages for Responses API.
  final List<Map<String, dynamic>>? conversationHistory;

  /// Optional: project files to be attached as discrete text entries.
  final List<ProjectFile>? projectFiles;

  /// Optional: dedicated contextual sections (tests/assets/note/etc.)
  /// added as separate input entries rather than concatenating everything into [input].
  final List<String>? contextSections;

  /// Optional endpoint override. If empty, caller may use default responses endpoint.
  @override
  final String endpointUrl;

  final String additionalInstructions;

  final commitMessageProperty = StringPropery('commit_message');

  OpenAiRequestPayload(
      {required this.instructions,
      required this.input,
      required this.outputName,
      required this.outputObjectDescription,
      required this.properties,
      this.endpointUrl = '',
      this.model = 'gpt-5.3-codex',
      this.additionalInstructions = '',
      this.images,
      this.conversationHistory,
      this.projectFiles,
      this.contextSections});

  @override
  Map<String, dynamic> toJson() {
    final List<Map<String, dynamic>> contentItems = [];

    // Main input text can be legacy-combined content. Split into discrete
    // entries when file markers are detected.
    final splitInputEntries = InputEntrySplitter.splitToEntries(input);
    if (splitInputEntries.isEmpty) {
      contentItems.add({
        'type': 'input_text',
        'text': input,
      });
    } else {
      for (final entry in splitInputEntries) {
        contentItems.add({
          'type': 'input_text',
          'text': entry,
        });
      }
    }

    // IMPORTANT (single source of truth):
    // This is the canonical structured file attachment contract for OpenAI payloads
    // across the app. Runtime/helper implementations MUST mirror this exact shape:
    // - one `input_text` item per file
    // - text body formatted as:
    //   //beginning of new file. file name: <path>\n\n<file content>
    // Any deviation breaks provider-parity and deterministic context behavior.
    if (projectFiles != null && projectFiles!.isNotEmpty) {
      for (final file in projectFiles!) {
        final String usabilitySnippet = file.filePath.toUpperCase().contains('READ_ONLY')
            ? '### USER NOTE: THIS FILE IS READ ONLY! IT IS LIKELY IMPORTANT FOR THE PROJECT CONTEXT BUT DO NOT OUTPUT ANY CHANGES TO IT. ALL OUTPUTS WITH THIS FILEPATH WILL BE IGNORED ###\n\n'
            : '';
        contentItems.add({
          'type': 'input_text',
          'text':
              '$usabilitySnippet### file name: ${file.filePath} ###\n\n ### file content: ###\n\n${file.content}'
        });
      }
    }

    // Additional contextual sections (tests/assets/note/core snapshot fallback)
    if (contextSections != null && contextSections!.isNotEmpty) {
      for (final section in contextSections!) {
        final text = section.trim();
        if (text.isEmpty) continue;
        contentItems.add({
          'type': 'input_text',
          'text': text,
        });
      }
    }

    // Images
    if (images != null && images!.isNotEmpty) {
      contentItems.addAll(images!);
    }

    final List<Map<String, dynamic>> inputMessages = [];

    if (conversationHistory != null && conversationHistory!.isNotEmpty) {
      inputMessages.addAll(_normalizeConversationHistory(conversationHistory!));
    }

    inputMessages.add({
      'role': 'user',
      'content': contentItems,
    });

    Map<String, dynamic> output = {
      'model': model,
      'instructions':
          '$instructions. Summarize your work in a short commit message and output it in the commit_message property. $additionalInstructions'
              .trim(),
      'input': inputMessages,
      // Explicitly unlock token budget for large structured outputs.
      'max_output_tokens': 128000,
      'reasoning': {'effort': 'high'},
      'text': {
        'verbosity': 'high',
        'format': {
          'type': 'json_schema',
          'name': outputName,
          'description': outputObjectDescription,
          'schema': {
            'type': 'object',
            'properties': _createPropertiesNestedMap(),
            'required': _createRequiredPropertiesList(),
            'additionalProperties': false,
          },
          'strict': true,
        },
      },
    };

    return output;
  }

  List<String> _createRequiredPropertiesList() {
    final result = List<String>.empty(growable: true);
    for (JsonPropery propery in properties) {
      result.add(propery.name);
    }
    result.add(commitMessageProperty.name);
    return result;
  }

  Map<String, Map<String, dynamic>> _createPropertiesNestedMap() {
    Map<String, Map<String, dynamic>> result = {};
    for (JsonPropery propery in properties) {
      result.putIfAbsent(
        propery.name,
        () => propery.toJson(),
      );
    }

    result.putIfAbsent(
      commitMessageProperty.name,
      () => commitMessageProperty.toJson(),
    );
    return result;
  }

  List<Map<String, dynamic>> _normalizeConversationHistory(List<Map<String, dynamic>> history) {
    final normalized = <Map<String, dynamic>>[];

    for (final raw in history) {
      final roleRaw = (raw['role'] ?? 'user').toString().toLowerCase().trim();
      final role = roleRaw == 'assistant' ? 'assistant' : 'user';
      final textType = roleRaw == 'assistant' ? 'output_text' : 'input_text';

      final parts = <Map<String, dynamic>>[];
      final dynamic content = raw['content'];

      if (content is String) {
        final text = content.trim();
        if (text.isNotEmpty) {
          parts.add({'type': textType, 'text': text});
        }
      } else if (content is Map) {
        final text = (content['text'] ?? '').toString().trim();
        if (text.isNotEmpty) {
          parts.add({'type': textType, 'text': text});
        }
      } else if (content is List) {
        for (final item in content) {
          if (item is String) {
            final text = item.trim();
            if (text.isNotEmpty) {
              parts.add({'type': textType, 'text': text});
            }
            continue;
          }

          if (item is! Map) continue;
          final text = (item['text'] ?? '').toString().trim();
          if (text.isEmpty) continue;

          // Normalize to input_text to keep conversation transport uniform
          // and compatible across all resumed/seeded prompts.
          parts.add({'type': textType, 'text': text});
        }
      }

      if (parts.isEmpty) continue;

      normalized.add({
        'role': role,
        'content': parts,
      });
    }

    return normalized;
  }
}

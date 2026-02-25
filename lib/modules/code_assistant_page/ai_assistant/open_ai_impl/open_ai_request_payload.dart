import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';

export 'coding_ai_requests_payloads.dart';
export 'legacy_ai_requests_payloads.dart';
export 'qa_ai_requests_payloads.dart';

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

  /// Optional: project files to be sent as input_file parts.
  final List<ProjectFile>? projectFiles;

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
      this.projectFiles});

  @override
  Map<String, dynamic> toJson() {
    final List<Map<String, dynamic>> contentItems = [];

    // Append text input
    contentItems.add({
      'type': 'input_text',
      'text': input,
    });

    // Append project files (Responses API: input_file)
    if (projectFiles != null && projectFiles!.isNotEmpty) {
      for (final file in projectFiles!) {
        contentItems.add({
          'type': 'input_text',
          'text': '### File: ${file.filePath} ###\n\n ###Content: ### ${file.content},'
        });
      }
    }

    // Append images if present
    if (images != null && images!.isNotEmpty) {
      contentItems.addAll(images!);
    }

    final List<Map<String, dynamic>> inputMessages = [];

    if (conversationHistory != null && conversationHistory!.isNotEmpty) {
      inputMessages.addAll(conversationHistory!);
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
      // 1. Explicitly unlock the token limit (e.g., allow up to 64k output tokens)
      'max_output_tokens': 128000,

      // 2. Force the GPT-5 model to favor detailed, exhaustive outputs
      'verbosity': 'high',

      // 3. (Optional) Force the model to think harder about your 122 files
      'reasoning': {'effort': 'high'},
      'text': {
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
}

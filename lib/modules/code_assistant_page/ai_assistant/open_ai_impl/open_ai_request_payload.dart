//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';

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
      this.model = 'gpt-5.2-codex',
      this.additionalInstructions = '',
      this.images});

  @override
  Map<String, dynamic> toJson() {
    final List<Map<String, dynamic>> content = [];

    // Append text input
    content.add({
      'type': 'input_text',
      'text': input,
    });

    // Append images if present
    if (images != null && images!.isNotEmpty) {
      content.addAll(images!);
    }

    Map<String, dynamic> output = {
      'model': model,
      'instructions':
          '$instructions. Summarize your work in a short commit message and output it in the commit_message property. $additionalInstructions'
              .trim(),
      'input': [
        {
          'role': 'user',
          'content': content,
        },
      ],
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
//TODO Add `final List<Map<String, dynamic>>? conversationHistory;` and `final List<ProjectFile>? projectFiles;` to the `OpenAiRequestPayload` class. Update the constructor. Rewrite `toJson()` to build the `input` array dynamically: create an `inputMessages` list, add all items from `conversationHistory` if present, and then append the current user message. For the current user message's `content` array, add the `input_text` part, then iterate over `projectFiles` and add `{ 'type': 'input_file', 'name': file.filePath.split('/').last, 'content': file.content }` for each file. Finally, add any `images`.

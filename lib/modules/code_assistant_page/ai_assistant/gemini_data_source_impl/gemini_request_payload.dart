import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';

/// Base payload helper for Google Gemini (GenerateContent) requests.
///
/// This mirrors the OpenAI payload abstraction but produces the Gemini shape:
/// - contents: [{role:"user", parts:[...] }]
/// - generation_config: { response_mime_type: "application/json", response_schema: <JSON Schema> }
///
/// You pass plain text [inputText] plus [instructions].
/// [extraParts] can carry multimodal parts like inline images. These will be PREPENDED to the input text.
class GeminiRequestPayload implements BaseRequestPayload {
  final String instructions;
  final String inputText;
  final List<JsonPropery> properties;
  final String additionalInstructions;

  /// Optional extra content parts, e.g. inline images.
  /// Each part must already be shaped as the Gemini "part" map.
  final List<Map<String, dynamic>> extraParts;

  /// Optional tools configuration, e.g. for Google Search.
  final List<Map<String, dynamic>>? tools;

  GeminiRequestPayload({
    required this.instructions,
    required this.inputText,
    required this.properties,
    this.additionalInstructions = '',
    List<Map<String, dynamic>>? extraParts,
    this.tools,
  }) : extraParts = extraParts ?? const [];

  @override
  String get endpointUrl => '';

  @override
  Map<String, dynamic> toJson() {
    final mergedInstruction = ('${instructions.trim()}\n\n'
            'Summarize your work in a short commit message and output it in the commit_message property.'
            '${additionalInstructions.trim().isEmpty ? '' : '\n\n' + additionalInstructions.trim()}')
        .trim();

    // Combine extra parts (e.g. images) and the main text input
    final List<Map<String, dynamic>> contentParts = [
      ...extraParts,
      {'text': inputText}
    ];

    final payload = <String, dynamic>{
      'system_instruction': {
        'parts': [
          {'text': mergedInstruction}
        ]
      },
      'contents': [
        {
          'parts': contentParts,
        }
      ],
      'generationConfig': {
        'responseMimeType': 'application/json',
        'responseJsonSchema': _buildResponseSchema(properties),
      },
    };

    if (tools != null && tools!.isNotEmpty) {
      payload['tools'] = tools;
    }

    return payload;
  }

  Map<String, dynamic> _buildResponseSchema(List<JsonPropery> props) {
    final Map<String, dynamic> schemaProps = {};
    for (final p in props) {
      schemaProps[p.name] = p.toJson(compatibilityMode: true);
    }
    // Always request commit message like in OpenAI payloads
    schemaProps['commit_message'] = StringPropery('commit_message').toJson();

    final result = {
      'type': 'object',
      'properties': schemaProps,
      'required': [
        ...props.map((e) => e.name),
        'commit_message',
      ],
    };
    return result;
  }

  /// Helper to create an inline image part for Gemini (multimodal).
  static Map<String, dynamic> inlineImagePart({required String base64, String mimeType = 'image/png'}) {
    return {
      'inline_data': {
        'mime_type': mimeType,
        'data': base64.trim(),
      },
    };
  }

  /// Helper to create a text part.
  static Map<String, dynamic> textPart(String text) {
    return {'text': text};
  }
}
//TODO Add `final List<Map<String, dynamic>>? conversationHistory;` and `final List<ProjectFile>? projectFiles;` to `GeminiRequestPayload` and its constructor. In `toJson()`, if `projectFiles` is not null, map each file to `{'text': '// file: ${file.filePath}\n${file.content}'}` and add them to `contentParts`. Build the top-level `contents` array by adding all items from `conversationHistory` (if present) followed by the current user message object containing `contentParts`.

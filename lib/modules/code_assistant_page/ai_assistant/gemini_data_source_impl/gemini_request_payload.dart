import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';

/// Base payload helper for Google Gemini (GenerateContent) requests.
///
/// This mirrors the OpenAI payload abstraction but produces the Gemini shape:
/// - contents: [{role:"user", parts:[...] }]
/// - generation_config: { response_mime_type: "application/json", response_schema: <JSON Schema> }
///
/// You pass plain text [inputText] plus [instructions]. Optional [extraParts]
/// can carry multimodal parts like inline images.
class GeminiRequestPayload implements BaseRequestPayload {
  final String instructions;
  final String inputText;
  final List<JsonPropery> properties;
  final String additionalInstructions;

  /// Optional extra content parts, e.g. inline images.
  /// Each part must already be shaped as the Gemini "part" map.
  final List<Map<String, dynamic>> extraParts;

  GeminiRequestPayload({
    required this.instructions,
    required this.inputText,
    required this.properties,
    this.additionalInstructions = '',
    List<Map<String, dynamic>>? extraParts,
  }) : extraParts = extraParts ?? const [];

  @override
  String get endpointUrl => '';

  @override
  Map<String, dynamic> toJson() {
    final mergedInstruction = ('${instructions.trim()}\n\n'
            'Summarize your work in a short commit message and output it in the commit_message property.'
            '${additionalInstructions.trim().isEmpty ? '' : '\n\n' + additionalInstructions.trim()}')
        .trim();

    return {
      'system_instruction': {
        'parts': [
          {'text': mergedInstruction}
        ]
      },
      'contents': [
        {
          'parts': [
            {'text': inputText}
          ],
        }
      ],
      'generationConfig': {
        'responseMimeType': 'application/json',
        'responseJsonSchema': _buildResponseSchema(properties),
      },
    };
  }

  Map<String, dynamic> _buildResponseSchema(List<JsonPropery> props) {
    final Map<String, dynamic> schemaProps = {};
    for (final p in props) {
      schemaProps[p.name] = p.toJson(compatibilityMode: true);
    }
    // Always request commit message like in OpenAI payloads
    schemaProps['commit_message'] = StringPropery('commit_message', maxLength: 1000).toJson();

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
}
//TODO Modify `GeminiRequestPayload` in `lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart`. Update `toJson` to actually use `extraParts`. The `parts` array in `contents` should be constructed by spreading `extraParts` before the input text part: `[...extraParts, {'text': inputText}]`.

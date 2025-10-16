//beginning of new file. file name: lib/project_planning/open_ai/rate_image_request_payload.dart

import 'package:ai_project_shaper/project_planning/image_rating/image_rating_result.dart';
import 'package:ai_project_shaper/project_planning/open_ai/base_request_payload.dart';
import 'package:ai_project_shaper/project_planning/open_ai/open_ai_json_property.dart';

/// Request payload for rating a user-provided image (base64) against textual requirements
/// using the Responses API (multimodal). The model is instructed to output a strict JSON
/// object schema with: rating [0..1], explanation, improvements_tips.
class RateImageRequestPayload implements BaseRequestPayload {
  final String imageBase64;
  final String requirements;

  RateImageRequestPayload({
    required this.imageBase64,
    required this.requirements,
  });

  @override
  String get endpointUrl => '';

  @override
  Map<String, dynamic> toJson() {
    final List<JsonPropery> properties = ImageRatingResult.payloadProperties();

    //TODO open ai api says the only way to upload an image is 'By providing an image as a Base64-encoded data URL' Fix this.

    return {
      'model': 'gpt-5',
      'instructions': _instructions,
      'input': [
        {
          'role': 'user',
          'content': [
            {
              'type': 'input_image',
              // Provide raw base64 data. If the caller includes a data URI prefix, model should still parse it.
              'image_data': imageBase64,
            },
            {
              'type': 'input_text',
              'text':
                  'Rate the provided image against these requirements (0.0=poor, 10.0=perfect, 7.0=decent).\n\nRequirements to check against:\n$requirements',
            },
          ],
        },
      ],
      'text': {
        'format': {
          'type': 'json_schema',
          'name': 'image_rating',
          'description': 'Normalized rating with explanation and improvement tips',
          'schema': {
            'type': 'object',
            'properties': _createPropertiesNestedMap(properties),
            'required': _createRequiredPropertiesList(properties),
            'additionalProperties': false,
          },
          'strict': true,
        },
      },
    };
  }

  List<String> _createRequiredPropertiesList(List<JsonPropery> properties) {
    return properties.map((p) => p.name).toList(growable: false);
  }

  Map<String, Map<String, dynamic>> _createPropertiesNestedMap(List<JsonPropery> properties) {
    final Map<String, Map<String, dynamic>> result = {};
    for (final p in properties) {
      result[p.name] = p.toJson();
    }
    return result;
  }

  static const String _instructions =
      'You are a strict image reviewer. Analyze the given image and evaluate how well it matches the user requirements.\n'
      '- First, form a quick rubric from the requirements.\n'
      '- Score the image on a 0.0–10.0 scale (0.0=poor, 10.0=perfect, 7.0=decent).\n'
      '- Then normalize that score to a 0.0–1.0 value for the output field "rating" (score/10).\n'
      '- Provide a concise explanation referencing specific visual evidence from the image.\n'
      '- Provide actionable, prioritized improvement tips in plain text.\n'
      'Return only the structured JSON fields requested.';
}

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';

/// Request payload for rating a user-provided image (base64) against textual requirements
/// using the Responses API (multimodal). The model is instructed to output a strict JSON
/// object schema with: rating [0..1], explanation, improvements_tips.
class RateImageRequestPayload implements BaseRequestPayload {
  final String imageBase64;
  final String requirements;

  /// MIME type of the provided base64 image. Used to form the data URL if needed.
  /// Defaults to image/png.
  final String mimeType;

  /// Optional context images to provide additional reference (e.g. style guides).
  final List<Map<String, dynamic>>? additionalContextImages;

  RateImageRequestPayload({
    required this.imageBase64,
    required this.requirements,
    this.mimeType = 'image/png',
    this.additionalContextImages,
  });

  @override
  String get endpointUrl => '';

  @override
  Map<String, dynamic> toJson() {
    final List<JsonPropery> properties = ImageRatingResult.payloadProperties();

    final String imageUrl = _asDataUrl(imageBase64, mimeType);

    final List<Map<String, dynamic>> content = [
      {
        'type': 'input_image',
        'image_url': imageUrl,
      },
      {
        'type': 'input_text',
        'text':
            'Rate the provided image against these requirements (0.0=poor, 10.0=perfect, 7.0=decent).\n\nRequirements to check against:\n$requirements',
      },
    ];

    if (additionalContextImages != null) {
      content.addAll(additionalContextImages!);
    }

    return {
      'model': 'gpt-5',
      'instructions': _instructions,
      'input': [
        {
          'role': 'user',
          'content': content,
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

  String _asDataUrl(String b64, String mime) {
    final trimmed = b64.trim();
    if (trimmed.startsWith('data:') || trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return 'data:$mime;base64,$trimmed';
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

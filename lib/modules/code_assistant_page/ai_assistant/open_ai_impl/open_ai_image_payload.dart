import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/image_generation_options.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';

/// Image generation payload for `images/generations` (gpt-image-2.5).
///
/// `size` is computed from the shared aspect-ratio + resolution vocabulary
/// (see OpenAiImageSize) — the API accepts any WIDTHxHEIGHT inside its
/// constraints, so no fixed-set mapping anymore. quality / background / model
/// come straight from the options (defaults auto/auto/sunburst).
class ImageRequestPayload implements BaseRequestPayload {
  final String prompt;
  final ImageGenerationOptions options;

  ImageRequestPayload({required this.prompt, this.options = const ImageGenerationOptions()});

  @override
  String get endpointUrl => 'https://api.openai.com/v1/images/generations';

  @override
  Map<String, dynamic> toJson() {
    return {
      'model': options.openAiModel,
      'prompt': prompt,
      'n': options.count.clamp(1, 4),
      'size': options.openAiSize.sizeString,
      'quality': options.quality,
      'background': options.background,
      'output_format': 'png',
    };
  }
}

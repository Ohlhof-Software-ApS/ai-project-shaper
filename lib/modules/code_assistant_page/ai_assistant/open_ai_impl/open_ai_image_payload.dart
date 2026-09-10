import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';

/// Image generation payload that targets the images/generations endpoint.
/// Parameters:
/// - prompt: textual description
/// - background: guidance string, e.g., 'transparent' (passed through)
/// - n: number of images to generate
class ImageRequestPayload implements BaseRequestPayload {
  final String prompt;
  final String background;
  final int n;
  final String? aspectRatio;
  final String? resolution;

  ImageRequestPayload({
    required this.prompt,
    this.background = 'auto',
    this.n = 1,
    this.aspectRatio,
    this.resolution,
  });

  @override
  String get endpointUrl => 'https://api.openai.com/v1/images/generations';

  @override
  Map<String, dynamic> toJson() {
    return {
      'model': 'gpt-image-2.5-sunburst',
      'prompt': prompt,
      'n': n,
      'size': mapOpenAiAspectRatio(aspectRatio),
      'background': 'transparent',
      'output_format': 'png',
    };
  }

  String mapOpenAiAspectRatio(String? ratio) {
    if (ratio == '16:9' || ratio == '3:2' || ratio == '21:9') return '1536x1024';
    if (ratio == '9:16' || ratio == '2:3' || ratio == '3:4' || ratio == '4:5') return '1024x1536';
    return '1024x1024';
  }
}

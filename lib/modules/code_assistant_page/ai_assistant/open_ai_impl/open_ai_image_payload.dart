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
  final ImageGenerationAspectRatio aspectRatio;

  ImageRequestPayload({
    required this.prompt,
    this.background = 'auto',
    this.n = 1,
    required this.aspectRatio,
  });

  @override
  String get endpointUrl => 'https://api.openai.com/v1/images/generations';

  @override
  Map<String, dynamic> toJson() {
    return {
      'model': 'gpt-image-1.5',
      'prompt': prompt,
      'n': n,
      'size': aspectRatioToString(aspectRatio),
      'background': 'transparent',
      'output_format': 'png',
    };
  }

  String aspectRatioToString(ImageGenerationAspectRatio aspectRatio) {
    switch (aspectRatio) {
      case ImageGenerationAspectRatio.square:
        return '1024x1024';
      case ImageGenerationAspectRatio.landscape:
        return '1536x1024';
      case ImageGenerationAspectRatio.portrait:
        return '1024x1536';
    }
  }
}
//TODO Update `ImageRequestPayload` to use `String? aspectRatio` and `String? resolution`. Add a `mapOpenAiAspectRatio(String? ratio)` method returning '1536x1024' (for 16:9, 3:2, 21:9), '1024x1536' (for 9:16, 2:3, 3:4, 4:5), and '1024x1024' as fallback. Use the mapped aspect ratio string in the JSON payload `size` property.

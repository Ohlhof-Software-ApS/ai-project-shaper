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

  ImageRequestPayload({
    required this.prompt,
    this.background = 'auto',
    this.n = 1,
  });

  @override
  String get endpointUrl => 'https://api.openai.com/v1/images/generations';

  @override
  Map<String, dynamic> toJson() {
    return {
      'model': 'gpt-image-1.5',
      'prompt': prompt,
      'n': n,
      'size': '1024x1536',
      'background': 'transparent',
    };
  }
}

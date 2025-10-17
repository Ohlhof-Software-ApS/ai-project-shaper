//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/project_planning/open_ai/open_ai_image_payload.dart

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
      'model': 'gpt-image-1',
      'prompt': prompt,
      'n': n,
      // Ensure API returns base64 content that our consumer expects
      // 'response_format': 'b64_json',
      // Optional, forwarded param for caller semantics
      'background': background,
    };
  }
}

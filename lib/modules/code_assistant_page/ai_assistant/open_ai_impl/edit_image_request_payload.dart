import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';

class EditImageRequestPayload implements BaseRequestPayload {
  final String prompt;
  final List<Map<String, dynamic>> images;
  final String background;
  final int n;

  EditImageRequestPayload({
    required this.prompt,
    required this.images,
    this.background = 'auto',
    this.n = 1,
  });

  @override
  String get endpointUrl => 'https://api.openai.com/v1/images/edits';

  @override
  Map<String, dynamic> toJson() {
    return {
      'model': 'gpt-image-1.5',
      'prompt': prompt,
      'n': n,
      'size': '1536x1024',
      'background': 'transparent',
      'image': images,
    };
  }
}

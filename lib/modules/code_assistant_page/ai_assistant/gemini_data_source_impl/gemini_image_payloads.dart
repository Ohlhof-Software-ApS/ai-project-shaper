import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart';

/// Multimodal payloads for Gemini.
class GeminiImagePayloads {
  GeminiImagePayloads._();

  /// Builds a multimodal payload (inline image + text) to rate an image.
  static GeminiRequestPayload rateImage({required String base64, required String requirements, String mimeType = 'image/png'}) {
    final instr = _rateImageInstructions;
    final props = ImageRatingResult.payloadProperties();
    final part = GeminiRequestPayload.inlineImagePart(base64: base64, mimeType: mimeType);
    return GeminiRequestPayload(
      instructions: instr,
      inputText: 'Rate the provided image against these requirements on a 0.0–10.0 scale and normalize to 0.0–1.0 for the rating field. Requirements:\n$requirements',
      properties: props,
      extraParts: [part],
    );
  }

  static const String _rateImageInstructions =
      'You are a strict image reviewer. Analyze the given image and evaluate how well it matches the user requirements.\n'
      '- First, form a quick rubric from the requirements.\n'
      '- Score the image on a 0.0–10.0 scale (0.0=poor, 10.0=perfect, 7.0=decent).\n'
      '- Then normalize that score to a 0.0–1.0 value for the output field "rating" (score/10).\n'
      '- Provide a concise explanation referencing specific visual evidence from the image.\n'
      '- Provide actionable, prioritized improvement tips in plain text.\n'
      'Return only the structured JSON fields requested.';
}

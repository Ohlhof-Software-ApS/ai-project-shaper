import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';

/// Payload to craft a single Black Forest (Flux) artwork prompt based on user input
/// and a selected artwork preset. The model returns a concise artwork name and
/// a single prompt string optimized for Flux.
class CreateBfArtworkPromptRequestPayload extends OpenAiRequestPayload {
  CreateBfArtworkPromptRequestPayload({
    required String input,
    required String artworkPresetInstructions,
  }) : super(
          input: input,
          instructions: _buildInstructions(artworkPresetInstructions),
          outputName: 'bf_artwork_prompt',
          outputObjectDescription: 'Black Forest prompt with name',
          properties: [
            StringPropery('name', maxLength: 200),
            StringPropery('bfPrompt', maxLength: 4000),
          ],
        );

  static String _buildInstructions(String preset) {
    return 'You are a prompt engineer for Black Forest (Flux).\n'
        'Craft a single, high‑quality prompt (bfPrompt) optimized for Flux using the following style preset and guardrails:\n'
        '$preset\n\n'
        '- Based on the user input, infer a concise, memorable artwork name (output field: name).\n'
        '- If the user input is vague, introduce tasteful creative variety while staying coherent.\n'
        '- The output must be strictly the requested JSON fields.';
  }
}

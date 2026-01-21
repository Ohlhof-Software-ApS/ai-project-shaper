import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';

/// Payload to craft a single Black Forest (Flux) artwork prompt based on user input
/// and a selected artwork preset. The model returns a concise artwork name and
/// a single prompt string optimized for Flux.
class CreateBfArtworkPromptRequestPayload extends OpenAiRequestPayload {
  CreateBfArtworkPromptRequestPayload({
    required super.input,
    required String artworkPresetInstructions,
    super.images,
  }) : super(
          instructions: _buildInstructions(artworkPresetInstructions),
          outputName: 'bf_artwork_prompt',
          outputObjectDescription: 'Black Forest prompt with name',
          properties: [
            StringPropery('name', maxLength: 200),
            StringPropery('bfPrompt', maxLength: 400),
          ],
        );

  static String _buildInstructions(String preset) {
    return 'You are a prompt engineer for Black Forest (Flux).\n'
        'Craft a single, high‑quality prompt (bfPrompt) optimized for Flux using the following style preset and guardrails:\n'
        '- Based on the user input, infer a concise, memorable artwork name (output field: name).\n'
        'The output must follow this structure "HD cel-shaded x hand-painted somber fantasy. {short character description max 10 words} in {short description about attire, clothes, weapons, skin/scales and other visuals for creatures etc., max 10 words no full sentences}, {short info about stance, emotions, impressions, mood etc., max 10 words}. {color palette adjective to use in a singleword with dashes e.g. grayscale-red-highlights} palette, {information about background, scene, lighting visual effects, max 10 words, ideally ~5}. Character-first portrait, bright key + soft fill, warm rim; lifted midtones, crisp speculars. Background muted and desaturated with shallow DOF and light mist, clear negative space, crisp silhouette, painterly brushes, no border."';
  }
}

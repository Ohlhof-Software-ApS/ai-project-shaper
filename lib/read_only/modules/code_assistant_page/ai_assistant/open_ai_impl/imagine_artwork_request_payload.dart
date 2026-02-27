import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';

/// Payload to imagine a rich character or scene description from a short user input.
///
/// The model should expand on missing details and produce a single markdown-friendly
/// description string. For characters include: background, lore/origin, attire,
/// abilities/weapons, pose, mood. For scenes include: place, atmosphere, time, events
/// in progress, composition hints. Keep it coherent and specific.
class ImagineArtworkRequestPayload extends OpenAiRequestPayload {
  ImagineArtworkRequestPayload({required super.input, super.images})
      : super(
          instructions: _instructions,
          outputName: 'artwork_imagination',
          outputObjectDescription: 'Imagined artwork description',
          properties: [
            StringPropery('description'),
          ],
        );

  static const String _instructions =
      'You imagine a vivid, creative character or scene description based on the user input.\n'
      '- If the subject is a character: include a short background/lore, attire/gear, abilities or weapons, distinctive traits, typical pose or action, and overall mood.\n'
      '- If the subject is a scene: describe the place, atmosphere, time of day/weather, what is happening (events), composition focus, and mood.\n'
      '- Resolve vagueness by adding tasteful, coherent details. Avoid copyrighted characters or logos.\n'
      '- Write a single concise yet rich paragraph or two, suitable for feeding into downstream prompt engineering.\n'
      'Return only the requested JSON fields.';
}

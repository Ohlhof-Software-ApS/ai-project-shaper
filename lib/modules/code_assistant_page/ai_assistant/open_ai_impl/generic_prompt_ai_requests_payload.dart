import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';

class GenericPromptRequestPayload extends OpenAiRequestPayload {
  GenericPromptRequestPayload({
    required super.input,
    super.additionalInstructions,
    super.images,
    List<Map<String, dynamic>>? conversationHistory,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
  }) : super(
          instructions:
              ''''You are a generic digital assistant, you are given a text input and should try help the user with whatever he or she asked for. Output in human readable text, formatted in markdown. The answer can contain code if that has been asked for, but the focus is about helping, explaining, structuring in regards to the question/text input. The property for your answer is called content.'
              ''',
          outputName: 'generic_response',
          outputObjectDescription: 'A generic markdown response',
          properties: SimpleTextResult.payloadProperties(),
          conversationHistory: conversationHistory,
          projectFiles: projectFiles,
          contextSections: contextSections,
        );
}

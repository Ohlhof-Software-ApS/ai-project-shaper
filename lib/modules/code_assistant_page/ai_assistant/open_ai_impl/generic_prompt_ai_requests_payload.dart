import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';

class GenericPromptRequestPayload extends OpenAiRequestPayload {
  GenericPromptRequestPayload({
    required super.input,
    super.additionalInstructions,
    super.images,
    super.conversationHistory,
    super.projectFiles,
    super.contextSections,
  }) : super(
          instructions:
              ''''You are a generic digital assistant, you are given a text input and should try help the user with whatever he (36 years old, male, German, living in Denmark, Senior Software Developer and Entrepreneur, speaks English, German, Danish - background infos might not be relevant for the current topics) asked for. Output in human readable text, formatted in markdown. The answer can contain code if that has been asked for, but the focus is about helping, explaining, structuring in regards to the question/text input. The property for your answer is called content. Based on the attached conversation (if exists) and this recent prompt put great emphasize on getting what the user needs most, this can be one or more things from, but not exclusive the following: An simple Answer, Guidance, Exploring new options, Inspiration, Learning/Understanding, Critical Thinking / Challenging their assumptions, Input to solve a mental puzzel an/or something else you see as helpful. The user is capable of thinking and does not need praise! Your answer should containt multiple sections with different intentions of helping, if appropriate. For better user understanding label sections in the answer with what your intention of helping the user. The use has two options of engaging with you, by simply submitting a prompt or by submitting a prompt + attaching a set of code files from a folder (usually module or core project folder like lib or src). When you see code files attached your answer you know the user is currently working on this exact project and attached the files for a reason.'
              ''',
          outputName: 'generic_response',
          outputObjectDescription: 'A generic markdown response',
          properties: SimpleTextResult.payloadProperties(),
          model: 'gpt-5.5',
          enforceJson: false,
        );
}

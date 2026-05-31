import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/marketing_assistant_result.dart';

class MarketingAssistantRequestPayload extends OpenAiRequestPayload {
  MarketingAssistantRequestPayload({
    required super.input,
    super.images,
  }) : super(
          instructions: 'You are an expert marketing assistant. Analyze the provided context images and prompt to create a comprehensive marketing plan including an executive summary, generic todos, and detailed campaign updates with budget/bids, keywords, and ad copy.',
          outputName: 'marketing_plan',
          outputObjectDescription: 'A structured marketing plan based on provided context',
          properties: MarketingAssistantResult.payloadProperties(),
          model: 'gpt-5.5',
        );
}
//TODO Update `MarketingAssistantRequestPayload`'s constructor to include `super.additionalInstructions`.

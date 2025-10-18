import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';

class BlackForestDsImpl extends AiDataSource {
  @override
  Future<CodeUpdateResult> askForRefactoring(String prompt) {
    // : implement askForRefactoring
    throw UnimplementedError();
  }

  @override
  Future<CodeUpdateResult> codeAllInOne(String input) {
    // : implement codeAllInOne
    throw UnimplementedError();
  }

  @override
  Future<CodeUpdateResult> codeAllInOneGame(String input) {
    // : implement codeAllInOneGame
    throw UnimplementedError();
  }

  @override
  Future<CodeResult> codeFunctionality(String prompt) {
    // : implement codeFunctionality
    throw UnimplementedError();
  }

  @override
  Future<CodeResult> codeUi(String prompt) {
    // : implement codeUi
    throw UnimplementedError();
  }

  @override
  Future<CodeUpdateResult> continueCode(String input) {
    // : implement continueCode
    throw UnimplementedError();
  }

  @override
  Future<ImageResult> createImage(String input, {int n = 1, String background = ''}) {
    final usedApiKey = kBlackForestAiApiKey;
    //TODO implement create image workflow for the Black Forest Flux image generation model flow putting in a prompt, receiving the pollen_url and poll until a result is available. Then download the file and convert it to a matching ImageResult.
    throw UnimplementedError();
  }

  @override
  Future<Summary> createSummary({required String newPrompt, String? existingSummary}) {
    // : implement createSummary
    throw UnimplementedError();
  }

  @override
  Future<CodeEvaluationResult> evaluateCode(String input) {
    // : implement evaluateCode
    throw UnimplementedError();
  }

  @override
  Future<ImageRatingResult> rateImage({required String imageBase64, required String requirements}) {
    // : implement rateImage
    throw UnimplementedError();
  }

  @override
  Future<Rating> rateInput(String prompt) {
    // : implement rateInput
    throw UnimplementedError();
  }

  @override
  Future<List<String>> searchForInspiration(String description) {
    // : implement searchForInspiration
    throw UnimplementedError();
  }
}

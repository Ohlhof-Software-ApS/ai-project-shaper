import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_prompt_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';

//PLAN implement Google's Ai gemini for text and image generation to match functionality of the open ai implementation. Create own set of payload abstractions to enable easy configuration for new services like I implemented for the various files in the open_ai_impl folder (so all files with).

class GeminiDataSource extends AiDataSource {
  @override
  Future<CodeUpdateResult> askForRefactoring(String prompt) {
    // TODO: implement askForRefactoring
    throw UnimplementedError();
  }

  @override
  Future<CodeUpdateResult> codeAllInOne(String input) {
    // TODO: implement codeAllInOne
    throw UnimplementedError();
  }

  @override
  Future<CodeUpdateResult> codeAllInOneGame(String input) {
    // TODO: implement codeAllInOneGame
    throw UnimplementedError();
  }

  @override
  Future<CodeUpdateResult> codeAllInOneWeb(String input) {
    // TODO: implement codeAllInOneWeb
    throw UnimplementedError();
  }

  @override
  Future<CodeResult> codeFunctionality(String prompt) {
    // TODO: implement codeFunctionality
    throw UnimplementedError();
  }

  @override
  Future<CodeResult> codeUi(String prompt) {
    // TODO: implement codeUi
    throw UnimplementedError();
  }

  @override
  Future<CodeUpdateResult> continueCode(String input) {
    // TODO: implement continueCode
    throw UnimplementedError();
  }

  @override
  Future<ArtworkPromptResult> createBfArtworkPrompt(
      {required String input, required String artworkPresetInstructions}) {
    // TODO: implement createBfArtworkPrompt
    throw UnimplementedError();
  }

  @override
  Future<ImageResult> createImage(String input, {int n = 1, String background = 'transparent'}) {
    // TODO: implement createImage
    throw UnimplementedError();
  }

  @override
  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64,
      {double imagePromptStrength = 0.1}) {
    // TODO: implement createImageFromImage
    throw UnimplementedError();
  }

  @override
  Future<Summary> createSummary({required String newPrompt, String? existingSummary}) {
    // TODO: implement createSummary
    throw UnimplementedError();
  }

  @override
  Future<CodeEvaluationResult> evaluateCode(String input) {
    // TODO: implement evaluateCode
    throw UnimplementedError();
  }

  @override
  Future<ArtworkDescriptionResult> imagineArtwork({required String input, String? context}) {
    // TODO: implement imagineArtwork
    throw UnimplementedError();
  }

  @override
  Future<CodePlanResult> planImplementation(String input) {
    // TODO: implement planImplementation
    throw UnimplementedError();
  }

  @override
  Future<ImageRatingResult> rateImage({required String imageBase64, required String requirements}) {
    // TODO: implement rateImage
    throw UnimplementedError();
  }

  @override
  Future<Rating> rateInput(String prompt) {
    // TODO: implement rateInput
    throw UnimplementedError();
  }

  @override
  Future<CodePlanResult> reviewImplementation({required String input, required String acceptanceCriteria}) {
    // TODO: implement reviewImplementation
    throw UnimplementedError();
  }

  @override
  Future<List<String>> searchForInspiration(String description) {
    // TODO: implement searchForInspiration
    throw UnimplementedError();
  }

  @override
  Future<ImageResult> updateImage({required String prompt, required String imagePromptBase64}) {
    // TODO: implement updateImage
    throw UnimplementedError();
  }
}
//TODO Implement GeminiDataSource methods to parity-match AiDataSource using GeminiApiClient + payloads. For each method, build payload, post, extract first JSON, and construct the corresponding *Result (CodeResult, CodeUpdateResult, CodePlanResult, CodeEvaluationResult, ImageRatingResult, ArtworkPromptResult, ArtworkDescriptionResult). For createImage/createImageFromImage/updateImage: wire to optional imagegeneration endpoint; otherwise throw UnimplementedError with a clear message that BlackForest is the default for images. Use ProjectConfigProvider.currentAdditional like OpenAI.

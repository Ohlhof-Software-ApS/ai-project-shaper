import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_prompt_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_api_client.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';
import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';

class BlackForestDatasourceImpl extends AiDataSource {
  @override
  Future<CodeUpdateResult> askForRefactoring(String prompt) => throw UnimplementedError();

  @override
  Future<CodeUpdateResult> codeAllInOne(String input) => throw UnimplementedError();

  @override
  Future<CodeUpdateResult> codeAllInOneGame(String input) => throw UnimplementedError();

  @override
  Future<CodeResult> codeFunctionality(String prompt) => throw UnimplementedError();

  @override
  Future<CodeResult> codeUi(String prompt) => throw UnimplementedError();

  @override
  Future<CodeUpdateResult> continueCode(String input) => throw UnimplementedError();

  @override
  Future<ImageResult> createImage(String input, {int n = 1, String background = ''}) async {
    final usedApiKey = kBlackForestAiApiKey;
    if (usedApiKey.isEmpty) {
      throw UnauthorizedException('Black Forest AI API key is missing. Please provide kBlackForestAiApiKey.');
    }

    final client = BlackForestApiClient(apiKey: usedApiKey);
    final result = await client.generateFluxImage(prompt: input);
    return result;
  }

  @override
  Future<Summary> createSummary({required String newPrompt, String? existingSummary}) =>
      throw UnimplementedError();

  @override
  Future<CodeEvaluationResult> evaluateCode(String input) => throw UnimplementedError();

  @override
  Future<ImageRatingResult> rateImage({required String imageBase64, required String requirements}) =>
      throw UnimplementedError();

  @override
  Future<Rating> rateInput(String prompt) => throw UnimplementedError();

  @override
  Future<List<String>> searchForInspiration(String description) => throw UnimplementedError();

  @override
  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64,
      {double imagePromptStrength = 0.1}) async {
    final usedApiKey = kBlackForestAiApiKey;
    if (usedApiKey.isEmpty) {
      throw UnauthorizedException('Black Forest AI API key is missing. Please provide kBlackForestAiApiKey.');
    }

    final client = BlackForestApiClient(apiKey: usedApiKey);
    final result = await client.generateFluxImage(
      prompt: prompt,
      imagePromptBase64: imagePromptBase64,
      imagePromptStrength: imagePromptStrength,
    );
    return result;
  }

  @override
  Future<ImageResult> updateImage({required String prompt, required String imagePromptBase64}) async {
    final usedApiKey = kBlackForestAiApiKey;
    if (usedApiKey.isEmpty) {
      throw UnauthorizedException('Black Forest AI API key is missing. Please provide kBlackForestAiApiKey.');
    }

    final client = BlackForestApiClient(apiKey: usedApiKey);
    final result = await client.generateFluxImage(
      prompt: prompt,
      imagePromptBase64: imagePromptBase64,
      updateImage: true,
    );
    return result;
  }

  @override
  Future<CodeUpdateResult> codeAllInOneWeb(String input) => throw UnimplementedError();

  @override
  Future<CodePlanResult> planImplementation(String input) => throw UnimplementedError();

  @override
  Future<CodePlanResult> reviewImplementation({required String input, required String acceptanceCriteria}) =>
      throw UnimplementedError();

  @override
  Future<ArtworkPromptResult> createArtworkPrompt(
          {required String input, required String artworkPresetInstructions}) =>
      throw UnimplementedError();

  @override
  Future<ArtworkDescriptionResult> imagineArtwork({required String input, String? context}) =>
      throw UnimplementedError();

  @override
  Future<SimpleTextResult> genericPrompt(String prompt) => throw UnimplementedError();
}
//TODO Update `BlackForestDatasourceImpl` in `lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart` to match the new `AiDataSource` signatures (accept `contextImages` but ignore them).

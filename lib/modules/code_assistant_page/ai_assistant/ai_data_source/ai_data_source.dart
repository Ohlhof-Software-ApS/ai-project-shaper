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
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';

/// Abstract AI data source interface used across the app.
abstract class AiDataSource {
  Future<Rating> rateInput(String prompt);

  Future<Summary> createSummary({required String newPrompt, String? existingSummary});

  Future<List<String>> searchForInspiration(String description);

  Future<CodeResult> codeUi(String prompt);
  Future<CodeResult> codeFunctionality(String prompt);
  Future<CodeUpdateResult> askForRefactoring(String prompt);
  Future<CodeUpdateResult> codeAllInOne(String input);

  Future<CodeUpdateResult> codeAllInOneGame(String input);
  Future<CodeUpdateResult> codeAllInOneWeb(String input);
  Future<CodeUpdateResult> continueCode(String input);
  Future<CodeEvaluationResult> evaluateCode(String input);
  Future<CodePlanResult> planImplementation(String input);
  Future<CodePlanResult> reviewImplementation({required String input, required String acceptanceCriteria});

  Future<ImageResult> createImage(String input, {int n = 1, String background});

  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64,
      {double imagePromptStrength = 0.1});

  Future<ImageResult> updateImage({required String prompt, required String imagePromptBase64});

  Future<ImageRatingResult> rateImage({required String imageBase64, required String requirements});

  Future<ArtworkPromptResult> createArtworkPrompt(
      {required String input, required String artworkPresetInstructions});

  /// New: imagine a rich character/scene description to seed the artwork pipeline.
  Future<ArtworkDescriptionResult> imagineArtwork({required String input, String? context});

  /// Generic prompt response.
  Future<SimpleTextResult> genericPrompt(String prompt);
}
//TODO Update `AiDataSource` in `lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart`. Add named parameter `{List<ContextImage>? contextImages}` to all methods that involve text generation or planning (e.g., `codeUi`, `codeFunctionality`, `planImplementation`, `genericPrompt`, etc.).

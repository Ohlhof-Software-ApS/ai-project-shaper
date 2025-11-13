//beginning of new file. file name: lib/project_planning/generated/ai_data_source.dart

// Models are imported from their own files
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';

import '../project_brainstorming/rating.dart';
import '../project_brainstorming/summary.dart';

// Abstract AI data source interface.
// Defines the contract the business logic depends on.
abstract class AiDataSource {
  /// Rates the user's input quality for planning clarity (0.0–10.0).
  /// Returns a structured Rating.
  Future<Rating> rateInput(String prompt);

  /// Creates or updates a project summary from a new prompt and an optional existing summary.
  /// Returns a structured Summary with optimized and markdown descriptions and modules.
  Future<Summary> createSummary({
    required String newPrompt,
    String? existingSummary,
  });

  /// Performs a web search for inspiration and ideas given a project description.
  /// Returns up to N distilled ideas.
  Future<List<String>> searchForInspiration(String description);

  Future<CodeResult> codeUi(String prompt);
  Future<CodeResult> codeFunctionality(String prompt);
  Future<CodeUpdateResult> askForRefactoring(String prompt);
  Future<CodeUpdateResult> codeAllInOne(String input);

  // relevant functions

  Future<CodeUpdateResult> codeAllInOneGame(String input);
  Future<CodeUpdateResult> codeAllInOneWeb(String input);
  Future<CodeUpdateResult> continueCode(String input);
  Future<CodeEvaluationResult> evaluateCode(String input);
  Future<CodePlanResult> planImplementation(String input);
  Future<CodePlanResult> reviewImplementation({required String input, required String acceptanceCriteria});

  Future<ImageResult> createImage(String input, {int n = 1, String background});

  Future<ImageResult> createImageFromImage(
    String prompt,
    String imagePromptBase64, {
    double imagePromptStrength = 0.1,
  });

  Future<ImageResult> updateImage({required String prompt, required String imagePromptBase64});

  // New: Rate an image against requirements.
  // Input: base64 encoded image data (PNG/JPG) without data URI prefix if possible,
  // and a textual description of the requirements to rate against.
  // Output: normalized rating [0.0..1.0], explanation and improvement tips.
  Future<ImageRatingResult> rateImage({
    required String imageBase64,
    required String requirements,
  });
}
//TODO Add method to AiDataSource: Future<ArtworkPromptResult> createBfArtworkPrompt({required String input, required String artworkPresetInstructions}); Update imports if needed so this compiles without introducing UI dependencies into the core layer.
//TODO Add the new API to the interface: in AiDataSource (lib/project_planning/generated/ai_data_source.dart), declare Future<ArtworkPromptResult> createBfArtworkPrompt({required String input, required String artworkPresetInstructions}); and import the result model. Keep the interface free of UI imports.

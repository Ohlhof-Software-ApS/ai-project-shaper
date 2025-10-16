// Models are imported from their own files
import 'package:ai_project_shaper/project_planning/code_results_new/code_evaluation_result.dart';
import 'package:ai_project_shaper/project_planning/code_results_new/code_result.dart';
import 'package:ai_project_shaper/project_planning/code_results_new/code_update_result.dart';
import 'package:ai_project_shaper/project_planning/code_results_new/image_result.dart';

import 'rating.dart';
import 'summary.dart';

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
  Future<CodeUpdateResult> continueCode(String input);
  Future<CodeEvaluationResult> evaluateCode(String input);

  Future<ImageResult> createImage(String input);

  //TODO create a rateImage function and implement it in the OpenAiDataSource. Create Payload and Result classes fitting the current theme of how other payloads and results work. Utilize the create model response endpoint but put in an image in base 64 to the api with an instruction saying the image should be rated (0.0 poor - 10.0 perfect match, with 7.0 being decent enough) against the given requirements and then the requiremens to check against as user iput text if possible. The output needs to be structured and contain a rating property 0.0 - 1.0. and a explanation propery and a improvements_tips propery. Integrate this function along the whole data source flow in and out from payload over call to result.
}

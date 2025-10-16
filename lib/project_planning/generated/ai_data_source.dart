// Models are imported from their own files
import 'package:ai_project_shaper/project_planning/code_results_new/code_evaluation_result.dart';
import 'package:ai_project_shaper/project_planning/code_results_new/code_result.dart';
import 'package:ai_project_shaper/project_planning/code_results_new/code_update_result.dart';

import 'rating.dart';
import 'summary.dart';

//TODO implement the createImage function in the OpenAiDataSource. Keep the unified interface of an abstract Payload class, but enable having image request payloads and text generation payloads both sharing the toJson function used to form the body in the _post method in the OpenAiDataSource.
//TODO make the new ImageRequestPayload have the parameters String prompt, String background, int n.
//TODO look for the b64_json value in the result example below to create the result object and decode and write to file.:
/* example image response
{
  "created": 1713833628,
  "data": [
    {
      "b64_json": "..."
    }
  ],
  "usage": {
    "total_tokens": 100,
    "input_tokens": 50,
    "output_tokens": 50,
    "input_tokens_details": {
      "text_tokens": 10,
      "image_tokens": 40
    }
  }
}
*/
//TODO create ImageResult class following the example of other PersistableResults. Must convert the base64 string into a png image. Should save the image in {projectRootPath}/assets/generated/yyyyMMddHHmmss.png creating the datetime during saving.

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
}

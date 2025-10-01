// Models are imported from their own files
import 'package:ai_project_shaper/project_planning/code_result_old/code_results.dart';
import 'package:ai_project_shaper/project_planning/generated/code_result.dart';

import 'rating.dart';
import 'summary.dart';

// Abstract AI data source interface.
// Defines the contract the business logic depends on.
abstract class AiDataSource {
  /// Rates the user's input quality for planning clarity (0.0–10.0).
  /// Returns a structured Rating.
  Future<Rating> rateInput(String prompt);

  /// Creates or updates a project summary from a new prompt and an optional existing summary.
  /// Returns a structured Summary with optimized and markdown descriptions and features.
  Future<Summary> createSummary({
    required String newPrompt,
    String? existingSummary,
  });

  /// Performs a web search for inspiration and ideas given a project description.
  /// Returns up to N distilled ideas.
  Future<List<String>> searchForInspiration(String description);

  Future<CodeResult> codeUi(String prompt);
  Future<CodeResult> codeFunctionality(String prompt);
  Future<CodeRefactoringResult> askForRefactoring(String prompt);
  Future<CodeRefactoringResult> continueCode(String input);
}

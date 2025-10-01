// ai_data_source.dart

/// Data source responsible for calling AI services. Implementations can call
/// OpenAI, Azure OpenAI, or any LLM provider.
abstract class AiDataSource {
  // Rates the user's input quality for planning clarity (0.0–10.0).
  Future<AiRating> rateInput(String prompt);

  // Creates or updates a project summary from a new prompt and an optional existing summary.
  Future<AiSummary> createSummary({
    required String newPrompt,
    String? existingSummary,
  });

  // Performs a web search for inspiration and ideas given a project description.
  Future<List<String>> searchForInspiration(String description);

  Future<CodeResult> codeUi(String prompt);
  Future<CodeResult> codeFunctionality(String prompt);
  Future<CodeRefactoringResult> askForRefactoring(String prompt);

  // Added: unified plan proposal endpoint used by orchestrator for update/auto-complete.
  Future<AiSummary> proposeUpdatedPlan({
    String? prompt,
    required String description,
    required List<AiFeature> features,
    double? currentScore,
    List<String>? inspirations,
  });
}

class AiRating {
  final double score; // 0.0 - 10.0
  final String reasoning;
  final String guidance;
  AiRating({required this.score, required this.reasoning, required this.guidance});
}

class AiFeature {
  final String name;
  final String description;
  final bool isCore;
  AiFeature({required this.name, required this.description, required this.isCore});
}

class AiSummary {
  final String optimizedDescription;
  final String markdownDescription;
  final List<AiFeature> features;
  AiSummary({
    required this.optimizedDescription,
    required this.markdownDescription,
    required this.features,
  });
}

class CodeResult {
  final String code;
  final String language;
  CodeResult({required this.code, required this.language});
}

class CodeRefactoringResult {
  final String diff; // e.g., unified diff
  final String rationale;
  CodeRefactoringResult({required this.diff, required this.rationale});
}

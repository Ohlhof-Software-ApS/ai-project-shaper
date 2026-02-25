import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_prompt_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/screenshot_review_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';

/// Abstract AI data source interface used across the app.
/// Methods now accept an optional list of [ContextImage]s for general context.
///
/// Structured context rollout:
/// - [ProjectSnapshotContext] can be passed to plan/update/review/evaluate/QA methods
///   so providers can attach project files as discrete entries instead of one giant blob.
/// - [conversationHistoryJson] is currently only relevant for plan generation.
enum ImageGenerationAspectRatio {
  square,
  landscape,
  portrait,
}

abstract class AiDataSource {
  Future<Rating> rateInput(String prompt, {List<ContextImage>? contextImages});

  Future<Summary> createSummary(
      {required String newPrompt, String? existingSummary, List<ContextImage>? contextImages});

  Future<List<String>> searchForInspiration(String description, {List<ContextImage>? contextImages});

  Future<CodeResult> codeUi(String prompt, {List<ContextImage>? contextImages});
  Future<CodeResult> codeFunctionality(String prompt, {List<ContextImage>? contextImages});
  Future<CodeUpdateResult> askForRefactoring(String prompt, {List<ContextImage>? contextImages});
  Future<CodeUpdateResult> codeAllInOne(String input, {List<ContextImage>? contextImages});

  Future<CodeUpdateResult> codeAllInOneGame(String input, {List<ContextImage>? contextImages});
  Future<CodeUpdateResult> codeAllInOneWeb(String input, {List<ContextImage>? contextImages});

  Future<CodeUpdateResult> continueCode(
    String input, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  });

  Future<CodeEvaluationResult> evaluateCode(
    String input, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  });

  Future<CodePlanResult> planImplementation(
    String input, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
    String? conversationHistoryJson,
  });

  Future<CodePlanResult> reviewImplementation({
    required String input,
    required String acceptanceCriteria,
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  });

  Future<ImageResult> createImage(
    String input, {
    int n = 1,
    String background,
    ImageGenerationAspectRatio aspectRatio,
    List<ContextImage>? contextImages,
  });

  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64,
      {double imagePromptStrength = 0.1, List<ContextImage>? contextImages});

  Future<ImageResult> updateImage(
      {required String prompt, required String imagePromptBase64, List<ContextImage>? contextImages});

  Future<ImageRatingResult> rateImage(
      {required String imageBase64, required String requirements, List<ContextImage>? contextImages});

  Future<ArtworkPromptResult> createArtworkPrompt(
      {required String input, required String artworkPresetInstructions, List<ContextImage>? contextImages});

  /// New: imagine a rich character/scene description to seed the artwork pipeline.
  Future<ArtworkDescriptionResult> imagineArtwork(
      {required String input, String? context, List<ContextImage>? contextImages});

  /// Generic prompt response.
  /// [conversationHistoryJson] is a JSON list of message objects.
  /// [projectSnapshotContext] holds snapshot text or a note if already provided.
  Future<SimpleTextResult> genericPrompt(
    String prompt, {
    List<ContextImage>? contextImages,
    bool useGoogleSearch = false,
    String? conversationHistoryJson,
    ProjectSnapshotContext? projectSnapshotContext,
  });

  // QA Flow methods
  Future<CodePlanResult> reviewTests(
    String input,
    String qaInstructions, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  });

  Future<CodeUpdateResult> implementTests(
    String input, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  });

  Future<ScreenshotReviewResult> reviewScreenshot(String base64Image, String contextArgs);
  Future<SimpleTextResult> summarizeQa(String executionLog, {String? desiredFileName});
  Future<SimpleTextResult> summarizeQaUpdate(String updateLog, {String? desiredFileName});

  // New QA Plan Flow
  Future<CodePlanResult> planQaUpdates(
    String input,
    String qaInstructions, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  });

  Future<CodePlanResult> reviewTestImplementation(
    String input,
    String acceptanceCriteria, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  });
}

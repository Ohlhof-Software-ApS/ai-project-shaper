import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/marketing_assistant_result.dart';

/// Abstract AI data source interface used across the app.
/// Methods now accept an optional list of [ContextImage]s for general context.
///
/// - [conversationHistoryJson] is currently only relevant for plan generation.
abstract class AiDataSource {
  String get projectRoot;
  String get additionalInstructions;
  Future<CodeUpdateResult> continueCode({
    List<ContextImage>? contextImages,
    required List<ProjectFile> projectFiles,
    List<String>? contextSections,
    List<String>? scopeFolderPaths,
  });

  Future<CodePlanResult> planImplementation(
    String input, {
    List<ContextImage>? contextImages,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
    String? conversationHistoryJson,
    List<String>? scopeFolderPaths,
  });
  Future<CodePlanResult> reviewImplementation({
    required String input,
    required String acceptanceCriteria,
    List<ContextImage>? contextImages,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
    List<String>? scopeFolderPaths,
  });

  Future<ImageResult> createImage(
    String input, {
    int n = 1,
    String background,
    String? aspectRatio,
    String? resolution,
    List<ContextImage>? contextImages,
  });

  /// New: imagine a rich character/scene description to seed the artwork pipeline.
  Future<ArtworkDescriptionResult> imagineArtwork({required String input, List<ContextImage>? contextImages});

  /// Generic prompt response.
  /// [conversationHistoryJson] is a JSON list of message objects.
  Future<SimpleTextResult> genericPrompt(
    String prompt, {
    List<ContextImage>? contextImages,
    bool useGoogleSearch = false,
    String? conversationHistoryJson,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
  });

  Future<MarketingAssistantResult> marketingAssistant(String prompt,
      {required List<ContextImage> contextImages});
}
//TODO Refactor AI Data Sources to use `ProjectConfigSnapshot` for strict scope resolution. Start in `AiDataSource` and apply to `GeminiDataSource` and `OpenAiDataSource`: 1. Update `AiDataSource` methods (`continueCode`, `planImplementation`, `reviewImplementation`) to accept a `ProjectConfigSnapshot? configSnapshot` parameter. 2. In `GeminiDataSource` and `OpenAiDataSource`, update the `_resolvePromptScopes` method to accept `ProjectConfigSnapshot? snapshot`. If provided, map its `folderPolicies` to `_ResolvedPromptScope`s. If null, fetch it via `ProjectConfigProvider.resolveActiveConfigSnapshot`. 3. Remove the try-catch block in `_resolvePromptScopes` that silently falls back to `scopeFolderPath: null` or root config on error. Let it fail-closed. 4. In `_scopeFoldersString` (in both data sources), if the `scopes` list is empty, throw a `ProjectConfigException('No scopes available for prompt.')` instead of silently falling back to `"'lib'"`. 5. Ensure that calls to the data sources from `AssistantWorkflowService` and `WorkflowOrchestrator` pass the available `snapshot`.

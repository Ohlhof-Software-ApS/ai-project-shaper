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
//TODO Update `AiDataSource` and its implementations (`OpenAiDataSource` and `GeminiDataSource`) to use `ProjectConfigSnapshot` for scope resolution. 1. In `AiDataSource`, change the parameter `List<String>? scopeFolderPaths` to `ProjectConfigSnapshot? configSnapshot` in the methods `continueCode`, `planImplementation`, and `reviewImplementation`. 2. Apply these signature changes to `OpenAiDataSource` and `GeminiDataSource`. 3. In both implementations, rewrite `_resolvePromptScopes` to accept a `ProjectConfigSnapshot`. Construct the `_ResolvedPromptScope` list directly from `configSnapshot.folderPolicies`. 4. Throw a `ProjectConfigException` if `configSnapshot` is null or its folder policies are empty (do not fall back to `scopeFolderPath: null` or fetching the core project folders).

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
  Future<CodeUpdateResult> continueCode({
    List<ContextImage>? contextImages,
    required List<ProjectFile> projectFiles,
    List<String>? contextSections,
  });
  Future<CodePlanResult> planImplementation(
    String input, {
    List<ContextImage>? contextImages,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
    String? conversationHistoryJson,
  });
  Future<CodePlanResult> reviewImplementation({
    required String input,
    required String acceptanceCriteria,
    List<ContextImage>? contextImages,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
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
  
  Future<MarketingAssistantResult> marketingAssistant(String prompt, {required List<ContextImage> contextImages});
}
//TODO Update the signatures of `planImplementation` and `reviewImplementation` to accept `List<String>? scopeFolderPaths`.
//TODO Update the signatures of `planImplementation` and `reviewImplementation` to accept `List<String>? scopeFolderPaths` instead of `String? scopeFolderPath` if any exist or add it if missing.

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/image_generation_options.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';

/// Shaper 2.0: the provider contract, reduced to what the three core
/// functions need.
///
/// - Ask:    [genericPrompt] (free-form markdown; Google grounding on Gemini)
/// - Images: [createImage] (options object: aspect/resolution for all,
///           model/quality/background for OpenAI), [imagineArtwork]
/// - Build:  [executeStructured] — provider-agnostic structured output driven
///           by a [StructuredCallPart] (plan craft/revise, WP execute, review).
///
/// Datasources know nothing about config snapshots — scope policy travels as
/// a context section built by [ScopePolicyContext].
abstract class AiDataSource {
  String get projectRoot;
  String get additionalInstructions;

  /// Executes one structured stage. Whole project files, extra context
  /// sections, images and an optional conversation history are all optional;
  /// the part decides what it needs.
  Future<StructuredCallResult> executeStructured(
    StructuredCallPart part, {
    required String input,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
    List<ContextImage>? contextImages,
    String? conversationHistoryJson,
  });

  /// Generates image(s) for [input]. Context images switch OpenAI to the
  /// edits endpoint and travel as inline parts on Gemini.
  Future<ImageResult> createImage(
    String input, {
    ImageGenerationOptions options = const ImageGenerationOptions(),
    List<ContextImage>? contextImages,
  });

  /// Imagine a rich character/scene description to seed the artwork pipeline.
  Future<ArtworkDescriptionResult> imagineArtwork({
    required String input,
    List<ContextImage>? contextImages,
  });

  /// Generic prompt response (markdown).
  /// [conversationHistoryJson] is a JSON list of message objects.
  /// [instructionAddendum] switches the posture (e.g. "Discuss Build").
  Future<SimpleTextResult> genericPrompt(
    String prompt, {
    List<ContextImage>? contextImages,
    bool useGoogleSearch = false,
    String? conversationHistoryJson,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
    String? instructionAddendum,
  });
}

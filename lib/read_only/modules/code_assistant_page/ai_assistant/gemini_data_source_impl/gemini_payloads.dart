import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';

const String kGeminiImageGenerationInstructions =
    '''The TODO task comments might require the usage of new image assets to be created or could benefit from images being used. Unless there is already concrete usage of an image in a coding file, the required image does not yet exist and needs to be created in the process. You have the option to have any number of images generated for that purpose. First step of using images in your code output: assume the to be generated image already exists under the path {projectRoot}/assets/generated_in_flow/{name_you_give_the_file.png} as it will be automatically generated once you are done with this task. '.png' is the only supported file extension. Then, step 2: For each new image you used in your output add an entry to the 'imageAssets' object property list, with a very detailed image generation prompt in the 'prompt' output property and a corresponding asset file name (not a path, just the file name) under 'name' and the desired appropriate aspect ratio for the image to be generated and output it under 'aspectRatio' of that imageAsset object. The only allowed values in imageAssetAspectRatios are: portrait, landscape, square.
    If you do not need any images to fulfill your task, return an empty array for 'imageAssets'.''';

/// Concrete Gemini payload builders (text-only) per feature, reusing the same
/// instruction semantics as our OpenAI payloads. Each builder returns
/// a tuple of (instructions, properties).
class GeminiPayloads {
  GeminiPayloads._();

  static (String, List<JsonPropery>) continueCoding(String additionalIns) {
    final instr =
        '''You are an expert Flutter, Web and game developer. You are given existing project context with one or more TODO comments. Context can be provided as multiple discrete entries (for example one entry per file) plus optional additional sections. Treat all entries as one project snapshot.
              Implement the TODO tasks with clean, maintainable code. Analyze structure before refactoring. Follow modular design and single responsibility.
              Not every provided file needs changes. Most context may be reference-only.
              If you change/create a file, add it to the 'files' output array with full fileName + full code content.
              Output ONLY changed/new files; never output unchanged files.
              $kGeminiImageGenerationInstructions
              ''';
    return (
      _addAdditional(instr, additionalIns),
      CodeUpdateResult.payloadProperties(),
    );
  }

  static (String, List<JsonPropery>) createImplementationPlan(String additionalIns) {
    final instr =
        '''You are given project context that may include one or more code files, either as a single text block or multiple discrete entries. Treat every provided entry as one coherent project snapshot.

In this context you may find //PLAN comments requesting implementation planning. There can also be an explicit detached plan request from the user.

Detached plain-text plan request handling (authoritative):
- A detached request can appear in the main input and/or in a dedicated context section named "PLAN REQUEST".
- Detached plain-text plan requests are authoritative and MUST be handled in addition to inline //PLAN comments from files.
- Optional conversation history may be attached for this planning step only. Use it to disambiguate intent.

Scope rules:
- Plan only implementation work for the main project codebase.
- Avoid suggesting changes in test/integration_test folders for this planning flow.

Output contract (strict):
1) result: markdown explanation of reasoning and mapping when //PLAN items are split/merged.
2) tasks + fileNameToAddTheTaskTo: strict index-aligned arrays with the same length. tasks[i] MUST map to fileNameToAddTheTaskTo[i].
3) acceptanceCriteria: detailed, testable criteria covering the full planned scope and implementation quality.

If no implementation work is required, return empty tasks and empty fileNameToAddTheTaskTo arrays while still returning meaningful result and acceptanceCriteria.
              ''';
    return (
      _addAdditional(instr, additionalIns),
      [
        StringPropery('result'),
        ArrayPropery('fileNameToAddTheTaskTo', itemsType: JsonPropertyType.string, itemsMaxLength: 3000),
        ArrayPropery('tasks', itemsType: JsonPropertyType.string, itemsMaxLength: 30000),
        ArrayPropery('acceptanceCriteria', itemsType: JsonPropertyType.string, itemsMaxLength: 4000),
      ],
    );
  }

  static (String, List<JsonPropery>) reviewImplementation(String additionalIns, String acceptanceCriteria) {
    final instr =
        '''You are given project code context that can be provided as one combined block or as multiple discrete entries. Treat all entries as one coherent snapshot and review current state against the acceptance criteria below.

Acceptance criteria:
$acceptanceCriteria

Review output contract (strict):
1) result: markdown report with criterion-by-criterion verdicts and relevant file/class references.
2) tasks + fileNameToAddTheTaskTo: strict index-aligned arrays with identical length where tasks[i] maps to fileNameToAddTheTaskTo[i].

Scope rules:
- Focus on implementation quality and criteria compliance.
- Do not introduce automated-test planning unless criteria explicitly demand it.

If all criteria are met, return empty tasks and empty fileNameToAddTheTaskTo.
              ''';
    return (
      _addAdditional(instr, additionalIns),
      [
        StringPropery('result'),
        ArrayPropery('fileNameToAddTheTaskTo', itemsType: JsonPropertyType.string, itemsMaxLength: 3000),
        ArrayPropery('tasks', itemsType: JsonPropertyType.string, itemsMaxLength: 30000),
      ],
    );
  }

  static (String, List<JsonPropery>) imagineArtwork() {
    final instr =
        'Imagine a vivid character or scene description from the user input. Return a single rich markdown-friendly paragraph in the field description.';
    return (
      instr,
      [StringPropery('description')],
    );
  }

  static (String, List<JsonPropery>) genericPrompt(String additionalIns) {
    final instr =
        'You are a generic digital assistant, you are given a text input and should try help the user with whatever he or she asked for. Output in human readable text, formatted in markdown. The answer can contain code if that has been asked for, but the focus is about helping, explaining, structuring in regards to the question/text input. The property for your answer is called content.';
    return (
      _addAdditional(instr, additionalIns),
      SimpleTextResult.payloadProperties(),
    );
  }

  static String _addAdditional(String base, String add) {
    final a = add.trim();
    if (a.isEmpty) return base;
    return '$base\n\n$a';
  }
}

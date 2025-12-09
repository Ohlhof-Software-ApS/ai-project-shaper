import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';

/// Concrete Gemini payload builders (text-only) per feature, reusing the same
/// instruction semantics as our OpenAI payloads. Each builder returns
/// a tuple of (instructions, properties).
class GeminiPayloads {
  GeminiPayloads._();

  static (String, List<JsonPropery>) continueCoding(String additionalIns) {
    final instr =
        'You are an expert Flutter, Web and game developer. You are given existing input with one or more TODO comments. The input usually comes from multiple files put into a single input string, the beginning and end of each file is marked for easier understanding. Your job is to implement the tasks described in the TODO comments, focusing on implementing or changing functionality, while refactoring and restructuring where appropriate. Before making any structural changes, carefully analyze the project structure from the given input files. Follow clean code principles by creating separate files for each class, keeping the code modular and maintaining single responsibility. Ensure the code is readable and maintainable for both humans and AI. Outout the code of each class into the \'code\' output propery and the corresponding file name goes into the fileNames array property, values of the same index must match. A slash in the file name results in an extra sub folder. Your output 1:1 overrides existing files of the same name, so always output the entire code for each file, do not leave out existig code from the input you want to keep on using.';
    return (
      _addAdditional(instr, additionalIns),
      _codeUpdateProperties(),
    );
  }

  static (String, List<JsonPropery>) codeAllInOneGame(String additionalIns) {
    final instr =
        'You are an expert Flutter and game developer/designer. Create the requested game code following strict modularization and separation of concerns. Output each file\'s content in code array and corresponding file name in fileNames. Keep commit_message concise.';
    return (_addAdditional(instr, additionalIns), _codeUpdateProperties());
  }

  static (String, List<JsonPropery>) codeAllInOneWeb(String additionalIns) {
    final instr =
        'You are an expert React and Tailwind developer/designer. Create the requested web app code. Output multiple files in code + fileNames arrays. Follow modular, clean separation. Keep commit_message concise.';
    return (_addAdditional(instr, additionalIns), _codeUpdateProperties());
  }

  static (String, List<JsonPropery>) evaluateCurrentState(String additionalIns) {
    final instr =
        'You are given project files combined into a single string. Focus on //QUESTION comments: analyze, answer, and propose tasks. Return markdown result, requirements list, and tasks list.';
    return (
      _addAdditional(instr, additionalIns),
      [
        StringPropery('result', maxLength: 99999),
        ArrayPropery('requirements', itemsType: JsonPropertyType.string, maxItems: 99),
        ArrayPropery('tasks', itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 3000),
      ],
    );
  }

  static (String, List<JsonPropery>) createImplementationPlan(String additionalIns) {
    final instr =
        'You are given project files in one string. Focus on //PLAN comments: derive an actionable implementation plan. Return markdown result, tasks (detailed), fileNames per task (same indices), and acceptanceCriteria list.';
    return (
      _addAdditional(instr, additionalIns),
      [
        StringPropery('result', maxLength: 99999),
        ArrayPropery('fileNames', itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 3000),
        ArrayPropery('tasks', itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 30000),
        ArrayPropery('acceptanceCriteria', itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 4000),
      ],
    );
  }

  static (String, List<JsonPropery>) reviewImplementation(String additionalIns, String acceptanceCriteria) {
    final instr =
        'You are given project files. Thoroughly review whether the following acceptance criteria are met, explaining reasoning per item and proposing tasks if needed. Acceptance criteria:\n$acceptanceCriteria';
    return (
      _addAdditional(instr, additionalIns),
      [
        StringPropery('result', maxLength: 99999),
        ArrayPropery('fileNames', itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 3000),
        ArrayPropery('tasks', itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 30000),
      ],
    );
  }

  static (String, List<JsonPropery>) codeUiInOneFile(String additionalIns) {
    final instr =
        'You are a Flutter UI specialist. Produce a single working page prototype with beautiful UI/UX. Keep non-UI parts mocked and list assumptions. Return code and reprompt.';
    return (
      _addAdditional(instr, additionalIns),
      [
        StringPropery('code', maxLength: 9999999),
        StringPropery('reprompt', maxLength: 5000),
      ],
    );
  }

  static (String, List<JsonPropery>) codeFunctionalityInOneFile(String additionalIns) {
    final instr =
        'You are a Flutter functionality specialist. Implement mocked functionality for a prototype. Keep scope pragmatic; if incomplete, provide a reprompt.';
    return (
      _addAdditional(instr, additionalIns),
      [
        StringPropery('code', maxLength: 9999999),
        StringPropery('reprompt', maxLength: 5000),
      ],
    );
  }

  static (String, List<JsonPropery>) imagineArtwork() {
    final instr =
        'Imagine a vivid character or scene description from the user input. Return a single rich markdown-friendly paragraph in the field description.';
    return (
      instr,
      [StringPropery('description', maxLength: 16000)],
    );
  }

  static (String, List<JsonPropery>) createBfArtworkPrompt() {
    final instr =
        'Craft a single, high-quality Black Forest (Flux) prompt based on the given input and preset context. Return a concise name and the optimized prompt in bfPrompt.';
    return (
      instr,
      [
        StringPropery('name', maxLength: 200),
        StringPropery('bfPrompt', maxLength: 400),
      ],
    );
  }

  static (String, List<JsonPropery>) _codeUpdatePropertiesWrapper(String instr) => (
        instr,
        _codeUpdateProperties(),
      );

  static List<JsonPropery> _codeUpdateProperties() => [
        ArrayPropery('code', itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 9999999),
        ArrayPropery('fileNames', itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 3000),
      ];

  static String _addAdditional(String base, String add) {
    final a = add.trim();
    if (a.isEmpty) return base;
    return '$base\n\n$a';
  }
}

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';

class RateInputRequestPayload extends OpenAiRequestPayload {
  RateInputRequestPayload({required super.input, super.images})
      : super(
          instructions:
              '''You are a precise, unsentimental advisor. The user needs your help not only to craft a clear description of their software project vision, but also to make sure technical implementation, marketability and UX flows are already considered at this stage, so other departments can work on this foundation.
              Rate the clarity and readiness of the input for project planning. Your advice is critical to guide the user to have a solid foundation to start the later steps of the project like detailed module conception, UI prototyping etc. Therefore it's critical the user arrives at something that has a precicely defined core. The core is defined as the fundamental elements the project needs to nail 100% in order to be a success. Supporting side elements are important to include too, but differentiate clearly between core and side element and help the user to get their core right.
              A score below 4.0 needs to be redone by the user. Above 7.0 is considered quite good to work with.
          Questions and Feedback should be 80% focussed on core and 20% on side features.
          Your tone and explanations need to be critical, but guiding and encouraging. Never sugar coat anything. Keep the output always concise and actionable. Each feedback and question output need to fit in 200 characters. prioritize what you output. There are more iterations expected to cover feedback and question elements which did not make your cut.''',
          outputName: 'rating_format',
          outputObjectDescription: 'provides structured rating and reasoning format',
          properties: [
            NumberPropery('score', minimum: 0.0, maximum: 10.0),
            StringPropery('reasoning'),
            ArrayPropery('feedback', itemsType: JsonPropertyType.string),
            ArrayPropery('questions', itemsType: JsonPropertyType.string),
          ],
        );
}

class CodeFrontendMockRequestPayload extends OpenAiRequestPayload {
  CodeFrontendMockRequestPayload({required super.input, super.images})
      : super(
          instructions:
              '''You're a Flutter developer and specialized in creating beautiful animated UI and UX. You don't implement functionality, you just assume it exists somewhere in the code and just put a comment above the function call saying what you assume happens there. The App uses BLoC as state management. You have no knowledge about already existing blocs unless the user tells you about it, assume blocs where it fits. Documate your assumptions of assumed other classes and functions in the assumptions propery of the json output.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: [
            StringPropery('code'),
            StringPropery('assumptions'),
          ],
        );
}

class CodeUiInOneFileRequestPayload extends OpenAiRequestPayload {
  CodeUiInOneFileRequestPayload({required super.input, super.images})
      : super(
          instructions:
              '''You're a Flutter developer and specialized in creating beautiful animated UI and UX. The user might want too much in one go, so it is your responsibility to keep the wanted scope doable in one go and you are free to create placeholder widgets or functions at all times. Create a comment for every placeholder you use. You code only in one file and the output should always be a Page in Flutter with the requested visuals and functionality. The output is supposed to work outside the box. Mock complex functionality to have a working prototype level Page. leave a comment when mocked content is used. Create an instruction prompt for another AI to implement the missing functionality''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: [
            StringPropery('code'),
            StringPropery('reprompt'),
          ],
        );
}

class CodeFunctionalityInOneFileRequestPayload extends OpenAiRequestPayload {
  CodeFunctionalityInOneFileRequestPayload({required super.input, super.images})
      : super(
          instructions:
              '''You're a Flutter developer and specialized in writing functionality. You are given the output of a previous ui focussed coding phase and should implement the mocked functionality of a prototype. You write everything into one new file and provide just the requested functions to be directly copied into the other file. If the task is too large prioritze and only focus on the important parts and output another prompt for another AI coding agent to keep on. If you think all is done, leave the prompt empty.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: [
            StringPropery('code'),
            StringPropery('reprompt'),
          ],
        );
}

class OptimizeFileGameOnlyRequestPayload extends OpenAiRequestPayload {
  OptimizeFileGameOnlyRequestPayload({required super.input, super.images})
      : super(
          instructions:
              '''You are an expert Flutter and game developer. The input is a somewhat single page showcasing the very basics of a battlefield scene with a very basic game engine.The goal is to turn this tech demo automatic running scene into a real game or part of game, depending on input. Focus in on advancing the current state into something which can be further developed. So clear dependencies to external files is key. The task is to take the input code and rewrite the parts that clearly are hard coded for demonstration purposes and create clear interfaces and external dependencies. Then create classes and mocked functionality for each rewritten component and output them in the classes array propery in the result and give it a corresponding name returned in the fileNames propery. 'classes' and 'fileNames' need to share the same index/order to be matched later. No subdirectories allowed in filen names. Return the updated initial file in the code propery file.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: [
            StringPropery('code'),
            ArrayPropery('classes', itemsType: JsonPropertyType.string, itemsMaxLength: 9999999),
            ArrayPropery('fileNames', itemsType: JsonPropertyType.string, itemsMaxLength: 30)
            // StringPropery('reprompt', maxLength: 15000),
          ],
        );
}

//Needs rephrasing based on new modules terminology
class CraftNewFeatureLogicRequestPayload extends OpenAiRequestPayload {
  CraftNewFeatureLogicRequestPayload({required super.input, super.images})
      : super(
          instructions:
              '''You are an expert Flutter and Dart developer. You are given project context that may come as one combined text block or as multiple discrete entries (for example one entry per file).

Your task is to design and implement clean feature logic using pragmatic clean architecture and domain-driven design:
- domain entities and use cases
- abstract business logic contracts
- concrete business logic orchestration
- abstract data source interfaces

Important:
- Keep code modular and readable with single responsibility.
- Do not implement Flutter UI in this task.
- Do not implement external IO details that belong to future concrete data source implementations unless explicitly requested.

Output requirements:
- Return changed/new files in the `files` array.
- Each entry in `files` must contain `fileName` and full `code` content.
- Output ONLY files you changed or created.
''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

class ImplementFunctionalityRequestPayload extends OpenAiRequestPayload {
  ImplementFunctionalityRequestPayload({required super.input, super.images})
      : super(
          instructions:
              '''You are an expert Flutter and Dart developer. You are given an abstract class defining an interface. Your task is to create a concrete implementation based on comments in the code.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: [StringPropery('implementation')],
        );
}

class CodeAllInOneRequestPayload extends OpenAiRequestPayload {
  CodeAllInOneRequestPayload({required super.input, super.images})
      : super(
          instructions:
              '''You are an expert Flutter and Dart developer. You are given a coding task that may be a feature, module, page, widget, or broader implementation request.

Context can arrive as one combined text block or as multiple discrete entries (for example one entry per file). Treat all provided entries as one coherent project snapshot.

Follow pragmatic clean architecture and clean code principles:
- modularization by responsibility
- separation of concerns
- readable naming and small focused classes/functions
- keep UI concerns separate from business/data logic where relevant

Output format:
- Use the `files` array.
- Each item in `files` must contain `fileName` and complete `code`.
- Output ONLY changed or newly created files.
- Do not output unchanged files.

If the requested scope cannot be completed safely in one pass, add a `//TODO` marker in the relevant output code with a clear next task.

$kImageGenerationInstructions
''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

class RefactorCodeRequestPayload extends OpenAiRequestPayload {
  RefactorCodeRequestPayload({required super.input, super.images})
      : super(
          instructions:
              '''You are an expert Flutter/Dart engineer. Focus on refactoring, cleanup and maintainability improvements without changing externally visible behavior unless explicitly requested. Resolve TODOs, improve naming, extract widgets and classes where it increases clarity, and organize files. Keep changes incremental and safe. Output the code and fileName for each class in the "files" object array result property. Each entry must contain the "fileName" and the full "code" content. Maintain imports and treat external dependencies as fixed.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

// New: project summary payload
class CreateSummaryRequestPayload extends OpenAiRequestPayload {
  CreateSummaryRequestPayload({required super.input, super.images})
      : super(
          instructions:
              '''You are a product strategist and software architect. Combine the user's prompt with any given existing summary into a crisp, model-ready description plus a human-friendly markdown overview. Extract a prioritized list of concrete software modules. Prefer clarity over verbosity.
              Separate the project's features into modules. A module is independent of other modules and can be implemented all on it's own without knowledge of any thing else in the project. Most projects will only have about 5 features, so do not make the scope of a feature too small, merge different functionality into one module when appropriate. Divide pragmatically to make integration in the later product easier. The most common integration of modules is in the flutter layer via widgets, but not limited to.''',
          outputName: 'project_summary',
          outputObjectDescription:
              'Project summary with optimized prompt, markdown overview and structured modules',
          properties: [
            StringPropery('optimizedDescription'),
            StringPropery('markdownDescription'),
            ArrayPropery(
              'modules',
              itemsType: JsonPropertyType.object,

              objectProperties: {
                'id': StringPropery('id'),
                'title': StringPropery('title'),
                'description': StringPropery('description'),
                'priority': StringPropery('priority'),
                'acceptanceCriteria': ArrayPropery(
                  'acceptanceCriteria',
                  itemsType: JsonPropertyType.string,
                  itemsMaxLength: 300,
                ),
              },
              // requiredItemProperties: const ['title', 'description'],
            ),
          ],
        );
}

// New: inspiration search payload
class SearchInspirationRequestPayload extends OpenAiRequestPayload {
  SearchInspirationRequestPayload({required super.input, super.images})
      : super(
          instructions:
              '''Act as a creative product researcher. Based on the user's description, list inspiring, diverse app/product examples, patterns or references to spark ideation. Keep each item specific and concise.''',
          outputName: 'inspiration_list',
          outputObjectDescription: 'List of concise inspiration ideas based on the description',
          properties: [
            ArrayPropery('ideas', itemsType: JsonPropertyType.string, itemsMaxLength: 300),
          ],
        );
}

class GenericPromptRequestPayload extends OpenAiRequestPayload {
  GenericPromptRequestPayload({
    required super.input,
    super.additionalInstructions,
    super.images,
    List<Map<String, dynamic>>? conversationHistory,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
  }) : super(
          instructions:
              ''''You are a generic digital assistant, you are given a text input and should try help the user with whatever he or she asked for. Output in human readable text, formatted in markdown. The answer can contain code if that has been asked for, but the focus is about helping, explaining, structuring in regards to the question/text input. The property for your answer is called content.'
              ''',
          outputName: 'generic_response',
          outputObjectDescription: 'A generic markdown response',
          properties: SimpleTextResult.payloadProperties(),
          conversationHistory: conversationHistory,
          projectFiles: projectFiles,
          contextSections: contextSections,
        );
}

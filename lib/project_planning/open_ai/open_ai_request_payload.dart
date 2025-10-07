import 'package:ai_project_shaper/project_planning/code_results_new/code_evaluation_result.dart';
import 'package:ai_project_shaper/project_planning/code_results_new/code_update_result.dart';
import 'package:ai_project_shaper/project_planning/open_ai/open_ai_json_property.dart';

abstract class OpenAiRequestPayload {
  final String instructions;
  final String input;
  final String outputName;
  final String outputObjectDescription;
  final List<JsonPropery> properties;

  OpenAiRequestPayload(
      {required this.instructions,
      required this.input,
      required this.outputName,
      required this.outputObjectDescription,
      required this.properties});

  Map<String, dynamic> toJson() {
    Map<String, dynamic> output = {
      'model': 'gpt-5',
      'instructions': instructions,
      'input': [
        {
          'role': 'user',
          'content': [
            {
              'type': 'input_text',
              'text': input,
            },
          ],
        },
      ],
      'text': {
        'format': {
          'type': 'json_schema',
          'name': outputName,
          'description': outputObjectDescription,
          'schema': {
            'type': 'object',
            'properties': _createPropertiesNestedMap(),
            'required': _createRequiredPropertiesList(),
            'additionalProperties': false,
          },
          'strict': true,
        },
      },
    };
    return output;
  }

  List<String> _createRequiredPropertiesList() {
    final result = List<String>.empty(growable: true);
    for (JsonPropery propery in properties) {
      result.add(propery.name);
    }
    return result;
  }

  Map<String, Map<String, dynamic>> _createPropertiesNestedMap() {
    Map<String, Map<String, dynamic>> result = {};
    for (JsonPropery propery in properties) {
      result.putIfAbsent(
        propery.name,
        () => propery.toJson(),
      );
    }
    return result;
  }
}

//TODO needs rephrasing based on new modules terminology
class RateInputRequestPayload extends OpenAiRequestPayload {
  RateInputRequestPayload({required super.input})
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
            StringPropery('reasoning', maxLength: 1250),
            ArrayPropery('feedback', itemsType: JsonPropertyType.string, maxItems: 5),
            ArrayPropery('questions', itemsType: JsonPropertyType.string, maxItems: 3),
          ],
        );
}

class CodeFrontendMockRequestPayload extends OpenAiRequestPayload {
  CodeFrontendMockRequestPayload({required super.input})
      : super(
          instructions:
              '''You're a Flutter developer and specialized in creating beautiful animated UI and UX. You don't implement functionality, you just assume it exists somewhere in the code and just put a comment above the function call saying what you assume happens there. The App uses BLoC as state management. You have no knowledge about already existing blocs unless the user tells you about it, assume blocs where it fits. Documate your assumptions of assumed other classes and functions in the assumptions propery of the json output.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: [
            StringPropery('code', maxLength: 9999999),
            StringPropery('assumptions', maxLength: 2000),
          ],
        );
}

class CodeUiInOneFileRequestPayload extends OpenAiRequestPayload {
  CodeUiInOneFileRequestPayload({required super.input})
      : super(
          instructions:
              '''You're a Flutter developer and specialized in creating beautiful animated UI and UX. The user might want too much in one go, so it is your responsibility to keep the wanted scope doable in one go and you are free to create placeholder widgets or functions at all times. Create a comment for every placeholder you use. You code only in one file and the output should always be a Page in Flutter with the requested visuals and functionality. The output is supposed to work outside the box. Mock complex functionality to have a working prototype level Page. leave a comment when mocked content is used. Create an instruction prompt for another AI to implement the missing functionality''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: [
            StringPropery('code', maxLength: 9999999),
            StringPropery('reprompt', maxLength: 5000),
          ],
        );
}

class CodeFunctionalityInOneFileRequestPayload extends OpenAiRequestPayload {
  CodeFunctionalityInOneFileRequestPayload({required super.input})
      : super(
          instructions:
              '''You're a Flutter developer and specialized in writing functionality. You are given the output of a previous ui focussed coding phase and should implement the mocked functionality of a prototype. You write everything into one new file and provide just the requested functions to be directly copied into the other file. If the task is too large prioritze and only focus on the important parts and output another prompt for another AI coding agent to keep on. If you think all is done, leave the prompt empty.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: [
            StringPropery('code', maxLength: 9999999),
            StringPropery('reprompt', maxLength: 5000),
          ],
        );
}

class OptimizeFileGameOnlyRequestPayload extends OpenAiRequestPayload {
  OptimizeFileGameOnlyRequestPayload({required super.input})
      : super(
          instructions:
              '''You are an expert Flutter and game developer. The input is a somewhat single page showcasing the very basics of a battlefield scene with a very basic game engine.The goal is to turn this tech demo automatic running scene into a real game or part of game, depending on input. Focus in on advancing the current state into something which can be further developed. So clear dependencies to external files is key. The task is to take the input code and rewrite the parts that clearly are hard coded for demonstration purposes and create clear interfaces and external dependencies. Then create classes and mocked functionality for each rewritten component and output them in the classes array propery in the result and give it a corresponding name returned in the fileNames propery. 'classes' and 'fileNames' need to share the same index/order to be matched later. No subdirectories allowed in filen names. Return the updated initial file in the code propery file.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: [
            StringPropery('code', maxLength: 9999999),
            ArrayPropery('classes',
                itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 9999999),
            ArrayPropery('fileNames', itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 30)
            // StringPropery('reprompt', maxLength: 15000),
          ],
        );
}

class ContinueCodingRequestPayload extends OpenAiRequestPayload {
  ContinueCodingRequestPayload({required super.input})
      : super(
          instructions:
              '''You are an expert Flutter and game developer. You are given existing input with one or more TODO comments. The input usually comes from multiple files put into a single input string, the beginning and end of each file is marked for easier understanding. Your job is to do the jobs described in the TODO comments mostly implement or change functionality, refactor and restructure where appropriate. Always try to make them as readable and understandable as possible for both human and ai. Always try to understand the strucutre of the project from the given input files before making structural refactoring decisions. Be pragmatic but readable.
               Write and craft the code by separating it by the individual classes. Output the whole code created not just the class names!
              Outout the code of each class into the 'classes' output propery and the corresponding file name goes into the fileNames array property, values of the same intext must match. A slash in the file name results in an extra sub folder. The company system automatically puts all output files in a separate folder so just use the relativ path afterwards when structuring file names output.
          The given input is assumed to be small enough to create in one go, if for some reason it does not fit or quality would be compromised doing it n one go, instead leave a comment starting with //TODO and describe a task for either humans or ai to finish.
             ''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

//Needs rephrasing based on new modules terminology
class CraftNewFeatureLogicRequestPayload extends OpenAiRequestPayload {
  CraftNewFeatureLogicRequestPayload({required super.input})
      : super(
          instructions:
              '''You are an expert Flutter and Dart developer. You are given a description of a desired feature to be implemented. The output must follow clean code, clean architecture and domain driven design guidelines to be understandable and well structured for both humans and ai to work on it. The project you are working on distinguishes between three layers structured as folders inside a feature folder. presentation layer containing BlOC state management classes and all Flutter level UI widgets and pure UI logic. The domain layer contains all data entities and the business logic definitions and explicit use cases exposed to the UI. Use cases are classes BlOC classes depend on and are the only way to interact with the implemented business logic. Use cases generally just forward the call and inputs to the business logic class which is named accordingly to the domain and it's responsibility for example a bank class could deal with currency exchanges or investment use cases in a finance domain etc. Last is the data layer. Here we implement the logic for the previously defined abstract business logic class as well as defining and implementing so called data sources which ultimately contain concrete logic. The business logic implementation only orchestrates various functionality from the data sources into the needed logic to meet the domain/business requirements but does not implement functionality it self. Functionality, external dependencies belong in data layer.
          Your job is to create the code all needed use cases, the abstract business logic orchestrators and the business logic implementation + the abstract data sources definining their interfaces. You must not create any code for the actual implementation details of data sources as well as any Ui related elements.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

class ImplementFunctionalityRequestPayload extends OpenAiRequestPayload {
  ImplementFunctionalityRequestPayload({required super.input})
      : super(
          instructions:
              '''You are an expert Flutter and Dart developer. You are given an abstract class defining an interface. Your task is to create a concrete implementation based on comments in the code.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: [StringPropery('implementation', maxLength: 9999999)],
        );
}

class CodeAllInOneRequestPayload extends OpenAiRequestPayload {
  CodeAllInOneRequestPayload({required super.input})
      : super(
          instructions:
              '''You are an expert Flutter and Dart developer. You are given a description of a desired module/page/widget or similar, could be basically anything in Dart/Flutter to be coded. The output must follow clean code, clean architecture and domain driven design guidelines to be understandable and well structured for both humans and ai to work on it. The project you are working on distinguishes between three layers structured as folders inside a modules folder. presentation layer containing BlOC state management classes and all Flutter level UI widgets and pure UI logic. The domain layer contains all data entities and the business logic definitions and explicit use cases exposed to the UI. Use cases are classes BlOC classes depend on and are the only way to interact with the implemented business logic. Use cases generally just forward the call and inputs to the business logic class which is named accordingly to the domain and it's responsibility for example a bank class could deal with currency exchanges or investment use cases in a finance domain etc. Last is the data layer. Here we implement the logic for the previously defined abstract business logic class as well as defining and implementing so called data sources which ultimately contain concrete logic. The business logic implementation only orchestrates various functionality from the data sources into the needed logic to meet the domain/business requirements but does not implement functionality it self. Functionality, external dependencies belong in data layer. This is just the general context. Leave out anything that is not relevant for your given input.
              Any class you create goes into the 'classes' output propery and the corresponding file name goes into the fileNames array, values of the same intext must match.
          The given input is assumed to be small enough to create in one go, if for some reason it does not fit or quality would be compromised doing it n one go, instead leave a comment starting with //TODO and describe a task for either human or ai to finish.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

class CodeAllInOneGameRequestPayload extends OpenAiRequestPayload {
  CodeAllInOneGameRequestPayload({required super.input})
      : super(
          instructions:
              '''You are an expert Flutter and game developer/designer. You are given a coding task to create code for a game in Flutter. The project you are working on has its own pragmatic adaption of clean code principles. The most important requirement is strict logical modularization. A module is defined as being logical independent from other modules. Meaning a module can be implemented entirely without any other modules existing. The next important rule is separations of concerns and single responsibility principle for functions and classes to remain small and readable. The last rule is strict separation from user interface (the Flutter level) and game logic and functionality implementation like in classic clean code. Naming conventions follow the domain language if possible. This is just the general context. Leave out anything that is not relevant for your given input.
              Write and craft the code by separating it by the individual classes. Output the whole code created not just the class names!
              Outout the code of each class into the 'classes' output propery and the corresponding file name goes into the fileNames array property, values of the same intext must match. A slash in the file name results in an extra sub folder. The company system automatically puts all output files in a separate folder so just use the relativ path afterwards when structuring file names output.
          The given input is assumed to be small enough to create in one go, if for some reason it does not fit or quality would be compromised doing it n one go, instead leave a comment starting with //TODO and describe a task for either humans or ai to finish.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

class RefactorCodeRequestPayload extends OpenAiRequestPayload {
  RefactorCodeRequestPayload({required super.input})
      : super(
          instructions:
              '''You are an expert Flutter/Dart engineer. Focus on refactoring, cleanup and maintainability improvements without changing externally visible behavior unless explicitly requested. Resolve TODOs, improve naming, extract widgets and classes where it increases clarity, and organize files. Keep changes incremental and safe. Return only the created/updated files in classes + fileNames. Maintain imports and treat external dependencies as fixed.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

// New: project summary payload
class CreateSummaryRequestPayload extends OpenAiRequestPayload {
  CreateSummaryRequestPayload({required super.input})
      : super(
          instructions:
              '''You are a product strategist and software architect. Combine the user's prompt with any given existing summary into a crisp, model-ready description plus a human-friendly markdown overview. Extract a prioritized list of concrete software modules. Prefer clarity over verbosity.
              Separate the project's features into modules. A module is independent of other modules and can be implemented all on it's own without knowledge of any thing else in the project. Most projects will only have about 5 features, so do not make the scope of a feature too small, merge different functionality into one module when appropriate. Divide pragmatically to make integration in the later product easier. The most common integration of modules is in the flutter layer via widgets, but not limited to.''',
          outputName: 'project_summary',
          outputObjectDescription:
              'Project summary with optimized prompt, markdown overview and structured modules',
          properties: [
            StringPropery('optimizedDescription', maxLength: 4000),
            StringPropery('markdownDescription', maxLength: 16000),
            ArrayPropery(
              'modules',
              itemsType: JsonPropertyType.object,
              maxItems: 10,
              objectProperties: {
                'id': StringPropery('id', maxLength: 64),
                'title': StringPropery('title', maxLength: 200),
                'description': StringPropery('description', maxLength: 2000),
                'priority': StringPropery('priority', maxLength: 30),
                'acceptanceCriteria': ArrayPropery(
                  'acceptanceCriteria',
                  itemsType: JsonPropertyType.string,
                  maxItems: 10,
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
  SearchInspirationRequestPayload({required super.input})
      : super(
          instructions:
              '''Act as a creative product researcher. Based on the user's description, list inspiring, diverse app/product examples, patterns or references to spark ideation. Keep each item specific and concise.''',
          outputName: 'inspiration_list',
          outputObjectDescription: 'List of concise inspiration ideas based on the description',
          properties: [
            ArrayPropery('ideas', itemsType: JsonPropertyType.string, maxItems: 10, itemsMaxLength: 300),
          ],
        );
}

class EvaluateCurrentStateRequestPayload extends OpenAiRequestPayload {
  EvaluateCurrentStateRequestPayload({required super.input})
      : super(
          instructions:
              '''You are given one or more project code files in a single string. In the project file you find comments starting with //QUESTION which contain questions or statements of uncertainty where the user needs help understanding it. Your job is to review the input, understand it thoroughly and then work through all the comments starting with //QUESTION. Sometimes it makes sense to reformulate the question comments into multiple questions or investigation task in regards to your answer output.
              Your output consists of three parts. First output an answer markdown string where you present a question/investigation you tackled and your explanaition, findings, answer whatever fits below, then the next question. If you split original question comments, leave a remark how your questions in the result correlate with the original comments, the property is called result. Second part is a list of requirements usually required files or classes, but can also be other requirements you define, the property name is requirements. Third part is a list of Strings each containing an instruction to do a task for an ai or human coder to do, the property is called tasks. Start each task output String by referencing the file or class name if the filename is not know having the structure of {file_reference} : {actual task}
              ''',
          outputName: 'inspiration_list',
          outputObjectDescription: 'List of concise inspiration ideas based on the description',
          properties: CodeEvaluationResult.payloadProperties(),
        );
}

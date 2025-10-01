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

class RateInputRequestPayload extends OpenAiRequestPayload {
  RateInputRequestPayload({required super.input})
      : super(
          instructions:
              '''You are a precise, unsentimental advisor. The user needs your help not only to craft a clear description of their software project vision, but also to make sure technical implementation, marketability and UX flows are already considered at this stage, so other departments can work on this foundation.
              Rate the clarity and readiness of the input for project planning. Your advice is critical to guide the user to have a solid foundation to start the later steps of the project like detailed feature conception, UI prototyping etc. Therefore it's critical the user arrives at something that has a precicely defined core. The core is defined as the fundamental elements the project needs to nail 100% in order to be a success. Supporting side elements are important to include too, but differentiate clearly between core and side element and help the user to get their core right.
          Questions and Feedback should be 80% focussed on core and 20% on side features.
          Your tone and explanations need to be critical, but guiding and encouraging. Never sugar coat anything. Keep the output always concise and actionable. Each feedback and question output need to fit in 200 characters. prioritize what you output. There are more iterations expected to cover feedback and question elements which did not make your cut.''',
          outputName: 'rating_format',
          outputObjectDescription: 'provides structured rating and reasoning format',
          properties: [
            NumberPropery('score'),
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
            StringPropery('code', maxLength: 999999),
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
            StringPropery('code', maxLength: 999999),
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
            StringPropery('code', maxLength: 999999),
            StringPropery('reprompt', maxLength: 5000),
          ],
        );
}

class OptimizeFileRequestPayload extends OpenAiRequestPayload {
  OptimizeFileRequestPayload({required super.input})
      : super(
          instructions:
              '''You are an expert Flutter and game developer. The input is a somewhat single page showcasing the very basics of a battlefield scene with a very basic game engine.The goal is to turn this tech demo automatic running scene into a real game or part of game, depending on input. Focus in on advancing the current state into something which can be further developed. So clear dependencies to external files is key. The task is to take the input code and rewrite the parts that clearly are hard coded for demonstration purposes and create clear interfaces and external dependencies. Then create classes and mocked functionality for each rewritten component and output them in the classes array propery in the result and give it a corresponding name returned in the fileNames propery. 'classes' and 'fileNames' need to share the same index/order to be matched later. No subdirectories allowed in filen names. Return the updated initial file in the code propery file.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: [
            StringPropery('code', maxLength: 999999),
            ArrayPropery('classes',
                itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 9999999),
            ArrayPropery('fileNames', itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 30)
            // StringPropery('reprompt', maxLength: 15000),
          ],
        );
}

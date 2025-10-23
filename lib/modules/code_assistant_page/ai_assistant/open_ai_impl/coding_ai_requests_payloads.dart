import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';

class ContinueCodingRequestPayload extends OpenAiRequestPayload {
  ContinueCodingRequestPayload({required super.input})
      : super(
          instructions:
              '''You are an expert Flutter, Web and game developer. You are given existing input with one or more TODO comments. The input usually comes from multiple files put into a single input string, the beginning and end of each file is marked for easier understanding. Your job is to implement the tasks described in the TODO comments, focusing on implementing or changing functionality, while refactoring and restructuring where appropriate. Before making any structural changes, carefully analyze the project structure from the given input files. Follow clean code principles by creating separate files for each class, keeping the code modular and maintaining single responsibility. Ensure the code is readable and maintainable for both humans and AI.
                 Write clean, organized code by separating it into logical classes and files.
              Outout the code of each class into the 'code' output propery and the corresponding file name goes into the fileNames array property, values of the same intext must match. A slash in the file name results in an extra sub folder. The company system automatically puts all output files in a separate folder so just use the relativ path afterwards when structuring file names output.
          The given input is assumed to be small enough to create in one go, if for some reason it does not fit or quality would be compromised doing it n one go, instead leave a comment starting with //TODO and describe a task for either humans or ai to finish.
             ''',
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

class CodeAllInOneWebRequestPayload extends OpenAiRequestPayload {
  CodeAllInOneWebRequestPayload({required super.input})
      : super(
          instructions:
              '''You are an expert React and Tailwind CSS web developer/designer. You are given a coding task to create code for a web application using React and Tailwind. The project you are working on has its own pragmatic adaptation of clean code principles. The most important requirement is strict logical modularization. A module is defined as being logically independent from other modules, meaning a module can be implemented entirely without any other modules existing. The next important rule is separation of concerns and the single responsibility principle for functions, components, hooks, and modules — keep things small and readable. The last rule is strict separation between the user interface (React + Tailwind level) and application/business logic, utilities, and state management. Naming conventions should follow the domain language where possible. This is just the general context; leave out anything that is not relevant for your given input.
              Write and craft the code by separating it into individual components, hooks, utilities, and modules. Output the whole code created, not just the component names!
              Output the code of each component or module into the 'components' output property and put the corresponding file name into the fileNames array property; values must match exactly. A slash in the file name results in an extra subfolder. The company system automatically puts all output files in a separate folder so just use the relative path afterwards when structuring file names output.
            The given input is assumed to be small enough to create in one go. If for some reason it does not fit or quality would be compromised doing it in one go, instead leave a comment starting with //TODO and describe a task for either humans or AI to finish.''',
          outputName: 'react_artifacts',
          outputObjectDescription: 'structured_code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

class EvaluateCurrentStateRequestPayload extends OpenAiRequestPayload {
  EvaluateCurrentStateRequestPayload({required super.input})
      : super(
          instructions:
              '''You are given one or more project code files in a single string. In the project file you find comments starting with //QUESTION which contain questions or statements of uncertainty where the user needs help understanding it. Your job is to review the input, understand it thoroughly and then work through all the comments starting with //QUESTION. Sometimes it makes sense to reformulate the question comments into multiple questions or investigation task in regards to your answer output.
              Your output consists of three parts. First output an answer markdown string where you present a question/investigation you tackled and your explanaition, findings, answer whatever fits below, then the next question. If you split original question comments, leave a remark how your questions in the result correlate with the original comments, the property is called result. The result output string must be formatted in markdown to increase human readability. Second part is a list of requirements usually required files or classes, but can also be other requirements you define, the property name is requirements. Third part is a list of Strings each containing an instruction to do a task for an ai or human coder to do, the property is called tasks. Start each task output String by referencing the file or class name if the filename is not know having the structure of {file_reference} : {actual task}. The Tasks need to be detail rich and can be long if necessary.
              ''',
          outputName: 'inspiration_list',
          outputObjectDescription: 'List of concise inspiration ideas based on the description',
          properties: CodeEvaluationResult.payloadProperties(),
        );
}

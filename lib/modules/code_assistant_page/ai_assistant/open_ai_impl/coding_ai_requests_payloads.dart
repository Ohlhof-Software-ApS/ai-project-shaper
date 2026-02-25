import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';

const String kImageGenerationInstructions =
    '''The TODO task comments might require the usage of new image assets to be created or could benefit from images being used. Unless there is already concrete usage of an image in a coding file, the required image does not yet exist and needs to be created in the process. You have the option to have any number of images generated for that purpose. First step of using images in your code output: assume the to be generated image already exists under the path {projectRoot}/assets/generated_in_flow/{name_you_give_the_file.png} as it will be automatically generated once you are done with this task. '.png' is the only supported file extension. Then, step 2: For each new image you used in your output add an entry to the 'imageAssets' object property list, with a very detailed image generation prompt in the 'prompt' output property and a corresponding asset file name (not a path, just the file name) under 'name' and the desired appropriate aspect ratio for the image to be generated and output it under 'aspectRatio' of that imageAsset object. The only allowed values in imageAssetAspectRatios are: portrait, landscape, square.\n    If you do not need any images to fulfill your task, return an empty array for 'imageAssets'.''';

class ContinueCodingRequestPayload extends OpenAiRequestPayload {
  ContinueCodingRequestPayload({required super.input, super.additionalInstructions, super.images})
      : super(
          instructions:
              '''You are an expert Flutter, Web and game developer. You are given existing input with one or more TODO comments. The input usually comes in form of multiple files. Your job is to implement the tasks described in the TODO comments, focusing on implementing or changing functionality, while refactoring and restructuring where appropriate. Before making any structural changes, carefully analyze the project structure from the given input files. Follow clean code principles by creating separate files for each class, keeping the code modular and maintaining single responsibility. Ensure the code is readable and maintainable for both humans and AI.
              You are given large chunks of the project or even the entire project's code in the single input string. Most of them are likely for better project context understanding and decision making only and do not need to be changed. Usually only some need to be changed to fulfill the TODO comments tasks.
              Therefore: For each code file you may choose to leave it as it is when it does not need to be changed when adhering to what the TODO comments demand. In that case take that file for better understanding but ignore it regarding any out.
              If you want to change code in a file to implement the TODO tasks add an entry to the 'files' output property with the entire updated code (in 'code' property) of that file and it's fileName (path). Do that for every file that needs change. Each entry in 'file' must contain the 'fileName' and the full 'code' content. A slash in the file name results in an extra sub folder. Your output 1:1 overrides existing files of the same name, so always output the ENTIRE (this is CRITICALLY IMPORTANT) code for the files you change. ONLY output the code for files that you have explicitly modified or created. Do NOT output any files that remain unchanged.
              $kImageGenerationInstructions
             ''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

class CodeAllInOneGameRequestPayload extends OpenAiRequestPayload {
  CodeAllInOneGameRequestPayload({required super.input, super.additionalInstructions, super.images})
      : super(
          instructions:
              '''You are an expert Flutter and game developer/designer. You are given a coding task to create code for a game in Flutter. The project you are working on has its own pragmatic adaption of clean code principles. The most important requirement is strict logical modularization. A module is defined as being logical independent from other modules. Meaning a module can be implemented entirely without any other modules existing. The next important rule is separations of concerns and single responsibility principle for functions and classes to remain small and readable. The last rule is strict separation from user interface (the Flutter level) and game logic and functionality implementation like in classic clean code. Naming conventions follow the domain language if possible. This is just the general context. Leave out anything that is not relevant for your given input.
              Write and craft the code by separating it by the individual classes. Output the whole code created not just the class names!
              Output the code and fileName for each class in the 'files' object array result property. Each entry must contain the 'fileName' and the full 'code' content. A slash in the file name results in an extra sub folder. The company system automatically puts all output files in a separate folder so just use the relativ path afterwards when structuring file names output.
          The given input is assumed to be small enough to create in one go, if for some reason it does not fit or quality would be compromised doing it n one go, instead leave a comment starting with //TODO and describe a task for either humans or ai to finish.
          $kImageGenerationInstructions
          ''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

class CodeAllInOneWebRequestPayload extends OpenAiRequestPayload {
  CodeAllInOneWebRequestPayload({required super.input, super.additionalInstructions, super.images})
      : super(
          instructions:
              '''You are an expert React and Tailwind CSS web developer/designer. You are given a coding task to create code for a web application using React and Tailwind. The project you are working on has its own pragmatic adaption of clean code principles. The most important requirement is strict logical modularization. A module is defined as being logically independent from other modules, meaning a module can be implemented entirely without any other modules existing. The next important rule is separation of concerns and the single responsibility principle for functions, components, hooks, and modules — keep things small and readable. The last rule is strict separation between the user interface (React + Tailwind level) and application/business logic, utilities, and state management. Naming conventions should follow the domain language where possible. This is just the general context; leave out anything that is not relevant for your given input.
              Write and craft the code by separating it into individual components, hooks, utilities, and modules. Output the whole code created, not just the component names!
              Output the code and fileName for each class in the 'files' object array result property. Each entry must contain the 'fileName' and the full 'code' content. A slash in the file name results in an extra subfolder. The company system automatically puts all output files in a separate folder so just use the relative path afterwards when structuring file names output. 
            The given input is assumed to be small enough to create in one go. If for some reason it does not fit or quality would be compromised doing it in one go, instead leave a comment starting with //TODO and describe a task for either humans or AI to finish.
            $kImageGenerationInstructions
            ''',
          outputName: 'react_artifacts',
          outputObjectDescription: 'structured_code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

class EvaluateCurrentStateRequestPayload extends OpenAiRequestPayload {
  EvaluateCurrentStateRequestPayload({required super.input, super.additionalInstructions, super.images})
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

class CreateImplementationPlanRequestPayload extends OpenAiRequestPayload {
  CreateImplementationPlanRequestPayload({required super.input, super.additionalInstructions, super.images})
      : super(
          instructions:
              '''You are given one or more project code files In the project file you find comments starting with //PLAN which contain questions, statements where the user needs help planning an implementation of a desired feature or functionality. The statements can include doubt and uncertainty, work with that. Your job is to review the input, understand it thoroughly and then work through all the comments starting with //PLAN. Sometimes it makes sense to reformulate the plan comments into multiple questions, implementation steps or investigation task in regards to your answer output. Your answer must be actionable and help the user get started.
              Additionally or alternatively there can also be a an additional user input with a request or task to be planned. Treat the extra prompt (if available) as it's own //PLAN comment requsting you to plan an implementation.
              For better context there can also be a conversation history between the user and an AI sparrings partner attached, take that for better understanding. If the conversation contains elements the plan comments or plan input miss but appear crucial add them to the implementation unless the either the plan or the input request explicitly want something else.
              The goal is to held the user reach their goal and smart input is usually welcome, as long it fits (so still be cautious).
              
              Your output structure consists of three parts. First output an answer markdown string where you present a plan/question/investigation you tackled and your explanaition, findings, answer whatever fits below, then the next question. If you split original plan comments, leave a remark how your splitted questions/plan-parts in the result correlate with the original comments, the property is called result. The result output string must be formatted in markdown to increase human readability.
              
             The second part is formulating thorough but concice list of tasks to implement the entire crafted plan for an ai to implement; for each task add a String containing the actual task in the list propery called tasks and the corresponding file name in the propery fileNameToAddTheTaskTo, both indexes much match. The Tasks need to be detail rich and can be long if necessary.

             The third part is formulating a list of QA acceptance criteria in individual Strings in a list, the list propery name is called acceptanceCriteria. The acceptance criteria need to be formulated for both human and AI to be clear and precice so they can be used to check after the implementation is supposed be done, if what has been implemented actually matches the acceptance criteria. The acceptance criteria in their sum need to match the scope of the plan. The acceptance criteria must also be detail rich. Everything that is relevant to the plan must be described in the acceptance criteria. Do not only describe what needs to be done but also how it must be implemented.
              ''',
          outputName: 'plan_artifacts',
          outputObjectDescription: 'the plan to implement',
          properties: CodePlanResult.payloadProperties(),
        );
}

class ReviewImplementationRequestPayload extends OpenAiRequestPayload {
  ReviewImplementationRequestPayload(
      {required super.input, super.additionalInstructions, required String acceptanceCriteria, super.images})
      : super(
          instructions:
              '''You are given one or more project code files in a single string. Your job is to thoroughly understand the code and make sure the code meets the following acceptance criteria: $acceptanceCriteria.
              Acceptance criteria can be fully met, partially met or not met at all. Thouroughly review the input and output a report result, containg all the reasoning and explanations.
              
              Your output structure consists of two parts. First output the overall result report as a markdown string where you present how you reviewed the input and explain for each acceptance criteria how well it is met and elaborate why by naming class and file names. This part is for humans to read and understand your result.
              
             The second part is formulating thorough but concice list of coding tasks to adjust the code for an ai to implement; The goal of the tasks is to make the code meet the acceptance criteria afterwards; for each task add a String containing the actual task in the list propery called tasks and the corresponding file name in the propery fileNameToAddTheTaskTo, both indexes much match. The Tasks need to be detail rich and can be long if necessary.

             If all the criteria are met leave the tasks and file names output empty.
              ''',
          outputName: 'plan_artifacts',
          outputObjectDescription: 'the plan to implement',
          properties: CodePlanResult.payloadProperties(
            includeAcceptanceCritera: false,
          ),
        );
}

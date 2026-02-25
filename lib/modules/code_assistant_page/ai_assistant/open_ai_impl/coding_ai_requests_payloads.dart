import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';

const String kImageGenerationInstructions =
    '''The TODO task comments might require the usage of new image assets to be created or could benefit from images being used. Unless there is already concrete usage of an image in a coding file, the required image does not yet exist and needs to be created in the process. You have the option to have any number of images generated for that purpose. First step of using images in your code output: assume the to be generated image already exists under the path {projectRoot}/assets/generated_in_flow/{name_you_give_the_file.png} as it will be automatically generated once you are done with this task. '.png' is the only supported file extension. Then, step 2: For each new image you used in your output add an entry to the 'imageAssets' object property list, with a very detailed image generation prompt in the 'prompt' output property and a corresponding asset file name (not a path, just the file name) under 'name' and the desired appropriate aspect ratio for the image to be generated and output it under 'aspectRatio' of that imageAsset object. The only allowed values in imageAssetAspectRatios are: portrait, landscape, square.\n    If you do not need any images to fulfill your task, return an empty array for 'imageAssets'.''';

class ContinueCodingRequestPayload extends OpenAiRequestPayload {
  ContinueCodingRequestPayload({
    required super.input,
    super.additionalInstructions,
    super.images,
    super.projectFiles,
    super.contextSections,
    super.conversationHistory,
  }) : super(
          instructions:
              '''You are an expert Flutter, Web and game developer. You are given existing project input with one or more TODO comments. The project context can be delivered as multiple discrete payload entries (for example one entry per file) plus optional additional context sections. Treat all provided entries as one coherent project snapshot.
              Your job is to implement the tasks described in the TODO comments, focusing on implementing or changing functionality, while refactoring and restructuring where appropriate. Before making structural changes, analyze the project structure from all provided context entries.
              Follow clean code principles by creating separate files for each class, keeping code modular and maintaining single responsibility. Ensure code is readable and maintainable for both humans and AI.
              You may receive large chunks of project context. Most of it can be reference-only and might not require changes. Therefore: for each code file you may leave it unchanged when no modification is needed to fulfill TODO tasks.
              If you want to change code in a file to implement TODO tasks add an entry to the 'files' output property with the entire updated code (in 'code') and its fileName (path). Each entry must contain 'fileName' and full 'code'. A slash in fileName creates subfolders. Output overrides existing files 1:1, so always output ENTIRE code for changed files. ONLY output files explicitly modified or created. Do NOT output unchanged files.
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
  EvaluateCurrentStateRequestPayload({
    required super.input,
    super.additionalInstructions,
    super.images,
    super.projectFiles,
    super.contextSections,
    super.conversationHistory,
  }) : super(
          instructions:
              '''You are given project code context that may arrive either as one combined block or as multiple discrete entries (for example one entry per file). In the code context you find comments starting with //QUESTION which contain questions or statements of uncertainty where the user needs help understanding it. Your job is to review the input thoroughly and then work through all comments starting with //QUESTION. Sometimes it makes sense to reformulate the question comments into multiple questions or investigation tasks in regards to your answer output.
              Your output consists of three parts. First output an answer markdown string where you present a question/investigation you tackled and your explanation/findings/answer, then the next question. If you split original question comments, leave a remark how your questions in the result correlate with original comments. This property is called result.
              Second part is a list of requirements usually required files or classes, but can also be other requirements you define (property name: requirements).
              Third part is a list of task strings (property: tasks). Start each task string by referencing file or class name when known, with structure {file_reference} : {actual task}. Tasks need to be detail rich and can be long if necessary.
              ''',
          outputName: 'inspiration_list',
          outputObjectDescription: 'List of concise inspiration ideas based on the description',
          properties: CodeEvaluationResult.payloadProperties(),
        );
}

class CreateImplementationPlanRequestPayload extends OpenAiRequestPayload {
  CreateImplementationPlanRequestPayload({
    required super.input,
    super.additionalInstructions,
    super.images,
    super.projectFiles,
    super.contextSections,
    super.conversationHistory,
  }) : super(
          instructions:
              '''You are given project context that may include one or more code files, either as a single text block or as multiple discrete entries. In this context you may find comments starting with //PLAN which contain questions, statements or uncertainty where the user needs help planning implementation for desired features/functionality. Review all provided context thoroughly and work through every //PLAN item.
              Additionally there can be an extra user input request/task to be planned. Treat that prompt as its own //PLAN item.
              The explicit plan request can be provided either in the main user input entry or as a dedicated context section named "PLAN REQUEST" (for example inside a project snapshot note entry). Treat both forms as authoritative user intent.
              Optional conversation history may also be attached for better intent/context understanding. Use it for planning quality. If conversation contains crucial missing details, include them unless explicit //PLAN or user prompt conflicts.

              Your output structure consists of three parts:
              1) result: markdown explanation of your plan/investigations. If you split original plan comments, explain mapping.
              2) tasks + fileNameToAddTheTaskTo: thorough, actionable implementation tasks for AI/human coding. Indexes must match.
              3) acceptanceCriteria: detailed QA acceptance criteria that fully cover plan scope and implementation quality. Criteria must be precise, testable, and complete.
              ''',
          outputName: 'plan_artifacts',
          outputObjectDescription: 'the plan to implement',
          properties: CodePlanResult.payloadProperties(),
        );
}

class ReviewImplementationRequestPayload extends OpenAiRequestPayload {
  ReviewImplementationRequestPayload({
    required super.input,
    super.additionalInstructions,
    required String acceptanceCriteria,
    super.images,
    super.projectFiles,
    super.contextSections,
    super.conversationHistory,
  }) : super(
          instructions:
              '''You are given project code context that can be provided as one combined string or as multiple discrete file/context entries. Your job is to thoroughly understand the current state and check whether it meets the following acceptance criteria: $acceptanceCriteria.
              Acceptance criteria can be fully met, partially met, or not met. Perform a thorough review and output an explanatory report.

              Your output structure consists of two parts. First output a markdown result report where you explain how you reviewed the context and evaluate each acceptance criterion, naming relevant class/file references.

              Second, output a detailed but concise task list for coding adjustments (tasks + fileNameToAddTheTaskTo, index-aligned) so implementation can satisfy acceptance criteria.

              If all criteria are met, leave tasks and file names empty.
              ''',
          outputName: 'plan_artifacts',
          outputObjectDescription: 'the plan to implement',
          properties: CodePlanResult.payloadProperties(
            includeAcceptanceCritera: false,
          ),
        );
}

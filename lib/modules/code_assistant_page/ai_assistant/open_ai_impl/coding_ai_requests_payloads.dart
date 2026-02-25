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
              '''You are given project context that may include one or more code files, either as a single text block or as multiple discrete entries. Treat every provided entry as part of one coherent project snapshot.
              In this context you may find comments starting with //PLAN that request implementation planning. There can also be an explicit detached plan request from the user.

              Detached plan request handling:
              - The explicit request can appear in main input and/or in a dedicated context section named "PLAN REQUEST".
              - Treat both as authoritative user intent and include them in scope.
              - Optional conversation history may be attached for this planning step only. Use it to disambiguate intent.

              Scope rules:
              - Plan only implementation work for the main project codebase.
              - Do not plan automated test work unless explicitly requested by the user.
              - Avoid suggesting changes in test/integration_test folders for this planning flow.

              Output contract (strict):
              1) result: markdown explanation of your reasoning, including mapping when you split/merge original //PLAN items.
              2) tasks + fileNameToAddTheTaskTo: strict index-aligned arrays with the same length. tasks[i] MUST belong to fileNameToAddTheTaskTo[i].
              3) acceptanceCriteria: detailed, testable quality criteria covering the whole planned scope.

              If no implementation work is needed, return empty tasks and empty fileNameToAddTheTaskTo arrays while still returning a meaningful result and acceptanceCriteria.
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
              '''You are given project code context that can be provided as one combined string or as multiple discrete file/context entries. Treat all entries as one coherent snapshot and review the current implementation against the acceptance criteria below.

              Acceptance criteria:
              $acceptanceCriteria

              Review output contract (strict):
              1) result: markdown review report with criterion-by-criterion verdicts and relevant file/class references.
              2) tasks + fileNameToAddTheTaskTo: strict index-aligned arrays with identical length where tasks[i] maps to fileNameToAddTheTaskTo[i].

              Scope rules:
              - Focus on implementation quality and criteria compliance.
              - Do not introduce automated-test planning unless criteria explicitly demand it.

              If all criteria are met, return empty tasks and empty fileNameToAddTheTaskTo.
              ''',
          outputName: 'plan_artifacts',
          outputObjectDescription: 'the plan to implement',
          properties: CodePlanResult.payloadProperties(
            includeAcceptanceCritera: false,
          ),
        );
}

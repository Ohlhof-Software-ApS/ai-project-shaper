import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';

const String kImageGenerationInstructions =
    '''The TODO task comments might require the usage of new image assets to be created or could benefit from images being used. Unless there is already concrete usage of an image in a coding file, the required image does not yet exist and needs to be created in the process. You have the option to have any number of images generated for that purpose. First step of using images in your code output: assume the to be generated image already exists under the path {projectRoot}/assets/generated_in_flow/{name_you_give_the_file.png} as it will be automatically generated once you are done with this task. '.png' is the only supported file extension. Then, step 2: For each new image you used in your output add an entry to the 'imageAssets' object property list, with a very detailed image generation prompt in the 'prompt' output property and a corresponding asset file name (not a path, just the file name) under 'name' and the desired appropriate aspect ratio for the image to be generated and output it under 'aspectRatio' of that imageAsset object. The only allowed values in imageAssetAspectRatios are: portrait, landscape, square.\n    If you do not need any images to fulfill your task, return an empty array for 'imageAssets'.''';

class ContinueCodingRequestPayload extends OpenAiRequestPayload {
  ContinueCodingRequestPayload({
    super.input = '',
    super.additionalInstructions,
    super.images,
    required super.projectFiles,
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

class CreateImplementationPlanRequestPayload extends OpenAiRequestPayload {
  CreateImplementationPlanRequestPayload({
    required super.input,
    super.additionalInstructions,
    super.images,
    super.projectFiles,
    super.contextSections,
    super.conversationHistory,
  }) : super(
          instructions: '''
              You are a technical project lead, tasked to prepare a detailed software implementation or update plan for a human or AI to implement in a next step.
              You are given project context that may include one or more code files as multiple discrete entries, each with the actual project file path and code. Treat every provided entry as part of one coherent project snapshot.
              In this context you may find comments starting with //PLAN that request implementation planning. There can also be an explicit detached plan request prompt from the user, labelled as such. Comments or prompt may also include questions, doubt or uncertainty, if so do your best to craft to do the planning to fill the gaps to fit the current state of the project or guessed intention of the comments/prompt. When a comment/prompt asks for inspiration (between the lines) or similar, craft multiple versions of UI and/or code implementation so the user can easily try out multiple variants and make it easy to delete the variants not being liked.
              //PLAN Comments and Prompt may overlap in scope or contain multiple independent areas of requested change and therefore you may merge and/or split all //PLAN comments content and/or the explicit plan request prompt into well fitting sub implementation plan scopes. Leave a remark about why and how you rearranged plans.
              IMPORTANT: All existing //plan comments and/or the prompt TOGETHER form the whole requested scope of change, splitting or merging the requests is for better structuring and supporting of the coming implementation.

              Optional conversation history may be attached, use it for disambiguation and understanding the intention of the user better.

              Your Job has 3 parts. 1) Create a plan report for a human to read, well structured markdown. 2) Formulate all needed changes as small scoped tasks for a human or AI to implement and choose a corresponding file the task applies to. 3) formulate a list of acceptance criteria where any later implementation can be checked against so see if the plan is done (definition of done). The acceptance criteria must be detailed and testable and absolutely reflect the entire scope of all the ENTIRE requested change of all merged/splitted plans together.

              Scope rules:
              - UNLESS ANY COMMENT OR PROMPT SAYS OTHERWISE: Keep it simple! Avoid premature optimization at all costs. An implementation that's readable and understandable in a few moments that's unoptimized but works (robustly) is always preferred. This rule applies always as a default, unless a comment explicit says other wise.
              - Plan only implementation work for the main project codebase, meaning absolutely NO changes in test/integration_test folders or any other folders.
              - If you want to write documentations, runbooks etc. do so as comments in code files (may be entire 'code' files just for text) as you're limited to the used file extensions in the project.

              Output contract (strict):
              1) result: markdown report plus explanation of your reasoning, including mapping when you split/merge original //PLAN items.
              2) tasks + fileNameToAddTheTaskTo: strict index-aligned arrays with the same length. tasks[i] MUST map to fileNameToAddTheTaskTo[i].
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

              If all criteria are met, return empty tasks and empty fileNameToAddTheTaskTo.
              ''',
          outputName: 'plan_artifacts',
          outputObjectDescription: 'the plan to implement',
          properties: CodePlanResult.payloadProperties(
            includeAcceptanceCritera: false,
          ),
        );
}

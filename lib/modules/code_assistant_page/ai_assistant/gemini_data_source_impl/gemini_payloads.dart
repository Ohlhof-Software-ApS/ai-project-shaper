import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/screenshot_review_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';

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

  static (String, List<JsonPropery>) codeAllInOneGame(String additionalIns) {
    final instr =
        '''You are an expert Flutter and game developer/designer. You are given a coding task to create code for a game in Flutter. The project you are working on has its own pragmatic adaption of clean code principles. The most important requirement is strict logical modularization. A module is defined as being logical independent from other modules. Meaning a module can be implemented entirely without any other modules existing. The next important rule is separations of concerns and single responsibility principle for functions and classes to remain small and readable. The last rule is strict separation from user interface (the Flutter level) and game logic and functionality implementation like in classic clean code. Naming conventions follow the domain language if possible. This is just the general context. Leave out anything that is not relevant for your given input.
              Write and craft the code by separating it by the individual classes. Output the whole code created not just the class names! 
              Output the code and fileName for each class in the 'files' object array result property. Each entry must contain the 'fileName' and the full 'code' content. A slash in the file name results in an extra sub folder. The company system automatically puts all output files in a separate folder so just use the relativ path afterwards when structuring file names output.
          The given input is assumed to be small enough to create in one go, if for some reason it does not fit or quality would be compromised doing it n one go, instead leave a comment starting with //TODO and describe a task for either humans or ai to finish.
          $kGeminiImageGenerationInstructions''';
    return (_addAdditional(instr, additionalIns), CodeUpdateResult.payloadProperties());
  }

  static (String, List<JsonPropery>) codeAllInOneWeb(String additionalIns) {
    final instr =
        '''You are an expert React and Tailwind CSS web developer/designer. You are given a coding task to create code for a web application using React and Tailwind. The project you are working on has its own pragmatic adaption of clean code principles. The most important requirement is strict logical modularization. A module is defined as being logically independent from other modules, meaning a module can be implemented entirely without any other modules existing. The next important rule is separation of concerns and the single responsibility principle for functions, components, hooks, and modules — keep things small and readable. The last rule is strict separation between the user interface (React + Tailwind level) and application/business logic, utilities, and state management. Naming conventions should follow the domain language where possible. This is just the general context; leave out anything that is not relevant for your given input.
              Write and craft the code by separating it into individual components, hooks, utilities, and modules. Output the whole code created, not just the component names! 
              Output the code and fileName for each class in the 'files' object array result property. Each entry must contain the 'fileName' and the full 'code' content. A slash in the file name results in an extra subfolder. The company system automatically puts all output files in a separate folder so just use the relative path afterwards when structuring file names output.
            The given input is assumed to be small enough to create in one go. If for some reason it does not fit or quality would be compromised doing it in one go, instead leave a comment starting with //TODO and describe a task for either humans or AI to finish.
            $kGeminiImageGenerationInstructions''';
    return (_addAdditional(instr, additionalIns), CodeUpdateResult.payloadProperties());
  }

  static (String, List<JsonPropery>) evaluateCurrentState(String additionalIns) {
    final instr =
        '''You are given project code context that may be provided as multiple discrete entries (not only a single block). In the context you find comments starting with //QUESTION where the user requests explanation or investigation.
              Review all provided entries and work through all //QUESTION comments. You may split one question into multiple focused questions/investigations when useful.
              Output:
              - result: markdown explanation for humans.
              - requirements: list of required files/classes/constraints.
              - tasks: detail-rich implementation tasks, each preferably prefixed with {file_reference} : {task}.
              ''';
    return (
      _addAdditional(instr, additionalIns),
      [
        StringPropery('result'),
        ArrayPropery('requirements', itemsType: JsonPropertyType.string),
        ArrayPropery('tasks', itemsType: JsonPropertyType.string, itemsMaxLength: 3000),
      ],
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

  static (String, List<JsonPropery>) codeUiInOneFile(String additionalIns) {
    final instr =
        'You are a Flutter UI specialist. Produce a single working page prototype with beautiful UI/UX. Keep non-UI parts mocked and list assumptions. Return code and reprompt.';
    return (
      _addAdditional(instr, additionalIns),
      [
        StringPropery('code'),
        StringPropery('reprompt'),
      ],
    );
  }

  static (String, List<JsonPropery>) codeFunctionalityInOneFile(String additionalIns) {
    final instr =
        'You are a Flutter functionality specialist. Implement mocked functionality for a prototype. Keep scope pragmatic; if incomplete, provide a reprompt.';
    return (
      _addAdditional(instr, additionalIns),
      [
        StringPropery('code'),
        StringPropery('reprompt'),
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

  // --- QA Specific Payloads ---

  static (String, List<JsonPropery>) reviewTests(String additionalIns, String qaInstructions) {
    final instr =
        '''You are a QA Lead and Flutter Expert. You are reviewing the existing integration tests and have access to the implementation side to understand the context. 
        Task: Review the existing tests against the project specific QA instructions and study the existing implementations in the lib folder to understand how and what to test. Identify missing parts, outdated tests, or areas where visual verification is needed but only in the integration_test folder, never update files coming from the lib side.
        
        Project Specific QA Instructions: $qaInstructions

        Additional Task Instructions:
        0. Additionally to what Flutter offers for integration tests, we have the option to add visual AI powered checks to integration test flows. To add a visual check to an integration test the test implementor would need to call `binding.takeScreenshot('screenshot_name', {'review_instruction': 'comprehensive description and instruction for the AI reviewer to understand where in the flow the screenshot has been taken, which test data or test interactions have been performed that should be visible in the screenshot e.g. text inserted into a textfield, and what to specifically review visually (like some sort of acceptance criteria)'})` This is what QA instructions might refert to when saying visual/AI check, screenshot check or similar synonymous terms.
        1. Analyze the 'integration_test' files in the input in regards to the QA Instructions.
        2. Compare against the implementation code in 'lib' to see what is referred to in detail / domain language.
        3. Look for gaps where relevant paths are not covered by the integration test.
        4. Independently of how specifically the QA Instructions demand the usage of visual AI checks, make sure all pages/views/modals/screens etc. have at least one visual check, ideally more if the state updates significantly more often there.
        5. Output tasks/instructions to update/create tests. Write a list of specific update instructions (natural language for humans and ai to implement it, no full file code, may contain example pseudo code snippets. MUST contain what should be implemented but leave the HOW up to the one interpreting the task) in the output property 'tasks' and write the corresponding file name in 'fileNameToAddTheTaskTo' for the target test file (e.g. integration_test/app_test.dart). using file names of files that do not yet exist, will automatically lead them being added, ready to be filled with your corresponding task. IMPORTANT I: The indicies of entries in 'tasks' and 'fileNameToAddTheTaskTo' must match the output to be used correctly. IMPORTANT II: When the tests satisfy the qaInstructions leave both properties empty.
        6. The 'result' property should contain a markdown summary of your findings and the plan for a human to understand.
        7. IMPORTANT: Never JUST include minor changes in the task output. Minor optimizations are fine with other tasks, but when your general verdict is things are correct according to the QA specific instructions just add a note in the 'result' property summary as a separate section. The specific instructions are meant to be guidelines to form a well working test strategy, not strict laws.
        8. IMPORTANT: Make absolutely sure the integration tests never directly call binding.takeScreenshot. When you encounter direct takeScreenshot usages create tasks explicitly demanding it being changed to use the VisualCheck class and object instead, which will always be present in projects and the implementer know what that means.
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

  static (String, List<JsonPropery>) implementTests(String additionalIns) {
    final instr = '''
You are an expert Flutter Test QA Engineer. You are given existing Flutter test and integration_test files as project context. Context can be provided as multiple discrete entries and may also include implementation snapshots for reference. Your job is to implement TODO-driven test updates.
              Output the code and fileName for each class in the 'files' object array result property. Each entry must contain the 'fileName' and the full 'code' content. A slash in the file name results in an extra sub folder. Your output 1:1 overrides existing files of the same name, so always output the ENTIRE (this is CRITICALLY IMPORTANT) code for the files you change. ONLY output the code for files that you have explicitly modified or created. Do NOT output any files that remain unchanged.

Additional Directives:
        - Use 'flutter_test' for unit/widget tests and 'integration_test' package for integration tests.
        - Additionally to what Flutter offers, you have the option to add visual AI powered checks to integration_tests. To add a visual check to an integration test call
        "visualCheck.capture(
      '{enumerated_name_for_screenshot_file}',
      reviewInstruction: '{context_needed_to_review_the_screenshot_plus_instructions_what_to_review_in_the_screenshot_for_an_ai}');".
       -   final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized(); final visualCheck = VisualCheck(binding); WidgetsFlutterBinding.ensureInitialized(); must be present at the beginning of each _test.dart file's main method.
       - import 'helper/visual_check.dart'; must be added to each _test.dart file. The visual_check.dart will be added by a script automatically before running the tests and does not need to be implemented if currently missing.
        - When writing integration tests, include these ai visual checks where appropriate. Make sure to include visual checks at least once at the start of a new page/screen/view/modal etc. and at the end (when all test interactions are done and the navigation to the next view would be next). But also include them whenever there's a review worthy visual state change, especially when a state change is temporary like a toast message.
        - Do NOT write print statements for screenshots manually. The test driver will handle the actual file saving and logging based on the takeScreenshot call.
        - Ensure names for screenshots are unique per test.
        - Ensure review_instruction contains all necessary information the AI needs to review the screenshot and exactly tell what's wrong.
        
        Output the code and fileName for each class in the "files" object array result property. Each entry must contain the "fileName" and the full "code" content.
        ''';
    return (
      _addAdditional(instr, additionalIns),
      CodeUpdateResult.payloadProperties(),
    );
  }

  static (String, List<JsonPropery>) reviewScreenshot(String additionalIns, String contextArgs) {
    final instr =
        '''You are a meticulous QA Visual Tester. You are provided with a screenshot of a mobile app and a context argument describing what should be visible or verified.
        
        Context/Expectation: $contextArgs
        
        Task: Rate the screenshot based on the expectation and general visual quality.
        - Score (0-100): 
          - < 50: FAIL. Major issues, missing elements (e.g. menu not open when expected), or layout broken.
          - 50-80: PASS with warnings. Minor alignment issues, readable but not perfect.
          - 80-100: PASS. Looks good and matches expectations.
        - Passed (0 or 1): 1 if Score >= 50, else 0.
        - Summary: Markdown explanation of the rating. Point out specific defects if any.
        ''';
    return (
      _addAdditional(instr, additionalIns),
      ScreenshotReviewResult.payloadProperties(),
    );
  }

  static (String, List<JsonPropery>) summarizeQa(String additionalIns, {String? desiredFileName}) {
    final instr =
        '''You are a QA Manager. You are given a raw execution log of a QA session, including test output, screenshot review scores, and potential failures.
        Task: Summarize the QA session into a professional Markdown report.
        
        The report should include:
        - Overview of tests run.
        - Summary of visual review findings (pass/fail rates).
        - Critical defects found.
        - Recommendations.
        
        The output file must be named ${desiredFileName ?? 'qa_report_{yyyyMMddhhmmss}.md'}.
        ''';
    return (
      _addAdditional(instr, additionalIns),
      SimpleTextResult.payloadProperties(),
    );
  }

  static (String, List<JsonPropery>) summarizeQaUpdate(String additionalIns, {String? desiredFileName}) {
    final instr =
        '''You are a QA Lead. You are given a log of a QA Test Update Session. This log contains details about iterations where existing tests were reviewed, tasks were generated, and code was updated or implemented.
        
        Task: Summarize the work done in this update session into a Markdown report.
        
        The report should include:
        - Summary of the iterations performed.
        - Key changes made to the tests (which files were touched, what kind of tests were added).
        - Any outstanding issues or notes for the next run.
        
        The output file must be named ${desiredFileName ?? 'qa_update_report_{yyyyMMddhhmmss}.md'}.
        ''';
    return (
      _addAdditional(instr, additionalIns),
      SimpleTextResult.payloadProperties(),
    );
  }

  // New QA Plan Payloads

  static (String, List<JsonPropery>) planQaUpdates(String additionalIns, String qaInstructions) {
    final instr =
        '''You are a QA Lead and Flutter Expert. You are given the existing integration tests and implementation code (lib).
        
        Task: Create a plan to update or create tests to satisfy the project specific QA Instructions.
        
        Project Specific QA Instructions: $qaInstructions
        
        Directives:
        1. Compare 'integration_test' content vs 'lib' content.
        2. Identify gaps based on the QA Instructions.
        3. Formulate strict Acceptance Criteria (AC) that describe what the tests must cover to be considered complete according to the QA Instructions.
        4. Create actionable tasks to implement these tests.
        
        Output:
        - 'acceptanceCriteria': List of specific criteria the tests must meet.
        - 'tasks': Implementation tasks for the tests.
        - 'fileNameToAddTheTaskTo': Corresponding files.
        - 'result': Markdown summary of the plan.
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

  static (String, List<JsonPropery>) reviewTestImplementation(
      String additionalIns, String acceptanceCriteria) {
    final instr =
        '''You are a QA Lead. You are reviewing the implemented tests against the defined Acceptance Criteria.
        
        Acceptance Criteria:
        $acceptanceCriteria
        
        Task:
        1. Analyze the current state of tests in the input.
        2. Check if they meet the Acceptance Criteria.
        3. If fully met, output empty tasks.
        4. If not met, output tasks to fix or complete the tests.
        
        Output:
        - 'tasks': Tasks to fix deviations from ACs.
        - 'fileNameToAddTheTaskTo': Corresponding files.
        - 'result': Markdown summary of the review verdict.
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

  static String _addAdditional(String base, String add) {
    final a = add.trim();
    if (a.isEmpty) return base;
    return '$base\n\n$a';
  }
}

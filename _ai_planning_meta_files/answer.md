//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/utils/job_models.dart

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:flutter/material.dart';

/// Represents a generator function used to produce a job's result.
typedef JobGenerator = Future<PersistableResult> Function(String prompt);

/// Types of AI code generation jobs supported by the page.
enum JobType {
  ui,
  functionality,
  refactor,
  update,
  allInOne,
  allInOneGame,
  allInOneWeb,
  evaluate,
  plan,
  review, // NEW
  taskApply, // NEW: applying TODO tasks into files
  imageCreate,
  imageRate,
  imageFinetune,
  // NEW: artwork pipeline and prompt crafting
  artworkPipeline,
  artworkPrompt,
  // NEW: imagination step before prompt crafting
  artworkImagine,
  // NEW: parent grouping for batches of imageCreate jobs
  imageBatch,
  // NEW: Git summary job
  gitSummary,
  generic, // NEW: Generic assistant
  visualReview, // NEW: Manual visual review step
  testGeneration, // NEW: QA - Generate integration tests
  testExecution, // NEW: QA - Run tests
  testAnalysis, // NEW: QA - Analyze logs and screenshots
}

/// Status of a job in the job manager.
enum JobStatus {
  queued,
  running,
  saving,
  success,
  error,
  cancelled,
  waiting, // NEW: Waiting for user action
}

/// Immutable snapshot for display + mutable fields updated by the manager.
class GenerationJob {
  GenerationJob({
    required this.id,
    required this.type,
    required this.prompt,
    required this.basePathSnapshot,
    required this.generator,
    this.titleSuffix,
    this.parentId,
    this.groupId,
    this.iteration,
  })  : createdAt = DateTime.now(),
        status = JobStatus.queued;

  final String id;
  final JobType type;
  final String prompt;
  final String basePathSnapshot; // snapshot of the selected path when the job started
  final DateTime createdAt;

  // Optional style/context suffix for display in queues (e.g., selected artwork style)
  final String? titleSuffix;

  // Grouping metadata
  final String? parentId;
  final String? groupId;
  final int? iteration;

  // The generator function captured at job creation time, enabling re-run.
  final JobGenerator generator;

  // Mutable fields managed by AiCodeJobManager
  JobStatus status;
  double? progress; // 0..1 when known. Null if not available.
  String? error;
  PersistableResult? result; // CodeResult or CodeUpdateResult

  // Cooperative cancellation flag. When true, _run() will stop and skip saving results.
  bool isCancelled = false;

  @override
  String toString() => 'GenerationJob(id: $id, type: $type, status: $status)';
}

extension JobTypeX on JobType {
  String get label {
    switch (this) {
      case JobType.ui:
        return 'Generate UI';
      case JobType.functionality:
        return 'Generate Functionality';
      case JobType.refactor:
        return 'Ask for Refactoring';
      case JobType.update:
        return 'Continue Implementation';
      case JobType.allInOne:
        return 'All in One';
      case JobType.allInOneGame:
        return 'All in One - Game';
      case JobType.allInOneWeb:
        return 'All in One - Web';
      case JobType.evaluate:
        return 'Generate Evaluation';
      case JobType.plan:
        return 'Plan Implementation';
      case JobType.review:
        return 'Review';
      case JobType.taskApply:
        return 'Apply Tasks';
      case JobType.imageCreate:
        return 'Create Image';
      case JobType.imageRate:
        return 'Rate Image';
      case JobType.imageFinetune:
        return 'Finetune Image';
      case JobType.artworkPipeline:
        return 'Artwork Pipeline';
      case JobType.artworkPrompt:
        return 'Artwork Prompt';
      case JobType.artworkImagine:
        return 'Imagine Artwork';
      case JobType.imageBatch:
        return 'Image Batch';
      case JobType.gitSummary:
        return 'Git Summary';
      case JobType.generic:
        return 'Generic Assistant';
      case JobType.visualReview:
        return 'Visual Review';
      case JobType.testGeneration:
        return 'QA: Generate Tests';
      case JobType.testExecution:
        return 'QA: Run Tests';
      case JobType.testAnalysis:
        return 'QA: Analyze Results';
    }
  }

  IconData get icon {
    switch (this) {
      case JobType.ui:
        return Icons.auto_awesome;
      case JobType.functionality:
        return Icons.extension;
      case JobType.refactor:
        return Icons.build_circle;
      case JobType.update:
        return Icons.playlist_add;
      case JobType.allInOne:
        return Icons.all_inclusive;
      case JobType.allInOneGame:
        return Icons.sports_esports;
      case JobType.allInOneWeb:
        return Icons.language;
      case JobType.evaluate:
        return Icons.checklist_rtl;
      case JobType.plan:
        return Icons.rule_folder_outlined;
      case JobType.review:
        return Icons.rate_review_outlined;
      case JobType.taskApply:
        return Icons.task_alt;
      case JobType.imageCreate:
        return Icons.image_outlined;
      case JobType.imageRate:
        return Icons.rate_review_outlined;
      case JobType.imageFinetune:
        return Icons.brush_outlined;
      case JobType.artworkPipeline:
        return Icons.hub;
      case JobType.artworkPrompt:
        return Icons.image_search;
      case JobType.artworkImagine:
        return Icons.auto_stories;
      case JobType.imageBatch:
        return Icons.collections;
      case JobType.gitSummary:
        return Icons.history;
      case JobType.generic:
        return Icons.assistant;
      case JobType.visualReview:
        return Icons.visibility;
      case JobType.testGeneration:
        return Icons.science;
      case JobType.testExecution:
        return Icons.play_arrow;
      case JobType.testAnalysis:
        return Icons.analytics;
    }
  }
}


//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/services/test_runner_service.dart

import 'dart:convert';
import 'dart:io';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';

class TestRunResult {
  final String logs;
  final List<String> screenshotPaths;
  final bool success;

  TestRunResult({
    required this.logs,
    required this.screenshotPaths,
    required this.success,
  });

  /// Wraps the test result in a persistable object for the Job system
  PersistableResult toPersistable() {
    return SimpleTextResult(
      fileName: 'test_run_logs.txt',
      content: logs + '\n\nScreenshots found:\n' + screenshotPaths.join('\n'),
    );
  }
}

class TestRunnerService {
  TestRunnerService._();

  /// Runs 'flutter test integration_test' in the [projectRoot].
  /// Assumes the AI has generated tests in `integration_test/`.
  /// Scans for screenshots in common locations after run.
  static Future<TestRunResult> runIntegrationTests(String projectRoot) async {
    final sb = StringBuffer();
    sb.writeln('Running integration tests in $projectRoot...');
    sb.writeln('Command: flutter test integration_test');

    // Ensure we are in the project root
    final workingDir = Directory(projectRoot);
    if (!await workingDir.exists()) {
      return TestRunResult(
        logs: 'Project root does not exist: $projectRoot',
        screenshotPaths: [],
        success: false,
      );
    }

    final fvmDir = Directory('$projectRoot/.fvm');
    final useFvm = await fvmDir.exists();
    final executable = useFvm ? 'fvm' : 'flutter';
    final args = useFvm ? ['flutter', 'test', 'integration_test'] : ['test', 'integration_test'];

    // Use --reporter=expanded for better logs, or just default
    // We might want to pass '-d macos' or similar if running locally on desktop
    // For now, assume default device (which should be the desktop if no device connected)

    int exitCode = -1;
    try {
      final process = await Process.start(
        executable,
        args,
        workingDirectory: projectRoot,
        runInShell: true,
      );

      // Capture output live
      process.stdout.transform(utf8.decoder).listen((data) => sb.write(data));
      process.stderr.transform(utf8.decoder).listen((data) => sb.write(data));

      exitCode = await process.exitCode;
    } catch (e) {
      sb.writeln('Failed to start process: $e');
    }

    sb.writeln('\nProcess exited with code $exitCode');

    // Scan for screenshots
    // The AI is instructed to save screenshots to `test_screenshots/` or `integration_test/screenshots/`
    final screenshots = <String>[];
    final possibleDirs = [
      '$projectRoot/test_screenshots',
      '$projectRoot/integration_test/screenshots',
      '$projectRoot/build/integration_test/screenshots',
    ];

    for (final p in possibleDirs) {
      final d = Directory(p);
      if (await d.exists()) {
        try {
          await for (final entity in d.list(recursive: true)) {
            if (entity is File && _isImage(entity.path)) {
              screenshots.add(entity.path);
            }
          }
        } catch (_) {}
      }
    }
    
    // Also scan root just in case
    try {
       await for (final entity in workingDir.list(recursive: false)) {
          if (entity is File && _isImage(entity.path) && entity.path.contains('screenshot')) {
             screenshots.add(entity.path);
          }
       }
    } catch (_) {}

    return TestRunResult(
      logs: sb.toString(),
      screenshotPaths: screenshots,
      success: exitCode == 0,
    );
  }

  static bool _isImage(String path) {
    final l = path.toLowerCase();
    return l.endsWith('.png') || l.endsWith('.jpg') || l.endsWith('.jpeg');
  }
}


//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_prompt_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';

/// Abstract AI data source interface used across the app.
/// Methods now accept an optional list of [ContextImage]s for general context.

enum ImageGenerationAspectRatio {
  square,
  landscape,
  portrait,
}

abstract class AiDataSource {
  Future<Rating> rateInput(String prompt, {List<ContextImage>? contextImages});

  Future<Summary> createSummary(
      {required String newPrompt, String? existingSummary, List<ContextImage>? contextImages});

  Future<List<String>> searchForInspiration(String description, {List<ContextImage>? contextImages});

  Future<CodeResult> codeUi(String prompt, {List<ContextImage>? contextImages});
  Future<CodeResult> codeFunctionality(String prompt, {List<ContextImage>? contextImages});
  Future<CodeUpdateResult> askForRefactoring(String prompt, {List<ContextImage>? contextImages});
  Future<CodeUpdateResult> codeAllInOne(String input, {List<ContextImage>? contextImages});

  Future<CodeUpdateResult> codeAllInOneGame(String input, {List<ContextImage>? contextImages});
  Future<CodeUpdateResult> codeAllInOneWeb(String input, {List<ContextImage>? contextImages});
  Future<CodeUpdateResult> continueCode(String input, {List<ContextImage>? contextImages});
  Future<CodeEvaluationResult> evaluateCode(String input, {List<ContextImage>? contextImages});
  Future<CodePlanResult> planImplementation(String input, {List<ContextImage>? contextImages});
  Future<CodePlanResult> reviewImplementation(
      {required String input, required String acceptanceCriteria, List<ContextImage>? contextImages});

  Future<ImageResult> createImage(
    String input, {
    int n = 1,
    String background,
    ImageGenerationAspectRatio aspectRatio,
    List<ContextImage>? contextImages,
  });

  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64,
      {double imagePromptStrength = 0.1, List<ContextImage>? contextImages});

  Future<ImageResult> updateImage(
      {required String prompt, required String imagePromptBase64, List<ContextImage>? contextImages});

  Future<ImageRatingResult> rateImage(
      {required String imageBase64, required String requirements, List<ContextImage>? contextImages});

  Future<ArtworkPromptResult> createArtworkPrompt(
      {required String input, required String artworkPresetInstructions, List<ContextImage>? contextImages});

  /// New: imagine a rich character/scene description to seed the artwork pipeline.
  Future<ArtworkDescriptionResult> imagineArtwork(
      {required String input, String? context, List<ContextImage>? contextImages});

  /// Generic prompt response.
  Future<SimpleTextResult> genericPrompt(String prompt, {List<ContextImage>? contextImages});

  /// QA: Generate integration tests files based on project snapshot
  Future<CodeUpdateResult> generateIntegrationTests(String input, {List<ContextImage>? contextImages});

  /// QA: Analyze test logs and screenshots to determine pass/fail and required fixes
  Future<CodePlanResult> analyzeTestRun(
      {required String testLogs, required List<ContextImage> screenshots});
}


//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';

const String kImageGenerationInstructions =
    '''The TODO task comments might require the usage of new image assets to be created or could benefit from images being used. Unless there is already concrete usage of an image in a coding file, the required image does not yet exist and needs to be created in the process. You have the option to have any number of images generated for that purpose. First step of using images in your code output: assume the to be generated image already exists under the path {projectRoot}/assets/generated_in_flow/{name_you_give_the_file.png} as it will be automatically generated once you are done with this task. '.png' is the only supported file extension. Then, step 2: For each new image you used in your output, add a very detailed image generation prompt in the 'imagePrompts' output array and a corresponding asset file name (not a path, just the file name) under 'imageAssetNames'. Finally step 3: Select an appropriate aspect ratio for the image to be generated and output it under 'imageAssetAspectRatios'. The only allowed values in imageAssetAspectRatios are: portrait, landscape, square. Like for the other two image arrays all indicies must match.
    If you do not need any images to fulfill your task, return all 3 arrays empty.''';

// ... existing payloads ...
class ContinueCodingRequestPayload extends OpenAiRequestPayload {
  ContinueCodingRequestPayload({required super.input, super.additionalInstructions, super.images})
      : super(
          instructions:
              '''You are an expert Flutter, Web and game developer. You are given existing input with one or more TODO comments. The input usually comes from multiple files put into a single input string, the beginning and end of each file is marked for easier understanding. Your job is to implement the tasks described in the TODO comments, focusing on implementing or changing functionality, while refactoring and restructuring where appropriate. Before making any structural changes, carefully analyze the project structure from the given input files. Follow clean code principles by creating separate files for each class, keeping the code modular and maintaining single responsibility. Ensure the code is readable and maintainable for both humans and AI.
              Output the code of each class into the 'code' output propery and the corresponding file name goes into the fileNames array property, values of the same index must match. A slash in the file name results in an extra sub folder. Your output 1:1 overrides existing files of the same name, so always output the entire code for each file, do not leave out existig code from the input you want to keep on using.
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
              Outout the code of each class into the 'classes' output propery and the corresponding file name goes into the fileNames array property, values of the same intext must match. A slash in the file name results in an extra sub folder. The company system automatically puts all output files in a separate folder so just use the relativ path afterwards when structuring file names output.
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
              Output the code of each component or module into the 'components' output property and put the corresponding file name into the fileNames array property; values must match exactly. A slash in the file name results in an extra subfolder. The company system automatically puts all output files in a separate folder so just use the relative path afterwards when structuring file names output. 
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
              '''You are given one or more project code files in a single string. In the project file you find comments starting with //PLAN which contain questions, statements where the user needs help planning an implementation of a desired feature or functionality. The statements can include doubt and uncertainty, work with that. Your job is to review the input, understand it thoroughly and then work through all the comments starting with //PLAN. Sometimes it makes sense to reformulate the plan comments into multiple questions, implementation steps or investigation task in regards to your answer output. Your answer must be actionable and help the user get started.
              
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

class RefactorCodeRequestPayload extends OpenAiRequestPayload {
  RefactorCodeRequestPayload({required super.input, super.images})
      : super(
          instructions:
              '''You are an expert Flutter/Dart engineer. Focus on refactoring, cleanup and maintainability improvements without changing externally visible behavior unless explicitly requested. Resolve TODOs, improve naming, extract widgets and classes where it increases clarity, and organize files. Keep changes incremental and safe. Return only the created/updated files in classes + fileNames. Maintain imports and treat external dependencies as fixed.''',
          outputName: 'flutter_artifacts',
          outputObjectDescription: 'structured_code',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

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

class SearchInspirationRequestPayload extends OpenAiRequestPayload {
  SearchInspirationRequestPayload({required super.input, super.images})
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

class GenericPromptRequestPayload extends OpenAiRequestPayload {
  GenericPromptRequestPayload({required super.input, super.additionalInstructions, super.images})
      : super(
          instructions:
              ''''You are a generic digital assistant, you are given a text input and should try help the user with whatever he or she asked for. Output in human readable text, formatted in markdown. The answer can contain code if that has been asked for, but the focus is about helping, explaining, structuring in regards to the question/text input. The property for your answer is called content.'
              ''',
          outputName: 'generic_response',
          outputObjectDescription: 'A generic markdown response',
          properties: SimpleTextResult.payloadProperties(),
        );
}

// --- NEW QA PAYLOADS ---

class GenerateIntegrationTestsRequestPayload extends OpenAiRequestPayload {
  GenerateIntegrationTestsRequestPayload({required super.input, super.additionalInstructions, super.images})
      : super(
          instructions:
              '''You are an expert Flutter Test Engineer. Your goal is to create or update end-to-end integration tests using the `integration_test` package. The user provides a project snapshot and tasks/criteria. 
              1. Create/update `integration_test/app_test.dart` to flow through the key user stories.
              2. Important: Interacting with native permission dialogs or camera hardware is flaky or impossible in integration tests. You MUST use mocks (e.g. `image_picker_platform_interface`, `permission_handler_platform_interface`) to simulate these interactions programmatically. Do NOT try to tap system dialogs.
              3. Insert `await binding.takeScreenshot('screenshot_name');` calls at key UI states to validate visuals later.
              4. Ensure all test files, mocks, and a `test_driver/integration_test.dart` (if needed) are returned. 
              5. If the tests require new dependencies (like `integration_test`, `flutter_test`, `mockito`), add a task in a comment or a file for it, but primarily output the test code.
              ''',
          outputName: 'test_artifacts',
          outputObjectDescription: 'Integration test files and mocks',
          properties: CodeUpdateResult.payloadProperties(),
        );
}

class AnalyzeTestRunRequestPayload extends OpenAiRequestPayload {
  AnalyzeTestRunRequestPayload({required super.input, super.additionalInstructions, super.images})
      : super(
          instructions:
              '''You are a QA Analyst. You are given the console logs from a Flutter integration test run and a set of screenshots captured during the test. 
              Your goal is to analyze the test execution for success/failure and visual correctness.
              1. Check logs for exceptions or failed assertions.
              2. Check screenshots for visual regressions (layout issues, broken images, overflow, wrong text).
              3. Output a detailed markdown report in `result`.
              4. If there are issues (logic or visual), formulate precise coding tasks to fix them in the `tasks` array, pointing to the relevant files in `fileNameToAddTheTaskTo`. If everything is perfect, leave tasks empty.
              ''',
          outputName: 'qa_analysis',
          outputObjectDescription: 'Analysis report and fix tasks',
          properties: CodePlanResult.payloadProperties(includeAcceptanceCritera: false),
        );
}


//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';

const String kGeminiImageGenerationInstructions =
    '''The TODO task comments might require the usage of new image assets to be created or could benefit from images being used. Unless there is already concrete usage of an image in a coding file, the required image does not yet exist and needs to be created in the process. You have the option to have any number of images generated for that purpose. First step of using images in your code output: assume the to be generated image already exists under the path {projectRoot}/assets/generated_in_flow/{name_you_give_the_file.png} as it will be automatically generated once you are done with this task. '.png' is the only supported file extension. Then, step 2: For each new image you used in your output, add a very detailed image generation prompt in the 'imagePrompts' output array and a corresponding asset file name (not a path, just the file name) under 'imageAssetNames'. Finally step 3: Select an appropriate aspect ratio for the image to be generated and output it under 'imageAssetAspectRatios'. The only allowed values in imageAssetAspectRatios are: portrait, landscape, square. Like for the other two image arrays all indicies must match.
    If you do not need any images to fulfill your task, return all 3 arrays empty.''';

/// Concrete Gemini payload builders (text-only) per feature, reusing the same
/// instruction semantics as our OpenAI payloads. Each builder returns
/// a tuple of (instructions, properties).
class GeminiPayloads {
  GeminiPayloads._();

  static (String, List<JsonPropery>) continueCoding(String additionalIns) {
    final instr =
        '''You are an expert Flutter, Web and game developer. You are given existing input with one or more TODO comments. The input usually comes from multiple files put into a single input string, the beginning and end of each file is marked for easier understanding. Your job is to implement the tasks described in the TODO comments, focusing on implementing or changing functionality, while refactoring and restructuring where appropriate. Before making any structural changes, carefully analyze the project structure from the given input files. Follow clean code principles by creating separate files for each class, keeping the code modular and maintaining single responsibility. Ensure the code is readable and maintainable for both humans and AI.
              Outout the code of each class into the 'code' output propery and the corresponding file name goes into the fileNames array property, values of the same index must match. A slash in the file name results in an extra sub folder. Your output 1:1 overrides existing files of the same name, so always output the entire code for each file, do not leave out existig code from the input you want to keep on using.
              $kGeminiImageGenerationInstructions
              ''';
    return (
      _addAdditional(instr, additionalIns),
      _codeUpdateProperties(),
    );
  }

  static (String, List<JsonPropery>) codeAllInOneGame(String additionalIns) {
    final instr =
        '''You are an expert Flutter and game developer/designer. You are given a coding task to create code for a game in Flutter. The project you are working on has its own pragmatic adaption of clean code principles. The most important requirement is strict logical modularization. A module is defined as being logical independent from other modules. Meaning a module can be implemented entirely without any other modules existing. The next important rule is separations of concerns and single responsibility principle for functions and classes to remain small and readable. The last rule is strict separation from user interface (the Flutter level) and game logic and functionality implementation like in classic clean code. Naming conventions follow the domain language if possible. This is just the general context. Leave out anything that is not relevant for your given input.
              Write and craft the code by separating it by the individual classes. Output the whole code created not just the class names!
              Outout the code of each class into the 'classes' output propery and the corresponding file name goes into the fileNames array property, values of the same intext must match. A slash in the file name results in an extra sub folder. The company system automatically puts all output files in a separate folder so just use the relativ path afterwards when structuring file names output.
          The given input is assumed to be small enough to create in one go, if for some reason it does not fit or quality would be compromised doing it n one go, instead leave a comment starting with //TODO and describe a task for either humans or ai to finish.
          $kGeminiImageGenerationInstructions''';
    return (_addAdditional(instr, additionalIns), _codeUpdateProperties());
  }

  static (String, List<JsonPropery>) codeAllInOneWeb(String additionalIns) {
    final instr =
        '''You are an expert React and Tailwind CSS web developer/designer. You are given a coding task to create code for a web application using React and Tailwind. The project you are working on has its own pragmatic adaption of clean code principles. The most important requirement is strict logical modularization. A module is defined as being logically independent from other modules, meaning a module can be implemented entirely without any other modules existing. The next important rule is separation of concerns and the single responsibility principle for functions, components, hooks, and modules — keep things small and readable. The last rule is strict separation between the user interface (React + Tailwind level) and application/business logic, utilities, and state management. Naming conventions should follow the domain language where possible. This is just the general context; leave out anything that is not relevant for your given input.
              Write and craft the code by separating it into individual components, hooks, utilities, and modules. Output the whole code created, not just the component names!
              Output the code of each component or module into the 'components' output property and put the corresponding file name into the fileNames array property; values must match exactly. A slash in the file name results in an extra subfolder. The company system automatically puts all output files in a separate folder so just use the relative path afterwards when structuring file names output.
            The given input is assumed to be small enough to create in one go. If for some reason it does not fit or quality would be compromised doing it in one go, instead leave a comment starting with //TODO and describe a task for either humans or AI to finish.
            $kGeminiImageGenerationInstructions''';
    return (_addAdditional(instr, additionalIns), _codeUpdateProperties());
  }

  static (String, List<JsonPropery>) evaluateCurrentState(String additionalIns) {
    final instr =
        '''You are given one or more project code files in a single string. In the project file you find comments starting with //QUESTION which contain questions or statements of uncertainty where the user needs help understanding it. Your job is to review the input, understand it thoroughly and then work through all the comments starting with //QUESTION. Sometimes it makes sense to reformulate the question comments into multiple questions or investigation task in regards to your answer output.
              Your output consists of three parts. First output an answer markdown string where you present a question/investigation you tackled and your explanaition, findings, answer whatever fits below, then the next question. If you split original question comments, leave a remark how your questions in the result correlate with the original comments, the property is called result. The result output string must be formatted in markdown to increase human readability. Second part is a list of requirements usually required files or classes, but can also be other requirements you define, the property name is requirements. Third part is a list of Strings each containing an instruction to do a task for an ai or human coder to do, the property is called tasks. Start each task output String by referencing the file or class name if the filename is not know having the structure of {file_reference} : {actual task}. The Tasks need to be detail rich and can be long if necessary.
              ''';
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
        '''You are given one or more project code files in a single string. In the project file you find one or more comments starting with //PLAN which contain questions, statements or complexer tasks, where the user needs help planning an implementation of a desired feature or functionality. The statements can include doubt and uncertainty, work with that. Your job is to review the input, understand it thoroughly and then work through all the comments starting with //PLAN. Sometimes it makes sense to reformulate the plan comments into multiple questions, implementation steps or investigation task in regards to your answer output. Your answer must be actionable and help the user get started.
              
              Your output structure consists of three parts. First output an answer markdown string where you present a plan/question/investigation you tackled and your explanaition, findings, answer whatever fits below, then the next question. If you split original plan comments, leave a remark how your splitted questions/plan-parts in the result correlate with the original comments, the property is called result. The result output string must be formatted in markdown to increase human readability.
              
             The second part is formulating thorough but concice list of tasks to implement the entire crafted plan for an ai to implement; for each task add a String containing the actual task in the list propery called tasks and the corresponding file name in the propery fileNameToAddTheTaskTo where your the task will be added as a todo comment by this application, both indexes MUST match. The Tasks need to be detail rich and can be long if necessary.

             The third part is formulating a list of QA acceptance criteria in individual Strings in a list, the list propery name is called acceptanceCriteria. The acceptance criteria need to be formulated for both human and AI to be clear and precice so they can be used to check after the implementation is supposed be done, if what has been implemented actually matches the acceptance criteria. The acceptance criteria in their sum need to match the scope of the plan. The acceptance criteria must also be detail rich. Everything that is relevant to the plan must be described in the acceptance criteria. Do not only describe what needs to be done but also how it must be implemented.

             Your implementation plan may include the creation of any number of images and unless another image has already been imported in one of the code files, assume it does not exist and needs to be generated. When your plan includes the usage of new images, explicitly mention the images with name (just the name, not a path) and description in the 'result' property human readable markdown in a separete section and create an explicit image generation task in the 'tasks' array and the name of the coding file where the image will be used in the fileNameToAddTheTaskTo property with the same index. These tasks will be written as todo comments into the
             A task to generate an image must explicitly state an image should be generated (be precise) as well as where it will be used and what is supposed to be on the image and what it's name should be.
              ''';
    return (
      _addAdditional(instr, additionalIns),
      [
        StringPropery('result', maxLength: 99999),
        ArrayPropery('fileNameToAddTheTaskTo',
            itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 3000),
        ArrayPropery('tasks', itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 30000),
        ArrayPropery('acceptanceCriteria',
            itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 4000),
      ],
    );
  }

  static (String, List<JsonPropery>) reviewImplementation(String additionalIns, String acceptanceCriteria) {
    final instr =
        '''You are given one or more project code files in a single string. Your job is to thoroughly understand the code and make sure the code meets the following acceptance criteria: $acceptanceCriteria.
              Acceptance criteria can be fully met, partially met or not met at all. Thouroughly review the input and output a report result, containg all the reasoning and explanations.
              
              Your output structure consists of two parts. First output the overall result report as a markdown string where you present how you reviewed the input and explain for each acceptance criteria how well it is met and elaborate why by naming class and file names. This part is for humans to read and understand your result.
              
             The second part is formulating thorough but concice list of coding tasks to adjust the code for an ai to implement; The goal of the tasks is to make the code meet the acceptance criteria afterwards; for each task add a String containing the actual task in the list propery called tasks and the corresponding file name in the propery fileNameToAddTheTaskTo, both indexes much match. The Tasks need to be detail rich and can be long if necessary.

             If all the criteria are met leave the tasks and file names output empty.
              ''';
    return (
      _addAdditional(instr, additionalIns),
      [
        StringPropery('result', maxLength: 99999),
        ArrayPropery('fileNameToAddTheTaskTo',
            itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 3000),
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

  static (String, List<JsonPropery>) genericPrompt(String additionalIns) {
    final instr =
        'You are a generic digital assistant, you are given a text input and should try help the user with whatever he or she asked for. Output in human readable text, formatted in markdown. The answer can contain code if that has been asked for, but the focus is about helping, explaining, structuring in regards to the question/text input. The property for your answer is called content.';
    return (
      _addAdditional(instr, additionalIns),
      SimpleTextResult.payloadProperties(),
    );
  }

  // --- NEW QA PAYLOADS ---
  
  static (String, List<JsonPropery>) generateIntegrationTests(String additionalIns) {
    final instr =
        '''You are an expert Flutter Test Engineer. Your goal is to create or update end-to-end integration tests using the `integration_test` package. The user provides a project snapshot and tasks/criteria. 
              1. Create/update `integration_test/app_test.dart` to flow through the key user stories.
              2. Important: Interacting with native permission dialogs or camera hardware is flaky or impossible in integration tests. You MUST use mocks (e.g. `image_picker_platform_interface`, `permission_handler_platform_interface`) to simulate these interactions programmatically. Do NOT try to tap system dialogs.
              3. Insert `await binding.takeScreenshot('screenshot_name');` calls at key UI states to validate visuals later.
              4. Ensure all test files, mocks, and a `test_driver/integration_test.dart` (if needed) are returned. 
              5. If the tests require new dependencies (like `integration_test`, `flutter_test`, `mockito`), add a task in a comment or a file for it, but primarily output the test code.
              ''';
    return (
      _addAdditional(instr, additionalIns),
      _codeUpdateProperties(),
    );
  }

  static (String, List<JsonPropery>) analyzeTestRun(String additionalIns) {
    final instr =
        '''You are a QA Analyst. You are given the console logs from a Flutter integration test run and a set of screenshots captured during the test. 
              Your goal is to analyze the test execution for success/failure and visual correctness.
              1. Check logs for exceptions or failed assertions.
              2. Check screenshots for visual regressions (layout issues, broken images, overflow, wrong text).
              3. Output a detailed markdown report in `result`.
              4. If there are issues (logic or visual), formulate precise coding tasks to fix them in the `tasks` array, pointing to the relevant files in `fileNameToAddTheTaskTo`. If everything is perfect, leave tasks empty.
              ''';
    return (
      _addAdditional(instr, additionalIns),
      [
        StringPropery('result', maxLength: 99999),
        ArrayPropery('fileNameToAddTheTaskTo',
            itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 3000),
        ArrayPropery('tasks', itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 30000),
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
        ArrayPropery('imageAssetNames',
            itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 3000),
        ArrayPropery('imagePrompts',
            itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 9999999),
        ArrayPropery('imageAssetAspectRatios',
            itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 20),
      ];

  static String _addAdditional(String base, String add) {
    final a = add.trim();
    if (a.isEmpty) return base;
    return '$base\n\n$a';
  }
}


//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart

import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_prompt_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/bf_artwork_prompt_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/imagine_artwork_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_image_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/rate_image_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../utils/project_config.dart';

class OpenAiDataSource implements AiDataSource {
  final String apiKey;
  final http.Client _http;
  final Uri _defaultEndpoint;

  OpenAiDataSource(
      {required this.apiKey, http.Client? httpClient, String baseUrl = 'https://api.openai.com/v1/responses'})
      : _http = httpClient ?? http.Client(),
        _defaultEndpoint = Uri.parse(baseUrl);

  String get _addIns => ProjectConfigProvider.currentAdditional;

  /// Helper to convert context images into OpenAI-compatible "input_image" parts.
  Future<List<Map<String, dynamic>>> _loadContextImagesAsOpenAiParts(
      List<ContextImage>? contextImages) async {
    if (contextImages == null || contextImages.isEmpty) return [];
    final parts = <Map<String, dynamic>>[];

    final limit = contextImages.length > 20 ? 20 : contextImages.length;

    for (var i = 0; i < limit; i++) {
      final img = contextImages[i];
      String? b64 = img.base64;

      if (b64 == null) {
        try {
          final file = File(img.path);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
            b64 = base64Encode(bytes);
          } else {
            print('Context image not found at ${img.path}');
            continue;
          }
        } catch (e) {
          print('Error reading context image at ${img.path}: $e');
          continue;
        }
      }

      if (b64 != null) {
        // Based on RateImageRequestPayload logic and instructions.
        // Structure: { "type": "input_image", "image_url": "data:mime;base64,..." }
        final dataUrl = _asDataUrl(b64, img.mimeType);
        parts.add({
          'type': 'input_image',
          'image_url': dataUrl,
        });
      }
    }
    return parts;
  }

  Future<List<String>> contextImagesToPathList(List<ContextImage>? contextImages) async {
    if (contextImages == null || contextImages.isEmpty) return [];
    final parts = List<String>.empty(growable: true);

    final limit = contextImages.length > 20 ? 20 : contextImages.length;

    for (var i = 0; i < limit; i++) {
      final img = contextImages[i];
      parts.add(img.path);
    }
    return parts;
  }

  String _asDataUrl(String b64, String mime) {
    final trimmed = b64.trim();
    if (trimmed.startsWith('data:') || trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return 'data:$mime;base64,$trimmed';
  }

  @override
  Future<Rating> rateInput(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final resp = await _post(RateInputRequestPayload(input: input, images: parts));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return Rating.fromJson(jsonOut);
  }

  @override
  Future<Summary> createSummary(
      {required String newPrompt, String? existingSummary, List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = CreateSummaryRequestPayload(
        input: _mergeSummaryInput(newPrompt: newPrompt, existingSummary: existingSummary), images: parts);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return Summary.fromJson(jsonOut);
  }

  @override
  Future<List<String>> searchForInspiration(String description, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final resp = await _post(SearchInspirationRequestPayload(input: description, images: parts));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return (jsonOut['ideas'] as List?)?.map((e) => e.toString()).toList(growable: false) ?? const <String>[];
  }

  @override
  Future<CodeResult> codeUi(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = CodeUiInOneFileRequestPayload(input: input, images: parts);
    return _executePayload<CodeResult>(payload, CodeResult.fromJson);
  }

  @override
  Future<CodeResult> codeFunctionality(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = CodeFunctionalityInOneFileRequestPayload(input: input, images: parts);
    return _executePayload<CodeResult>(payload, CodeResult.fromJson);
  }

  @override
  Future<CodeUpdateResult> askForRefactoring(String prompt, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = RefactorCodeRequestPayload(input: prompt, images: parts);
    return _executePayload<CodeUpdateResult>(payload, CodeUpdateResult.fromJson);
  }

  @override
  Future<CodeUpdateResult> continueCode(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload =
        ContinueCodingRequestPayload(input: input, additionalInstructions: _addIns, images: parts);
    return _executePayload<CodeUpdateResult>(payload, CodeUpdateResult.fromJson);
  }

  @override
  Future<CodeUpdateResult> codeAllInOne(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = CodeAllInOneRequestPayload(input: input, images: parts);
    return _executePayload<CodeUpdateResult>(payload, CodeUpdateResult.fromJson);
  }

  @override
  Future<CodeUpdateResult> codeAllInOneGame(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload =
        CodeAllInOneGameRequestPayload(input: input, additionalInstructions: _addIns, images: parts);
    return _executePayload<CodeUpdateResult>(payload, CodeUpdateResult.fromJson);
  }

  @override
  Future<CodeUpdateResult> codeAllInOneWeb(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload =
        CodeAllInOneWebRequestPayload(input: input, additionalInstructions: _addIns, images: parts);
    return _executePayload<CodeUpdateResult>(payload, CodeUpdateResult.fromJson);
  }

  String _mergeSummaryInput({required String newPrompt, String? existingSummary}) {
    if ((existingSummary ?? '').trim().isEmpty) return newPrompt.trim();
    return 'Existing summary (context, may be outdated):\n$existingSummary\n\nNew user prompt to integrate and improve upon:\n$newPrompt';
  }

  @override
  Future<CodeEvaluationResult> evaluateCode(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload =
        EvaluateCurrentStateRequestPayload(input: input, additionalInstructions: _addIns, images: parts);
    return _executePayload<CodeEvaluationResult>(payload, CodeEvaluationResult.fromJson);
  }

  @override
  Future<CodePlanResult> planImplementation(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload =
        CreateImplementationPlanRequestPayload(input: input, additionalInstructions: _addIns, images: parts);
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
  }

  @override
  Future<CodePlanResult> reviewImplementation(
      {required String input, required String acceptanceCriteria, List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = ReviewImplementationRequestPayload(
        input: input, additionalInstructions: _addIns, acceptanceCriteria: acceptanceCriteria, images: parts);
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
  }

  @override
  Future<CodeUpdateResult> generateIntegrationTests(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = GenerateIntegrationTestsRequestPayload(
        input: input, additionalInstructions: _addIns, images: parts);
    return _executePayload<CodeUpdateResult>(payload, CodeUpdateResult.fromJson);
  }

  @override
  Future<CodePlanResult> analyzeTestRun(
      {required String testLogs, required List<ContextImage> screenshots}) async {
    final parts = await _loadContextImagesAsOpenAiParts(screenshots);
    final payload = AnalyzeTestRunRequestPayload(
        input: testLogs, additionalInstructions: _addIns, images: parts);
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
  }

  @override
  Future<ImageResult> createImage(String input,
      {int n = 1,
      String background = 'auto',
      List<ContextImage>? contextImages,
      ImageGenerationAspectRatio aspectRatio = ImageGenerationAspectRatio.square}) async {
    final parts = await contextImagesToPathList(contextImages);

    // If context images are present, use the EditImageRequestPayload flow.
    if (parts.isNotEmpty) {
      final resp = await _generateEditedImage(
        apiKey: apiKey,
        imagePaths: parts,
        prompt: input,
        aspectRatio: aspectRatio,
      );
      return _parseImageResponse(resp);
    } else {
      final payload =
          ImageRequestPayload(prompt: input, background: background, n: n, aspectRatio: aspectRatio);
      final resp = await _post(payload);
      return _parseImageResponse(resp);
    }
  }

  Future<Map<String, dynamic>> _generateEditedImage({
    required String apiKey,
    required List<String> imagePaths,
    required String prompt,
    required ImageGenerationAspectRatio aspectRatio,
  }) async {
    final uri = Uri.parse('https://api.openai.com/v1/images/edits');

    // 1. Create a MultipartRequest
    var request = http.MultipartRequest('POST', uri);

    // 2. Add Headers
    // CRITICAL: Do NOT set 'Content-Type': 'multipart/form-data' manually.
    // The request object handles the boundary automatically.
    request.headers['Authorization'] = 'Bearer $apiKey';

    final aspectRatioString = aspectRatioToString(aspectRatio);

    // 3. Add Fields (Text data)
    request.fields['prompt'] = prompt;
    request.fields['n'] = '1';
    request.fields['size'] = aspectRatioString;
    request.fields['model'] = 'gpt-image-1.5'; // edits currently defaults to DALL-E 2

    // 4. Add Files
    // The 'image' file is required. Must be a valid PNG.
    for (int i = 0; i < imagePaths.length; i++) {
      final imagePath = imagePaths[i];
      var imageFile = await http.MultipartFile.fromPath(
        'image[]',
        imagePath,
        filename: 'image_name_$i',
        contentType: MediaType('image', imagePath.contains('png') ? 'png' : 'jpeg'),
      );
      request.files.add(imageFile);
    }

    try {
      // 5. Send the request
      var streamResponse = await request.send();

      // 6. Read the response
      var response = await http.Response.fromStream(streamResponse);

      if (response.statusCode == 200) {
        try {
          return jsonDecode(response.body) as Map<String, dynamic>;
        } catch (_) {
          throw UnexpectedResponseException(response.statusCode, 'Invalid JSON response');
        }
      } else {
        print('Error: ${response.statusCode}');
        print('Body: ${response.body}');
        throw UnexpectedResponseException(response.statusCode, 'Invalid JSON response');
      }
    } catch (e) {
      print('Exception during request: $e');
      throw UnexpectedResponseException(400, 'request failed: $e');
    }
  }

  ImageResult _parseImageResponse(Map<String, dynamic> resp) {
    final data = resp['data'];
    if (data is! List) {
      throw UnexpectedResponseException(200, 'Image response missing data array');
    }
    final List<String> b64s = [];
    for (final item in data) {
      if (item is Map && item['b64_json'] is String) b64s.add(item['b64_json'] as String);
    }
    if (b64s.isEmpty) throw UnexpectedResponseException(200, 'No b64_json images found in response');
    return ImageResult.fromBase64List(b64s);
  }

  @override
  Future<ImageRatingResult> rateImage(
      {required String imageBase64, required String requirements, List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = RateImageRequestPayload(
        imageBase64: imageBase64, requirements: requirements, additionalContextImages: parts);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return ImageRatingResult.fromJson(jsonOut);
  }

  @override
  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64,
      {double imagePromptStrength = 0.1, List<ContextImage>? contextImages}) {
    throw UnimplementedError();
  }

  @override
  Future<ImageResult> updateImage(
      {required String prompt, required String imagePromptBase64, List<ContextImage>? contextImages}) {
    throw UnimplementedError();
  }

  @override
  Future<ArtworkPromptResult> createArtworkPrompt(
      {required String input,
      required String artworkPresetInstructions,
      List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = CreateBfArtworkPromptRequestPayload(
        input: input, artworkPresetInstructions: artworkPresetInstructions, images: parts);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return ArtworkPromptResult.fromJson(jsonOut);
  }

  @override
  Future<ArtworkDescriptionResult> imagineArtwork(
      {required String input, String? context, List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final merged = _mergeImagineInput(input: input, context: context);
    final payload = ImagineArtworkRequestPayload(input: merged, images: parts);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');

    return ArtworkDescriptionResult.fromJson(jsonOut);
  }

  @override
  Future<SimpleTextResult> genericPrompt(String prompt, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload =
        GenericPromptRequestPayload(input: prompt, additionalInstructions: _addIns, images: parts);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return SimpleTextResult.fromJson(jsonOut);
  }

  String _mergeImagineInput({required String input, String? context}) {
    final i = input.trim();
    final c = (context ?? '').trim();
    if (c.isEmpty) return i;
    return 'User input:\n$i\n\nContext/preset (optional):\n$c';
  }

  Future<T> _executePayload<T>(OpenAiRequestPayload payload, T Function(Map<String, dynamic>) factory) async {
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return factory(jsonOut);
  }

  // ---------- HTTP helpers ----------
  Future<Map<String, dynamic>> _post(BaseRequestPayload payload,
      {String contentType = 'application/json'}) async {
    final payloadAsJsonMap = payload.toJson();
    final uri = payload.endpointUrl.isNotEmpty ? Uri.parse(payload.endpointUrl) : _defaultEndpoint;

    final res = await _http.post(
      uri,
      headers: {'Authorization': 'Bearer $apiKey', 'Content-Type': contentType},
      body: jsonEncode(payloadAsJsonMap),
    );

    if (res.statusCode == 401) throw UnauthorizedException(_safeErrorMessage(res.body));
    if (res.statusCode == 429) throw RateLimitException(_safeErrorMessage(res.body));
    if (res.statusCode == 400) throw BadRequestException(_safeErrorMessage(res.body));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw UnexpectedResponseException(res.statusCode, _safeErrorMessage(res.body));
    }

    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw UnexpectedResponseException(res.statusCode, 'Invalid JSON response');
    }
  }

  Map<String, dynamic>? _extractFirstJson(Map<String, dynamic> resp) {
    final output = resp['output'];
    if (output is! List) return null;
    for (final item in output) {
      final content = (item is Map) ? item['content'] : null;
      if (content is! List) continue;
      for (final part in content) {
        if (part is Map) {
          final jsonPart = part['json'];
          if (jsonPart is Map<String, dynamic>) return jsonPart;
          final text = part['text'];
          if (text is String) {
            final t = text.trim();
            if (t.startsWith('{') && t.endsWith('}')) {
              try {
                return jsonDecode(t) as Map<String, dynamic>;
              } catch (_) {}
            }
          }
        }
      }
    }
    return null;
  }

  String _safeErrorMessage(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map && j['error'] is Map && j['error']['message'] is String) {
        return j['error']['message'] as String;
      }
    } catch (_) {}
    return body;
  }

  String aspectRatioToString(ImageGenerationAspectRatio aspectRatio) {
    switch (aspectRatio) {
      case ImageGenerationAspectRatio.square:
        return '1024x1024';
      case ImageGenerationAspectRatio.landscape:
        return '1536x1024';
      case ImageGenerationAspectRatio.portrait:
        return '1024x1536';
    }
  }
}


//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart

import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_prompt_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_api_client.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_image_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/bf_artwork_prompt_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/imagine_artwork_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/legacy_ai_requests_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:http/http.dart' as http;

class GeminiDataSource extends AiDataSource {
  GeminiDataSource({required this.apiKey, String model = 'gemini-3-pro-preview'})
      : _client = GeminiApiClient(apiKey: apiKey),
        _model = model;

  final String apiKey;
  final GeminiApiClient _client;
  final String _model;

  String get _addIns => ProjectConfigProvider.currentAdditional;

  /// Helper to convert context images into payload parts. Loads base64 from file if not already present.
  Future<List<Map<String, dynamic>>> _buildContextParts(List<ContextImage>? contextImages) async {
    if (contextImages == null || contextImages.isEmpty) return const [];
    final parts = <Map<String, dynamic>>[];

    // Use all context images, capping at a reasonably high number to respect token limits if needed,
    // but following requirements to not count extras towards the original limit.
    // Since we merge lists, we just iterate through all.
    final limit = contextImages.length > 20 ? 20 : contextImages.length;

    for (var i = 0; i < limit; i++) {
      final img = contextImages[i];

      String? b64 = img.base64;

      if (b64 == null) {
        try {
          final file = File(img.path);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
            b64 = base64Encode(bytes);
          } else {
            print('Context image not found at ${img.path}');
            continue;
          }
        } catch (e) {
          print('Error reading context image at ${img.path}: $e');
          continue;
        }
      }

      if (b64 != null) {
        // Text description
        parts.add(
            GeminiRequestPayload.textPart('Context information about the next image: ${img.description}'));
        // Inline image
        parts.add(GeminiRequestPayload.inlineImagePart(base64: b64, mimeType: img.mimeType));
      }
    }
    return parts;
  }

  // ---------- Coding ----------
  @override
  Future<CodeUpdateResult> continueCode(String input, {List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.continueCoding(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: input, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return CodeUpdateResult.fromJson(jsonOut);
  }

  @override
  Future<CodeUpdateResult> askForRefactoring(String prompt, {List<ContextImage>? contextImages}) =>
      continueCode(prompt, contextImages: contextImages);

  @override
  Future<CodeUpdateResult> codeAllInOne(String input, {List<ContextImage>? contextImages}) =>
      continueCode(input, contextImages: contextImages);

  @override
  Future<CodeUpdateResult> codeAllInOneGame(String input, {List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.codeAllInOneGame(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: input, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return CodeUpdateResult.fromJson(jsonOut);
  }

  @override
  Future<CodeUpdateResult> codeAllInOneWeb(String input, {List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.codeAllInOneWeb(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: input, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return CodeUpdateResult.fromJson(jsonOut);
  }

  @override
  Future<CodeResult> codeFunctionality(String prompt, {List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.codeFunctionalityInOneFile(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: prompt, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return CodeResult.fromJson(jsonOut);
  }

  @override
  Future<CodeResult> codeUi(String prompt, {List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.codeUiInOneFile(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: prompt, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return CodeResult.fromJson(jsonOut);
  }

  @override
  Future<CodeEvaluationResult> evaluateCode(String input, {List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.evaluateCurrentState(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: input, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return CodeEvaluationResult.fromJson(jsonOut);
  }

  @override
  Future<CodePlanResult> planImplementation(String input, {List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.createImplementationPlan(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: input, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return CodePlanResult.fromJson(jsonOut);
  }

  @override
  Future<CodePlanResult> reviewImplementation(
      {required String input, required String acceptanceCriteria, List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.reviewImplementation(_addIns, acceptanceCriteria);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: input, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return CodePlanResult.fromJson(jsonOut);
  }

  // --- NEW QA IMPLEMENTATIONS ---

  @override
  Future<CodeUpdateResult> generateIntegrationTests(String input, {List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.generateIntegrationTests(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: input, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return CodeUpdateResult.fromJson(jsonOut);
  }

  @override
  Future<CodePlanResult> analyzeTestRun(
      {required String testLogs, required List<ContextImage> screenshots}) async {
    final (instr, props) = GeminiPayloads.analyzeTestRun(_addIns);
    final extraParts = await _buildContextParts(screenshots);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: testLogs, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return CodePlanResult.fromJson(jsonOut);
  }

  // ---------- Product ideation ----------
  @override
  Future<Rating> rateInput(String prompt, {List<ContextImage>? contextImages}) async {
    // Build schema inline (mirrors RateInputRequestPayload)
    final instr =
        'You are a precise advisor. Rate clarity/readiness of the project description and provide concise feedback and questions. Keep outputs actionable and within limits.';
    final props = <JsonPropery>[
      NumberPropery('score', minimum: 0.0, maximum: 10.0),
      StringPropery('reasoning', maxLength: 1250),
      ArrayPropery('feedback', itemsType: JsonPropertyType.string, maxItems: 5),
      ArrayPropery('questions', itemsType: JsonPropertyType.string, maxItems: 3),
    ];
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: prompt, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return Rating.fromJson(jsonOut);
  }

  @override
  Future<Summary> createSummary(
      {required String newPrompt, String? existingSummary, List<ContextImage>? contextImages}) async {
    final openAiCompat = CreateSummaryRequestPayload(
        input: _mergeSummaryInput(newPrompt: newPrompt, existingSummary: existingSummary));
    final props = openAiCompat.properties; // array/object schema already prepared
    final instr = openAiCompat.instructions;
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: openAiCompat.input, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return Summary.fromJson(jsonOut);
  }

  String _mergeSummaryInput({required String newPrompt, String? existingSummary}) {
    if ((existingSummary ?? '').trim().isEmpty) return newPrompt.trim();
    return 'Existing summary (context, may be outdated):\n$existingSummary\n\nNew user prompt to integrate and improve upon:\n$newPrompt';
  }

  @override
  Future<List<String>> searchForInspiration(String description, {List<ContextImage>? contextImages}) async {
    // Simple structured list output
    final instr =
        'Act as a creative product researcher. List inspiring, diverse app/product examples or patterns. Keep each item specific and concise.';
    final props = <JsonPropery>[
      ArrayPropery('ideas', itemsType: JsonPropertyType.string, maxItems: 10, itemsMaxLength: 300),
    ];
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: description, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    final list =
        (jsonOut['ideas'] as List?)?.map((e) => e.toString()).toList(growable: false) ?? const <String>[];
    return list;
  }

  // ---------- Artwork pipeline helpers ----------
  @override
  Future<ArtworkDescriptionResult> imagineArtwork(
      {required String input, String? context, List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.imagineArtwork();
    final merged = _mergeImagineInput(input: input, context: context);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: merged, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return ArtworkDescriptionResult.fromJson(jsonOut);
  }

  @override
  Future<ArtworkPromptResult> createArtworkPrompt(
      {required String input,
      required String artworkPresetInstructions,
      List<ContextImage>? contextImages}) async {
    // Reuse OpenAI wording for high-quality prompt structure
    final openAiCompat = CreateBfArtworkPromptRequestPayload(
        input: input, artworkPresetInstructions: artworkPresetInstructions);
    final instr = openAiCompat.instructions;
    final props = openAiCompat.properties;
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr,
        inputText: input + '\n\nPreset/Context:\n$artworkPresetInstructions',
        properties: props,
        extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return ArtworkPromptResult.fromJson(jsonOut);
  }

  String _mergeImagineInput({required String input, String? context}) {
    final i = input.trim();
    final c = (context ?? '').trim();
    if (c.isEmpty) return i;
    return 'User input:\n$i\n\nContext/preset (optional):\n$c';
  }

  // ---------- Images ----------
  @override
  Future<ImageRatingResult> rateImage(
      {required String imageBase64, required String requirements, List<ContextImage>? contextImages}) async {
    // rateImage is specific, context images might conflict or be useful. Adding them if provided.
    final payload = GeminiImagePayloads.rateImage(base64: imageBase64, requirements: requirements);
    final contextParts = await _buildContextParts(contextImages);
    if (contextParts.isNotEmpty) {
      // Prepend context parts to payload.extraParts
      payload.extraParts.insertAll(0, contextParts);
    }
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return ImageRatingResult.fromJson(jsonOut);
  }

  @override
  Future<ImageResult> createImage(
    String input, {
    int n = 3,
    String background = 'auto',
    List<ContextImage>? contextImages,
    ImageGenerationAspectRatio aspectRatio = ImageGenerationAspectRatio.square,
  }) async {
    final extraParts = await _buildContextParts(contextImages);

    final List<Map<String, dynamic>> contentParts = [
      ...extraParts,
      {'text': input}
    ];

    // 2. Construct the payload for the generateContent endpoint
    final payload = {
      'contents': [
        {'parts': contentParts}
      ],
      'generationConfig': {
        'candidateCount': 1,
        'imageConfig': {'aspectRatio': aspectRatioToString(aspectRatio), 'imageSize': '2K'}
      }
    };

    // 3. Call the API (reusing your existing generateContent helper)
    // Note: Ensure your helper points to 'gemini-3-pro-image-preview' or 'gemini-2.5-flash-image'
    final resp = await _client.generateContent(
      model: 'gemini-3-pro-image-preview',
      payload: payload,
    );

    // 4. Parse the new response structure
    // Expected: { "candidates": [ { "content": { "parts": [ { "inlineData": { "data": "..." } } ] } } ] }
    final candidates = resp['candidates'];

    // Basic error handling if the key is missing (e.g., due to safety blocking)
    if (candidates is! List) {
      if (resp['promptFeedback'] != null) {
        // Often happens if the prompt triggers a safety block immediately
        throw UnexpectedResponseException(400, 'Image generation blocked: ${resp['promptFeedback']}');
      }
      throw UnexpectedResponseException(200, 'Image response missing candidates array');
    }

    final List<String> b64s = [];

    for (final candidate in candidates) {
      if (candidate is Map<String, dynamic>) {
        final content = candidate['content'];
        if (content != null && content['parts'] is List) {
          for (final part in content['parts']) {
            // Check for the inlineData wrapper used by Gemini images
            if (part['inlineData'] != null && part['inlineData']['data'] is String) {
              b64s.add(part['inlineData']['data']);
            }
          }
        }
      }
    }

    if (b64s.isEmpty) {
      throw UnexpectedResponseException(200, 'No images found in response');
    }

    return ImageResult.fromBase64List(b64s);
  }

  String aspectRatioToString(ImageGenerationAspectRatio aspectRatio) {
    switch (aspectRatio) {
      case ImageGenerationAspectRatio.square:
        return '1:1';
      case ImageGenerationAspectRatio.landscape:
        return '16:9';
      case ImageGenerationAspectRatio.portrait:
        return '9:16';
    }
  }

  @override
  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64,
      {double imagePromptStrength = 0.1, List<ContextImage>? contextImages}) async {
    // Ignoring contextImages for now as this is a specific image-to-image operation
    return _generateMultimodal(prompt, imagePromptBase64);
  }

  @override
  Future<ImageResult> updateImage(
      {required String prompt, required String imagePromptBase64, List<ContextImage>? contextImages}) async {
    // Ignoring contextImages for now
    return _generateMultimodal(prompt, imagePromptBase64);
  }

  /// Shared helper for multimodal (Text + Image) generation
  Future<ImageResult> _generateMultimodal(String prompt, String base64Image) async {
    // 1. Clean Base64 and detect MIME type
    String cleanBase64 = base64Image;
    String mimeType = 'image/jpeg'; // Default

    if (base64Image.contains(',') && base64Image.contains(';base64')) {
      // Handle "data:image/png;base64,AAAA..." format
      final parts = base64Image.split(',');
      cleanBase64 = parts.last;

      // Extract mime, e.g., "data:image/png;base64" -> "image/png"
      final header = parts.first;
      if (header.contains(':') && header.contains(';')) {
        mimeType = header.split(':')[1].split(';')[0];
      }
    }

    // 2. Construct Payload
    // Note: 'imagePromptStrength' is not supported by Gemini API yet
    // and is omitted from the payload.
    final payload = {
      'contents': [
        {
          'parts': [
            {'text': prompt},
            {
              'inlineData': {'mimeType': mimeType, 'data': cleanBase64}
            }
          ]
        }
      ],
      'generationConfig': {
        'candidateCount': 1,
      }
    };

    // 3. Call API
    final resp = await _client.generateContent(
      model: 'gemini-3-pro-image-preview', // or 'gemini-2.5-flash-image'
      payload: payload,
    );

    // 4. Parse Response (Identical logic to createImage)
    final candidates = resp['candidates'];

    if (candidates is! List) {
      if (resp['promptFeedback'] != null) {
        throw UnexpectedResponseException(400, 'Image generation blocked: ${resp['promptFeedback']}');
      }
      throw UnexpectedResponseException(200, 'Image response missing candidates array');
    }

    final List<String> b64s = [];
    for (final candidate in candidates) {
      if (candidate is Map<String, dynamic>) {
        final content = candidate['content'];
        if (content != null && content['parts'] is List) {
          for (final part in content['parts']) {
            // Check for inlineData
            if (part['inlineData'] != null && part['inlineData']['data'] is String) {
              b64s.add(part['inlineData']['data']);
            }
          }
        }
      }
    }

    if (b64s.isEmpty) {
      throw UnexpectedResponseException(200, 'No images found in response');
    }

    return ImageResult.fromBase64List(b64s);
  }

  @override
  Future<SimpleTextResult> genericPrompt(String prompt, {List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.genericPrompt(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
        instructions: instr, inputText: prompt, properties: props, extraParts: extraParts);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return SimpleTextResult.fromJson(jsonOut);
  }
}


//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_prompt_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_api_client.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';
import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';

class BlackForestDatasourceImpl extends AiDataSource {
  @override
  Future<CodeUpdateResult> askForRefactoring(String prompt, {List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<CodeUpdateResult> codeAllInOne(String input, {List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<CodeUpdateResult> codeAllInOneGame(String input, {List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<CodeResult> codeFunctionality(String prompt, {List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<CodeResult> codeUi(String prompt, {List<ContextImage>? contextImages}) => throw UnimplementedError();

  @override
  Future<CodeUpdateResult> continueCode(String input, {List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<ImageResult> createImage(String input,
      {int n = 1,
      String background = '',
      ImageGenerationAspectRatio aspectRatio = ImageGenerationAspectRatio.square,
      List<ContextImage>? contextImages}) async {
    final usedApiKey = kBlackForestAiApiKey;
    if (usedApiKey.isEmpty) {
      throw UnauthorizedException(
          'Black Forest AI API key is missing. Please provide kBlackForestAiApiKey.');
    }

    final client = BlackForestApiClient(apiKey: usedApiKey);
    final result = await client.generateFluxImage(prompt: input);
    return result;
  }

  @override
  Future<Summary> createSummary(
          {required String newPrompt, String? existingSummary, List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<CodeEvaluationResult> evaluateCode(String input, {List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<ImageRatingResult> rateImage(
          {required String imageBase64, required String requirements, List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<Rating> rateInput(String prompt, {List<ContextImage>? contextImages}) => throw UnimplementedError();

  @override
  Future<List<String>> searchForInspiration(String description, {List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64,
      {double imagePromptStrength = 0.1, List<ContextImage>? contextImages}) async {
    final usedApiKey = kBlackForestAiApiKey;
    if (usedApiKey.isEmpty) {
      throw UnauthorizedException(
          'Black Forest AI API key is missing. Please provide kBlackForestAiApiKey.');
    }

    final client = BlackForestApiClient(apiKey: usedApiKey);
    final result = await client.generateFluxImage(
      prompt: prompt,
      imagePromptBase64: imagePromptBase64,
      imagePromptStrength: imagePromptStrength,
    );
    return result;
  }

  @override
  Future<ImageResult> updateImage(
      {required String prompt, required String imagePromptBase64, List<ContextImage>? contextImages}) async {
    final usedApiKey = kBlackForestAiApiKey;
    if (usedApiKey.isEmpty) {
      throw UnauthorizedException(
          'Black Forest AI API key is missing. Please provide kBlackForestAiApiKey.');
    }

    final client = BlackForestApiClient(apiKey: usedApiKey);
    final result = await client.generateFluxImage(
      prompt: prompt,
      imagePromptBase64: imagePromptBase64,
      updateImage: true,
    );
    return result;
  }

  @override
  Future<CodeUpdateResult> codeAllInOneWeb(String input, {List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<CodePlanResult> planImplementation(String input, {List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<CodePlanResult> reviewImplementation(
          {required String input, required String acceptanceCriteria, List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<ArtworkPromptResult> createArtworkPrompt(
          {required String input,
          required String artworkPresetInstructions,
          List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<ArtworkDescriptionResult> imagineArtwork(
          {required String input, String? context, List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<SimpleTextResult> genericPrompt(String prompt, {List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<CodePlanResult> analyzeTestRun(
      {required String testLogs, required List<ContextImage> screenshots}) {
    throw UnimplementedError();
  }

  @override
  Future<CodeUpdateResult> generateIntegrationTests(String input, {List<ContextImage>? contextImages}) {
    throw UnimplementedError();
  }
}


//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/utils/workflow_orchestrator.dart

import 'dart:async';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/test_runner_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/global_job_starter.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/visual_review_dialog.dart';
import 'package:flutter/material.dart';
import 'project_config.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_summary_service.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';

/// Orchestrates automatic cycles: apply tasks -> update -> review -> (optional) QA loop.
class WorkflowOrchestrator {
  final AiCodeJobManager manager;
  final AiDataSource aiDataSource;

  WorkflowOrchestrator({required this.manager, required this.aiDataSource});

  Future<void> runAutoPlanCycle({
    required GenerationJob planJob,
    int maxIterations = 3,
    List<ContextImage>? globalContextImages,
    Future<List<ContextImage>?> Function(List<ContextImage>)? onVisualReview,
    bool Function()? isVisualReviewEnabled,
    bool enableQa = false,
  }) async {
    // Validate initial plan result
    if (planJob.result is! CodePlanResult) return;
    final root = planJob.basePathSnapshot;
    final groupId = planJob.id;

    Set<String> lastTaskSet = <String>{};

    // Review context accumulates changes across iterations if the user modifies it during visual review.
    List<ContextImage> reviewContext = List.from(globalContextImages ?? []);

    int iteration = 1;
    int performedIterations = 0; // count completed apply->update->review cycles

    // Track failure to decide on final git merge
    bool cycleFailed = false;

    try {
      while (iteration <= maxIterations) {
        // RE-FETCH plan job to get latest Acceptance Criteria/Tasks if edited by user
        final currentPlanJob = manager.jobs.firstWhere(
          (j) => j.id == planJob.id,
          orElse: () => planJob,
        );
        if (currentPlanJob.result is! CodePlanResult) {
          print('Orchestration aborted: Plan job result is no longer valid.');
          break;
        }

        final planResult = currentPlanJob.result as CodePlanResult;
        List<String> currentTasks = List<String>.from(planResult.tasks);
        List<String> currentFiles = List<String>.from(planResult.fileNameToAddTheTaskTo);
        final String acceptanceCriteria = planResult.acceptanceCriteria.join('\n');

        if (currentTasks.isEmpty) break; // nothing to do

        // Apply tasks
        final applyJob = await _startWithRetries(
          type: JobType.taskApply,
          prompt: 'Apply ${currentTasks.length} tasks as //TODO comments to the project.',
          generator: (_) async {
            final report =
                await TaskApplicator.apply(tasks: currentTasks, fileNames: currentFiles, rootPath: root);
            return SimpleTextResult(
                fileName: 'applied_tasks_iteration_$iteration.md', content: report.toMarkdown());
          },
          root: root,
          titleSuffix: 'apply • iter $iteration',
          parentId: planJob.id,
          groupId: groupId,
          iteration: iteration,
        );
        if (applyJob == null || applyJob.status != JobStatus.success) {
          cycleFailed = true;
          break;
        }

        // Build project snapshot
        final snapshot = await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: root);

        // Append asset list snapshot
        final assetSnapshot = await ProjectSnapshotBuilder.buildAssetListSnapshot(rootPath: root);
        final fullPrompt = assetSnapshot.isNotEmpty ? '$snapshot\n\n$assetSnapshot' : snapshot;

        final updateJob = await _startWithRetries(
          type: JobType.update,
          prompt: fullPrompt,
          generator: (p) => aiDataSource.continueCode(p, contextImages: reviewContext),
          root: root,
          titleSuffix: 'update • iter $iteration',
          parentId: planJob.id,
          groupId: groupId,
          iteration: iteration,
        );
        if (updateJob == null || updateJob.status != JobStatus.success) {
          cycleFailed = true;
          break;
        }

        // --- Inspect for requested images ---
        if (updateJob.result is CodeUpdateResult) {
          final res = updateJob.result as CodeUpdateResult;
          if (res.imageAssetNames.isNotEmpty) {
            final generatedImagePaths = await _handleImageGenerations(
              result: res,
              root: root,
              iteration: iteration,
              planJobId: planJob.id,
              groupId: groupId,
            );

            for (final path in generatedImagePaths) {
              final fileName = path.split('/').last;
              if (!reviewContext.any((img) => img.path == path)) {
                reviewContext.add(ContextImage(
                  id: DateTime.now().microsecondsSinceEpoch.toString(),
                  path: path,
                  description: 'Generated asset: $fileName',
                ));
              }
            }
          }
        }
        // -------------------------------------

        // Visual Review
        if (onVisualReview != null && (isVisualReviewEnabled?.call() ?? true)) {
          final completer = Completer<List<ContextImage>?>();

          final visualReviewJob = manager.startJob(
            type: JobType.visualReview,
            prompt: 'Manual Visual Review required.',
            generator: (_) async {
              final res = await completer.future;
              if (res != null) {
                reviewContext = res;
              }
              return SimpleTextResult(
                  fileName: 'visual_review_log.md', content: 'Visual review completed by user.');
            },
            basePathSnapshot: root,
            titleSuffix: 'waiting for user',
            parentId: planJob.id,
            groupId: groupId,
            iteration: iteration,
          );

          visualReviewJob.status = JobStatus.waiting;
          manager.notifyListeners();

          GlobalJobStarter.instance.registerPendingUI(visualReviewJob.id, (context) async {
            try {
              final modifiedImages = await VisualReviewDialog.show(context, initialImages: reviewContext);
              completer.complete(modifiedImages);
            } catch (e) {
              completer.completeError(e);
            }
          });

          await _waitForCompletion(visualReviewJob);
          if (visualReviewJob.status != JobStatus.success) {
            cycleFailed = true;
            break;
          }
        }

        // Review
        final snapshotAfter =
            await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: root);
        final freshPlanJob = manager.jobs.firstWhere((j) => j.id == planJob.id, orElse: () => planJob);
        final freshResult = freshPlanJob.result as CodePlanResult;
        final freshCriteria = freshResult.acceptanceCriteria.join('\n');

        final assetsSnapshotReview = await ProjectSnapshotBuilder.buildAssetListSnapshot(
            rootPath: root,
            header: 'List of existing assets, to check if a referenced image from the code is missing:');
        final promptReview =
            assetsSnapshotReview.isNotEmpty ? '$snapshotAfter\n\n$assetsSnapshotReview' : snapshotAfter;

        final reviewJob = await _startWithRetries(
          type: JobType.review,
          prompt: 'Review project vs acceptance criteria',
          generator: (_) => aiDataSource.reviewImplementation(
            input: promptReview,
            acceptanceCriteria: freshCriteria,
            contextImages: reviewContext,
          ),
          root: root,
          titleSuffix: 'review • iter $iteration',
          parentId: planJob.id,
          groupId: groupId,
          iteration: iteration,
        );
        if (reviewJob == null || reviewJob.status != JobStatus.success) {
          cycleFailed = true;
          break;
        }

        performedIterations += 1;

        if (reviewJob.result is CodePlanResult) {
          final r = reviewJob.result as CodePlanResult;
          final nextTasks = List<String>.from(r.tasks);
          final nextFiles = List<String>.from(r.fileNameToAddTheTaskTo);

          final nextSet = nextTasks.toSet();
          if (nextSet.isEmpty) {
            // Standard loop done! Now check for QA cycle.
            if (enableQa) {
              final qaTasks = await _runQACycle(
                root: root,
                planJobId: planJob.id,
                groupId: groupId,
                iteration: iteration,
              );
              if (qaTasks.isNotEmpty) {
                // QA found issues -> Add them as new tasks and continue loop
                final qaPlanResult = CodePlanResult(
                  result: r.result,
                  fileNameToAddTheTaskTo: List.filled(qaTasks.length, 'QA_Fix'), // Placeholder names
                  tasks: qaTasks,
                  acceptanceCriteria: freshResult.acceptanceCriteria,
                  commitMessage: null,
                );
                manager.updateJobResult(planJob.id, qaPlanResult);
                
                // Don't break, continue to next iteration with QA tasks
                iteration += 1;
                if (iteration > maxIterations) break;
                continue;
              }
            }
            break; // done (no QA issues or QA disabled)
          }

          if (nextSet.length == lastTaskSet.length && nextSet.containsAll(lastTaskSet)) {
            break;
          }

          final updatedPlanResult = CodePlanResult(
            result: (currentPlanJob.result as CodePlanResult).result,
            fileNameToAddTheTaskTo: nextFiles,
            tasks: nextTasks,
            acceptanceCriteria: (currentPlanJob.result as CodePlanResult).acceptanceCriteria,
            commitMessage: null,
          );

          manager.updateJobResult(planJob.id, updatedPlanResult);

          lastTaskSet = nextSet;
        } else {
          break;
        }

        iteration += 1;
        if (iteration > maxIterations) break;
      }
    } finally {
      await _runFlutterPubGet(root);
    }

    final integrationBranch = GitWorkflowContext.instance.getIntegrationBranchForRoot(root);
    final workingBranch = GitWorkflowContext.instance.getWorkingBranchForRoot(root);

    if (!cycleFailed && integrationBranch != null && workingBranch != null) {
      final git = const GitClient();
      try {
        final co = await git.run(['checkout', integrationBranch], workingDirectory: root);
        if (co.isSuccess) {
          final merge = await git.run([
            'merge',
            '--no-ff',
            '-m',
            'Merge branch \'$workingBranch\' into $integrationBranch',
            workingBranch
          ], workingDirectory: root);
          if (merge.isSuccess) {
            await git.run(['branch', '-d', workingBranch], workingDirectory: root);
            GitWorkflowContext.instance.setBranchForRoot(root, integrationBranch);
          } else {
            await git.run(['merge', '--abort'], workingDirectory: root);
            await git.run(['checkout', workingBranch], workingDirectory: root);
          }
        }
      } catch (e) {
        print('Auto-merge failed: $e');
      }
    }

    final baseBranch = GitWorkflowContext.instance.getBaseBranchForRoot(root);
    final baseCommit = GitWorkflowContext.instance.getBaseCommitForRoot(root);
    final git = const GitClient();

    manager.startJob(
      type: JobType.gitSummary,
      prompt: 'Git summary',
      generator: (_) => GitSummaryService.build(
        projectRoot: root,
        git: git,
        baseBranch: baseBranch,
        baseCommit: baseCommit,
        iteration: performedIterations,
      ),
      basePathSnapshot: root,
      titleSuffix: 'summary • iter $performedIterations',
      parentId: planJob.id,
      groupId: planJob.id,
      iteration: performedIterations == 0 ? null : performedIterations,
    );
  }

  /// Runs the QA sequence: Generate Tests -> Run Tests -> Analyze -> Return Fix Tasks.
  Future<List<String>> _runQACycle({
    required String root,
    required String planJobId,
    required String groupId,
    required int iteration,
  }) async {
    // 1. Generate Tests
    final snapshot = await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: root);
    final genJob = await _startWithRetries(
      type: JobType.testGeneration,
      prompt: 'Generate integration tests for project snapshot.',
      generator: (p) => aiDataSource.generateIntegrationTests(snapshot),
      root: root,
      titleSuffix: 'qa-gen',
      parentId: planJobId,
      groupId: groupId,
      iteration: iteration,
    );
    if (genJob == null || genJob.status != JobStatus.success) return [];

    // 2. Run Tests
    final runJob = await _startWithRetries(
      type: JobType.testExecution,
      prompt: 'Run integration tests',
      generator: (_) async {
        final res = await TestRunnerService.runIntegrationTests(root);
        return res.toPersistable();
      },
      root: root,
      titleSuffix: 'qa-run',
      parentId: planJobId,
      groupId: groupId,
      iteration: iteration,
    );
    if (runJob == null || runJob.status != JobStatus.success) return [];

    // 3. Analyze Results
    // Load screenshots found by runner
    final logsResult = runJob.result as SimpleTextResult;
    // SimpleTextResult content has log + paths. We need to parse or re-use data. 
    // But since the generator above wrapped it, we can just look at what happened on disk.
    // Or re-read logs. 
    // Let's rely on the analysis payload logic which takes logs text + images.
    
    final logContent = logsResult.content;
    final screenshots = <ContextImage>[];

    // Very crude extraction of paths from the SimpleTextResult content if needed, 
    // but TestRunnerService already looked for them. Let's re-scan `test_screenshots` etc. 
    // Actually, `SimpleTextResult` content contains them listed at bottom.
    // But for cleaner logic, let's scan directories again or trust the previous step saved images.
    // The AI analysis payload needs images as base64 parts.
    
    // Re-scan for images created recently? Or just look at standard folders.
    final possibleDirs = [
      '$root/test_screenshots',
      '$root/integration_test/screenshots',
      '$root/build/integration_test/screenshots',
    ];

    for (final p in possibleDirs) {
      final d = Directory(p);
      if (await d.exists()) {
        await for (final entity in d.list(recursive: true)) {
          if (entity is File && (entity.path.endsWith('.png') || entity.path.endsWith('.jpg'))) {
             screenshots.add(ContextImage(
               id: entity.path,
               path: entity.path,
               description: 'Test screenshot',
             ));
          }
        }
      }
    }

    final analysisJob = await _startWithRetries(
      type: JobType.testAnalysis,
      prompt: 'Analyze test run',
      generator: (_) => aiDataSource.analyzeTestRun(
        testLogs: logContent,
        screenshots: screenshots,
      ),
      root: root,
      titleSuffix: 'qa-analysis',
      parentId: planJobId,
      groupId: groupId,
      iteration: iteration,
    );

    if (analysisJob == null || analysisJob.status != JobStatus.success) return [];
    
    if (analysisJob.result is CodePlanResult) {
      final res = analysisJob.result as CodePlanResult;
      return res.tasks;
    }
    
    return [];
  }

  /// Sequential image generation handler with retries
  Future<List<String>> _handleImageGenerations({
    required CodeUpdateResult result,
    required String root,
    required int iteration,
    required String planJobId,
    required String groupId,
  }) async {
    final successfulPaths = <String>[];

    for (int i = 0; i < result.imageAssetNames.length; i++) {
      final assetName = result.imageAssetNames[i];
      if (assetName.trim().isEmpty) continue;

      // Use corresponding prompt or fallback to filename if missing
      final prompt = (i < result.imagePrompts.length) ? result.imagePrompts[i] : assetName;

      // Parse aspect ratio if available
      final ratioStr =
          (i < result.imageAssetAspectRatios.length) ? result.imageAssetAspectRatios[i] : 'square';
      final ratio = _parseAspectRatio(ratioStr);

      int attempt = 0;
      bool success = false;

      while (attempt < 5 && !success) {
        attempt++;

        final job = manager.startJob(
          type: JobType.imageCreate,
          prompt: prompt,
          generator: (p) async {
            // Use preferred image generator as per requirement
            final ds = AiSourceFactory.preferredImageGenerator();
            return ds.createImage(
              p,
              aspectRatio: ratio,
            );
          },
          basePathSnapshot: root,
          titleSuffix: 'asset: $assetName (attempt $attempt)',
          parentId: planJobId,
          groupId: groupId,
          iteration: iteration,
        );

        await _waitForCompletion(job);

        if (job.status == JobStatus.success && job.result is ImageResult) {
          final imgRes = job.result as ImageResult;
          if (imgRes.savedFilePaths != null && imgRes.savedFilePaths!.isNotEmpty) {
            final srcPath = imgRes.savedFilePaths!.first;
            var targetName = assetName.trim();
            if (!targetName.toLowerCase().endsWith('.png')) {
              targetName += '.png';
            }

            final targetDir = Directory('$root/assets/generated_in_flow');
            if (!await targetDir.exists()) {
              await targetDir.create(recursive: true);
            }

            final targetFile = File('${targetDir.path}/$targetName');
            try {
              await File(srcPath).copy(targetFile.path);
              successfulPaths.add(targetFile.path);
              print('Copied generated asset to ${targetFile.path}');
              success = true;
            } catch (e) {
              print('Failed to copy asset $targetName: $e');
            }
          }
        }

        if (!success && attempt < 5) {
          // Retry after delay
          await Future.delayed(const Duration(seconds: 3));
        }
      }

      if (!success) {
        print('Failed to generate asset $assetName after 5 attempts.');
      }
    }

    return successfulPaths;
  }

  ImageGenerationAspectRatio _parseAspectRatio(String input) {
    final lower = input.trim().toLowerCase();
    if (lower.contains('portrait')) return ImageGenerationAspectRatio.portrait;
    if (lower.contains('landscape')) return ImageGenerationAspectRatio.landscape;
    return ImageGenerationAspectRatio.square;
  }

  Future<void> _runFlutterPubGet(String root) async {
    final fvmDir = Directory('$root/.fvm');
    final useFvm = await fvmDir.exists();

    final executable = useFvm ? 'fvm' : 'flutter';
    final args = useFvm ? ['flutter', 'pub', 'get'] : ['pub', 'get'];

    final pubspec = File('$root/pubspec.yaml');
    if (await pubspec.exists()) {
      try {
        print('Running $executable ${args.join(" ")}...');
        await Process.run(
          executable,
          args,
          workingDirectory: root,
          runInShell: true,
        );
      } catch (e) {
        print('Failed to run flutter pub get: $e');
      }
    }
  }

  Future<void> resumeFromJob(GenerationJob lastJob) async {
    // Resume logic for older incomplete flows, kept simple for now
    // In future, could also resume QA steps here.
    if (lastJob.groupId == null) return;
    await ProjectConfigProvider.setCurrentForRoot(lastJob.basePathSnapshot);

    final planJob = manager.jobs.firstWhere(
      (j) => j.id == lastJob.groupId && j.type == JobType.plan && j.result is CodePlanResult,
      orElse: () => manager.jobs.firstWhere(
        (j) => j.id == lastJob.groupId,
        orElse: () => lastJob,
      ),
    );

    if (planJob.result is! CodePlanResult) return;
    final root = planJob.basePathSnapshot;
    final criteria = (planJob.result as CodePlanResult).acceptanceCriteria.join('\n');

    if (lastJob.type == JobType.update) {
      final snapshotAfter = await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: root);
      await _startWithRetries(
        type: JobType.review,
        prompt: 'Review project vs acceptance criteria',
        generator: (_) =>
            aiDataSource.reviewImplementation(input: snapshotAfter, acceptanceCriteria: criteria),
        root: root,
        titleSuffix: 'review (resume)',
        parentId: planJob.id,
        groupId: planJob.id,
        iteration: (lastJob.iteration ?? 0) + 1,
      );
      return;
    }
  }

  Future<GenerationJob?> _startWithRetries({
    required JobType type,
    required String prompt,
    required Future<PersistableResult> Function(String) generator,
    required String root,
    required String titleSuffix,
    required String parentId,
    required String groupId,
    required int iteration,
    int maxAttempts = 3,
  }) async {
    int attempt = 0;
    while (attempt < maxAttempts) {
      attempt += 1;
      await ProjectConfigProvider.setCurrentForRoot(root);

      final job = manager.startJob(
        type: type,
        prompt: prompt,
        generator: generator,
        basePathSnapshot: root,
        titleSuffix: titleSuffix,
        parentId: parentId,
        groupId: groupId,
        iteration: iteration,
      );
      await _waitForCompletion(job);
      if (job.status == JobStatus.success) return job;
      await Future.delayed(const Duration(milliseconds: 600));
    }
    return null;
  }

  Future<void> _waitForCompletion(GenerationJob job) async {
    while (true) {
      if (job.status == JobStatus.success ||
          job.status == JobStatus.error ||
          job.status == JobStatus.cancelled) {
        return;
      }
      await Future.delayed(const Duration(milliseconds: 250));
    }
  }
}

//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/code_assistant_page.dart

import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/code_file_import_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/visual_review_dialog.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/marker_comment_cleaner.dart';
import 'package:ai_project_shaper/modules/editor_browser/presentation/widgets/editor_file_picker_button.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';
import 'package:ai_project_shaper/modules/git/ui/git_tool_page.dart';
import 'package:ai_project_shaper/random_widgets/module_modal_button/modal_presentation.dart';
import 'package:flutter/material.dart';

import 'widgets/growing_multiline_field.dart';
import 'widgets/job_list.dart';
import 'utils/job_manager.dart';
import 'utils/job_models.dart';
import 'widgets/artwork_context_button.dart';
import 'data/artwork_presets.dart';
import 'models/image_context_settings.dart';
import 'utils/prompt_builder.dart';
import 'utils/global_job_starter.dart';
import 'widgets/image_mask_editor_page.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/random_widgets/project_modal_button/project_picker_model_button.dart';
import 'widgets/job_result_viewer.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'utils/image_batch_input_parser.dart';
import 'ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'widgets/assets_image_viewer_page.dart';
import 'utils/project_config.dart';
import 'ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/context_images_selector.dart';

class AiCodeAssistantPage extends StatefulWidget {
  const AiCodeAssistantPage({
    super.key,
    this.onGenerateUi = _uiGenerator,
    this.onGenerateFunctionality = _functionalityGenerator,
    this.onGenerateRefactoring = _refactoringGenerator,
    this.onGenerateUpdatedCode = _updateCodeGenerator,
    this.onGenerateAllInOne = _allInOneCodeGenerator,
    this.onGenerateAllInOneGame = _allInOneGameCodeGenerator,
    this.onGenerateAllInOneWeb = _allInOneWebCodeGenerator,
    this.onGenerateCodeEvaluation = _codeEvaluationGenerator,
    this.onCreateImage = _createImageGenerator,
    this.onRateImage = _rateImageGenerator,
    this.onGenerateGeneric = _genericGenerator,
  });

  final Future<CodeResult> Function(String prompt, List<ContextImage>? contextImages) onGenerateUi;
  final Future<CodeResult> Function(String prompt, List<ContextImage>? contextImages) onGenerateFunctionality;
  final Future<CodeUpdateResult> Function(String prompt, List<ContextImage>? contextImages)
      onGenerateRefactoring;
  final Future<CodeUpdateResult> Function(String prompt, List<ContextImage>? contextImages)
      onGenerateUpdatedCode;
  final Future<CodeUpdateResult> Function(String prompt, List<ContextImage>? contextImages)
      onGenerateAllInOne;
  final Future<CodeUpdateResult> Function(String prompt, List<ContextImage>? contextImages)
      onGenerateAllInOneGame;
  final Future<CodeUpdateResult> Function(String prompt, List<ContextImage>? contextImages)
      onGenerateAllInOneWeb;
  final Future<CodeEvaluationResult> Function(String prompt, List<ContextImage>? contextImages)
      onGenerateCodeEvaluation;

  final Future<ImageResult> Function(String prompt, List<ContextImage>? contextImages) onCreateImage;
  final Future<ImageRatingResult> Function(
      String imageBase64, String requirements, List<ContextImage>? contextImages) onRateImage;
  final Future<SimpleTextResult> Function(String prompt, List<ContextImage>? contextImages) onGenerateGeneric;

  static Future<CodeResult> _uiGenerator(String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.codeUi(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeResult> _functionalityGenerator(String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.codeFunctionality(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeUpdateResult> _refactoringGenerator(
      String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.askForRefactoring(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeUpdateResult> _updateCodeGenerator(
      String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.continueCode(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeUpdateResult> _allInOneCodeGenerator(
      String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.codeAllInOne(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeUpdateResult> _allInOneGameCodeGenerator(
      String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.codeAllInOneGame(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeUpdateResult> _allInOneWebCodeGenerator(
      String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.codeAllInOneWeb(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeEvaluationResult> _codeEvaluationGenerator(
      String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.evaluateCode(prompt, contextImages: contextImages);
    return result;
  }

  static Future<ImageResult> _createImageGenerator(String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferredImageGenerator();
    try {
      return await ds.createImage(prompt, contextImages: contextImages);
    } catch (e) {
      print('Preferred provider image gen failed: $e. Falling back to Black Forest.');
      final bfDs = BlackForestDatasourceImpl();
      return await bfDs.createImage(prompt, contextImages: contextImages);
    }
  }

  static Future<ImageRatingResult> _rateImageGenerator(
      String imageBase64, String requirements, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.rateImage(
        imageBase64: imageBase64, requirements: requirements, contextImages: contextImages);
    return result;
  }

  static Future<SimpleTextResult> _genericGenerator(String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.genericPrompt(prompt, contextImages: contextImages);
    return result;
  }

  @override
  State<AiCodeAssistantPage> createState() => _AiCodeAssistantPageState();
}

enum _CleanChoice { todo, question, plan, all }

class _AiCodeAssistantPageState extends State<AiCodeAssistantPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  late final AiCodeJobManager _jobManager;
  ImageContextSettings _selectedArtworkContext = kArtworkPresets.first;

  bool _cleanupBusy = false;
  bool _alwaysAutoRun = true;
  bool _visualReviewEnabled = true;
  bool _qaLoopEnabled = false; // New checkbox
  bool _grantProjectAccess = false;

  int _imagesPerScene = 3;
  int _numberOfScenes = 20;

  List<ContextImage> _contextImages = [];

  @override
  void initState() {
    super.initState();
    _jobManager = AiCodeJobManager();
    GlobalJobStarter.instance.attach(_jobManager);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _jobManager.dispose();
    GlobalJobStarter.instance.detach(_jobManager);
    super.dispose();
  }

  void _addContextImages(List<String> paths) async {
    for (var p in paths) {
      if (_contextImages.length >= 10) break;
      try {
        final file = File(p);
        if (await file.exists()) {
          final id = DateTime.now().microsecondsSinceEpoch.toString();
          String mime = 'image/png';
          final lower = p.toLowerCase();
          if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) mime = 'image/jpeg';
          if (lower.endsWith('.webp')) mime = 'image/webp';

          setState(() {
            _contextImages.add(ContextImage(
              id: id,
              path: p,
              base64: null,
              mimeType: mime,
            ));
          });
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to check image $p: $e')));
        }
      }
    }
  }

  void _removeContextImage(int index) {
    setState(() {
      _contextImages.removeAt(index);
    });
  }

  void _clearContextImages() {
    setState(() {
      _contextImages.clear();
    });
  }

  GenerationJob _startJob(
    JobType type,
    String prompt, {
    Future<PersistableResult> Function(String)? overrideGenerator,
    String? titleSuffix,
  }) {
    final currentContext = List<ContextImage>.from(_contextImages);

    if (prompt.trim().isEmpty && type != JobType.update && type != JobType.evaluate && type != JobType.plan) {
      return _jobManager.startJob(
        type: type,
        prompt: prompt,
        generator: (_) async => SimpleTextResult(fileName: 'noop.md', content: ''),
        basePathSnapshot: currentGlobalEditorRootPath,
      );
    }

    final basePath = currentGlobalEditorRootPath;

    // ignore: unawaited_futures
    ProjectConfigProvider.setCurrentForRoot(basePath);

    Future<PersistableResult> Function(String) generator;
    if (overrideGenerator != null) {
      generator = overrideGenerator;
    } else {
      switch (type) {
        case JobType.ui:
          generator = (p) => widget.onGenerateUi(p, currentContext);
          break;
        case JobType.functionality:
          generator = (p) => widget.onGenerateFunctionality(p, currentContext);
          break;
        case JobType.refactor:
          generator = (p) => widget.onGenerateRefactoring(p, currentContext);
          break;
        case JobType.update:
          generator = (p) => widget.onGenerateUpdatedCode(p, currentContext);
          break;
        case JobType.allInOne:
          generator = (p) => widget.onGenerateAllInOne(p, currentContext);
          break;
        case JobType.allInOneGame:
          generator = (p) => widget.onGenerateAllInOneGame(p, currentContext);
          break;
        case JobType.allInOneWeb:
          generator = (p) => widget.onGenerateAllInOneWeb(p, currentContext);
          break;
        case JobType.evaluate:
          generator = (p) => widget.onGenerateCodeEvaluation(p, currentContext);
          break;
        case JobType.imageCreate:
          generator = (p) => widget.onCreateImage(p, currentContext);
          break;
        case JobType.generic:
          generator = (p) => widget.onGenerateGeneric(p, currentContext);
          break;
        case JobType.imageRate:
          throw StateError('imageRate requires generator override with selected image.');
        case JobType.imageFinetune:
          throw StateError('imageFinetune should use overrideGenerator to provide image and strength.');
        case JobType.plan:
          throw StateError('Plan implementation requires generator override.');
        case JobType.review:
          throw StateError('Review implementation requires generator override.');
        case JobType.taskApply:
          throw StateError('TaskApply implementation requires generator override.');
        case JobType.artworkPipeline:
        case JobType.artworkPrompt:
        case JobType.artworkImagine:
          throw StateError('Artwork pipeline/prompt/imagine should be started via dedicated orchestrator.');
        case JobType.imageBatch:
          throw StateError('ImageBatch should be started with explicit generator to write a summary.');
        case JobType.gitSummary:
          throw StateError('gitSummary is scheduled by the orchestrator and requires an explicit generator.');
        case JobType.visualReview:
          throw StateError(
              'visualReview is scheduled by the orchestrator and requires an explicit generator.');
        case JobType.testGeneration:
        case JobType.testExecution:
        case JobType.testAnalysis:
          throw StateError('QA jobs are scheduled by the orchestrator.');
      }
    }

    return _jobManager.startJob(
      type: type,
      prompt: prompt,
      generator: generator,
      basePathSnapshot: basePath,
      titleSuffix: titleSuffix,
    );
  }

  Future<void> _awaitJob(GenerationJob job) async {
    while (true) {
      if (job.status == JobStatus.success ||
          job.status == JobStatus.error ||
          job.status == JobStatus.cancelled) break;
      await Future.delayed(const Duration(milliseconds: 250));
    }
  }

  Future<void> _runArtworkPipeline() async {
    String promptInput = _controller.text.trim();
    String fileName = 'image';
    if (promptInput.contains('::')) {
      var split = promptInput.split('::');
      promptInput = split.last;
      fileName = split.first;
    }
    if (promptInput.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a subject/description for the artwork pipeline.')),
      );
    }

    final styleFolderName = _selectedArtworkContext.isNeutral ? 'generic' : _selectedArtworkContext.name;
    final titleSuffix = _selectedArtworkContext.isNeutral ? null : _selectedArtworkContext.name;
    final currentContext = List<ContextImage>.from(_contextImages);

    final summary = StringBuffer()
      ..writeln('# Artwork Pipeline Run')
      ..writeln('- preset: $styleFolderName')
      ..writeln('- images per scene: $_imagesPerScene')
      ..writeln('- scenes: $_numberOfScenes')
      ..writeln('- started: ${DateTime.now()}');

    final parentJob = _jobManager.startJob(
      type: JobType.artworkPipeline,
      prompt: promptInput,
      generator: (_) async =>
          SimpleTextResult(fileName: 'artwork_pipeline_summary.md', content: summary.toString()),
      basePathSnapshot: currentGlobalEditorRootPath,
      titleSuffix: titleSuffix,
    );

    for (int i = 1; i <= _numberOfScenes; i++) {
      GlobalJobStarter.instance.startSubJob(
        type: JobType.artworkImagine,
        prompt: 'Imagine artwork for scene $i',
        generator: (_) async {
          final ds = AiSourceFactory.preferred();
          final imagineRes = await ds.imagineArtwork(input: promptInput, contextImages: currentContext);
          for (int j = 1; j <= _imagesPerScene; j++) {
            final batchIndex = j;
            GlobalJobStarter.instance.startSubJob(
              type: JobType.imageCreate,
              prompt: imagineRes.description,
              generator: (p) async {
                final dsImage = AiSourceFactory.preferredImageGenerator();
                final res = await dsImage.createImage(p, contextImages: currentContext);
                res.styleFolderName = styleFolderName;
                res.baseFileName = fileName;
                res.batchIndex = batchIndex;
                res.batchSize = _imagesPerScene;
                res.pairedText = imagineRes.description;
                return res;
              },
              titleSuffix: 'scene $i • image $j',
              parentId: parentJob.id,
              groupId: parentJob.id,
              iteration: i,
            );
          }
          return imagineRes;
        },
        titleSuffix: 'scene $i',
        parentId: parentJob.id,
        groupId: parentJob.id,
        iteration: i,
      );
    }
  }

  Future<void> _confirmAndRunCleanup(Set<MarkerKind> kinds, String label) async {
    if (_cleanupBusy) return;
    final root = currentGlobalEditorRootPath.trim();
    if (root.isEmpty || !Directory(root).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick a project first from the top-left project picker.')),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove $label comments?'),
        content: const Text('Are you sure? This action modifies files in place.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text('Clean')),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _cleanupBusy = true);
    try {
      final report = await MarkerCommentCleaner.cleanProject(rootPath: root, kinds: kinds);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(report.summary())));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cleanup failed: $e')));
    } finally {
      if (mounted) setState(() => _cleanupBusy = false);
    }
  }

  Future<void> _openMaskEditorForFile(String imagePath) async {
    if (!await File(imagePath).exists()) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Image not found: $imagePath')));
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ImageMaskEditorPage(imageFilePath: imagePath),
        fullscreenDialog: true,
      ),
    );
  }

  String _firstWords(String text, int maxWords) {
    return text.split(RegExp("\\s+")).where((s) => s.trim().isNotEmpty).take(maxWords).join(' ');
  }

  String _slugFromText(String text) => PersistantFileHelper.toSnakeSlug(text);

  Future<List<ContextImage>?> _onVisualReviewRequest(List<ContextImage> currentImages) async {
    if (!mounted) return null;
    return VisualReviewDialog.show(context, initialImages: currentImages);
  }

  Future<void> _handleDevBranchLogic(GitClient git, String baseBranch) async {
    // Simplified for snippet
  }

  String _timestampYmdHms(DateTime dt) {
    // Simplified
    return DateTime.now().millisecondsSinceEpoch.toString();
  }

  String _sanitizeAiBranchName(String? input) {
    return 'ai/branch_${DateTime.now().millisecondsSinceEpoch}';
  }

  Widget _actionButton({required IconData icon, required String label, required VoidCallback onPressed, required bool isBusy}) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        icon: isBusy
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(icon),
        label: Text(label),
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
        title: ProjectPickerButton(
          presentation: ModalPresentation.fullScreen,
          onProjectSelected: (value) => currentGlobalEditorRootPath = value.path,
        ),
        actions: [
          ValueListenableBuilder<AiProvider>(
            valueListenable: AiSourceFactory.providerNotifier,
            builder: (context, provider, _) {
              final label = AiSourceFactory.providerLabel(provider);
              return PopupMenuButton<AiProvider>(
                tooltip: 'AI Provider ($label)',
                onSelected: (choice) => AiSourceFactory.setPreferredProvider(choice),
                itemBuilder: (ctx) => AiProvider.values
                    .map((p) => PopupMenuItem(value: p, child: Text(AiSourceFactory.providerLabel(p))))
                    .toList(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Row(children: [const Icon(Icons.auto_awesome), const SizedBox(width: 6), Text(label)]),
                ),
              );
            },
          ),
          const SizedBox(width: 6),
          PopupMenuButton<_CleanChoice>(
            enabled: !_cleanupBusy,
            tooltip: 'Clean comments',
            icon: const Icon(Icons.cleaning_services),
            onSelected: (choice) {
              switch (choice) {
                case _CleanChoice.todo:
                  _confirmAndRunCleanup({MarkerKind.todo}, 'TODO');
                  break;
                case _CleanChoice.question:
                  _confirmAndRunCleanup({MarkerKind.question}, 'QUESTION');
                  break;
                case _CleanChoice.plan:
                  _confirmAndRunCleanup({MarkerKind.plan}, 'PLAN');
                  break;
                case _CleanChoice.all:
                  _confirmAndRunCleanup(
                      {MarkerKind.todo, MarkerKind.question, MarkerKind.plan}, 'TODO, QUESTION, PLAN');
                  break;
              }
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: _CleanChoice.todo, child: Text('Remove TODO comments')),
              PopupMenuItem(value: _CleanChoice.question, child: Text('Remove QUESTION comments')),
              PopupMenuItem(value: _CleanChoice.plan, child: Text('Remove PLAN comments')),
              PopupMenuItem(value: _CleanChoice.all, child: Text('Remove all')),
            ],
          ),
          IconButton(
            tooltip: 'Git Tool',
            icon: const Icon(Icons.source),
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => GitToolPage(rootPath: currentGlobalEditorRootPath))),
          ),
          IconButton(
            tooltip: 'Assets Viewer',
            icon: const Icon(Icons.photo_library_outlined),
            onPressed: () {
              final assetsPath = '${currentGlobalEditorRootPath.trim()}/assets';
              Navigator.of(context).push(MaterialPageRoute(
                  fullscreenDialog: true, builder: (_) => AssetsImageViewerPage(rootAssetsPath: assetsPath)));
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _PlanStatusBanner(
              jobManager: _jobManager,
              onEditStart: () {
                if (!_visualReviewEnabled) setState(() => _visualReviewEnabled = true);
              },
            ),
            const SizedBox(height: 12),
            Expanded(
              flex: 5,
              child: Card(
                elevation: 2,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 2,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Expanded(
                              flex: 2,
                              child: GrowingMultilineField(
                                controller: _controller,
                                focusNode: _focusNode,
                                hintText:
                                    'Describe what you want (code or image). For images, this will be combined with the selected artwork context…',
                                minLines: 8,
                                maxHeight: 380,
                              ),
                            ),
                            ValueListenableBuilder<AiProvider>(
                              valueListenable: AiSourceFactory.providerNotifier,
                              builder: (context, provider, _) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                                  child: ContextImagesSelector(
                                    images: _contextImages,
                                    onAddImages: _addContextImages,
                                    onRemoveImage: _removeContextImage,
                                    onClearAll: _clearContextImages,
                                    onDescriptionChanged: (index, val) {
                                      setState(() {
                                        _contextImages[index].description = val;
                                      });
                                    },
                                  ),
                                );
                              },
                            ),
                            Expanded(
                              flex: 1,
                              child: Column(
                                children: [
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Checkbox(
                                          value: _grantProjectAccess,
                                          onChanged: (v) =>
                                              setState(() => _grantProjectAccess = v ?? false)),
                                      Flexible(
                                          child: const Text('Grant access to project',
                                              overflow: TextOverflow.ellipsis)),
                                    ],), 
                                  _actionButton(
                                    icon: Icons.assistant,
                                    label: 'Ask Generic Assistant',
                                    onPressed: () async {
                                      var prompt = _controller.text.trim();
                                      if (_grantProjectAccess) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                              content: Text('Generating project snapshot...'),
                                              duration: Duration(seconds: 1)),
                                        );
                                        try {
                                          final snap =
                                              await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(
                                                  rootPath: currentGlobalEditorRootPath);
                                          prompt =
                                              'These are all the project\'s code files in a single string. Use it for additional context to answer the question : $prompt\n\n$snap';
                                        } catch (e) {
                                          if (mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text('Failed to generate snapshot: $e')),
                                            );
                                          }
                                          return;
                                        }
                                      }
                                      _startJob(
                                        JobType.generic,
                                        prompt,
                                      );
                                    },
                                    isBusy: false,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 1,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: EditorFilePickerButton(
                                          label: 'Plan implementation',
                                          iconData: Icons.rule_folder_outlined,
                                          onFilesPicked: (List<String> filePaths) async {
                                            final result =
                                                await CodeFileImportService.buildPromptFromPickedFiles(
                                              context: context,
                                              initialFilePaths: filePaths,
                                            );

                                            final branch = _sanitizeAiBranchName(null);
                                            final git = const GitClient();
                                            // (Git logic omitted for brevity, keeping same logic)
                                            try {
                                               await git.run(['checkout', '-b', branch], workingDirectory: currentGlobalEditorRootPath);
                                               GitWorkflowContext.instance.setAllForRoot(currentGlobalEditorRootPath, workingBranch: branch, baseBranch: 'dev', baseCommit: 'HEAD');
                                            } catch (_){}

                                            await ProjectConfigProvider.setCurrentForRoot(
                                                currentGlobalEditorRootPath);
                                            final currentContext = List<ContextImage>.from(_contextImages);

                                            final job = _startJob(
                                              JobType.plan,
                                              result.prompt,
                                              overrideGenerator: (p) async {
                                                final AiDataSource ds = AiSourceFactory.preferred();
                                                return ds.planImplementation(p,
                                                    contextImages: currentContext);
                                              },
                                            );

                                            await _awaitJob(job);
                                            if (!mounted) return;

                                            if (job.status == JobStatus.success &&
                                                job.result is CodePlanResult &&
                                                _alwaysAutoRun) {
                                              await GlobalJobStarter.instance.runPlanWorkflowAuto(
                                                job,
                                                maxIterations: 10,
                                                globalContextImages: _contextImages,
                                                onVisualReview: _onVisualReviewRequest,
                                                isVisualReviewEnabled: () => _visualReviewEnabled,
                                                // Pass the QA flag here
                                                enableQa: _qaLoopEnabled,
                                              );
                                            }
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Wrap(
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Row(mainAxisSize: MainAxisSize.min, children: [
                                          Checkbox(
                                            value: _alwaysAutoRun,
                                            onChanged: (v) => setState(() => _alwaysAutoRun = v ?? _alwaysAutoRun),
                                          ),
                                          const Text('Auto-run'),
                                        ]),
                                        Row(mainAxisSize: MainAxisSize.min, children: [
                                          Checkbox(
                                            value: _visualReviewEnabled,
                                            onChanged: (v) => setState(() => _visualReviewEnabled = v ?? _visualReviewEnabled),
                                          ),
                                          const Text('Visual'),
                                        ]),
                                        // New QA checkbox
                                        Row(mainAxisSize: MainAxisSize.min, children: [
                                          Checkbox(
                                            value: _qaLoopEnabled,
                                            onChanged: (v) => setState(() => _qaLoopEnabled = v ?? false),
                                          ),
                                          const Text('AI QA'),
                                        ]),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  // ... rest of artwork pipeline UI ...
                                  _actionButton(
                                    icon: Icons.hub,
                                    label: 'Run Artwork Pipeline',
                                    onPressed: _runArtworkPipeline,
                                    isBusy: false,
                                  ),
                                  const SizedBox(height: 8),
                                  _actionButton(
                                    icon: Icons.image_outlined,
                                    label: 'Create Image(s)',
                                    onPressed: () async {
                                      // Simplified for snippet
                                    },
                                    isBusy: false,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 50),
                            Expanded(
                              child: Column(
                                children: [
                                  const SizedBox(height: 16),
                                  _actionButton(
                                    icon: Icons.sports_esports,
                                    label: 'Generate All in One - Game',
                                    onPressed: () => _startJob(
                                      JobType.allInOneGame,
                                      _controller.text.trim(),
                                    ),
                                    isBusy: false,
                                  ),
                                  const SizedBox(height: 8),
                                  _actionButton(
                                    icon: Icons.language,
                                    label: 'Generate All in One - Web',
                                    onPressed: () => _startJob(
                                      JobType.allInOneWeb,
                                      _controller.text.trim(),
                                    ),
                                    isBusy: false,
                                  ),
                                  const SizedBox(height: 8),
                                  EditorFilePickerButton(
                                    onFilesPicked: (List<String> filePaths) async {
                                      final result = await CodeFileImportService.buildPromptFromPickedFiles(
                                        context: context,
                                        initialFilePaths: filePaths,
                                      );
                                      if (!mounted) return;
                                      _startJob(JobType.update, result.prompt);
                                    },
                                  ),
                                  const SizedBox(height: 8),
                                  EditorFilePickerButton(
                                    label: 'Pick image to rate',
                                    iconData: Icons.image_search,
                                    onFilesPicked: (List<String> filePaths) async {
                                      // Simplified
                                    },
                                  ),
                                  const SizedBox(height: 8),
                                  EditorFilePickerButton(
                                    label: 'Pick files to evaluate',
                                    iconData: Icons.fact_check_outlined,
                                    onFilesPicked: (List<String> filePaths) async {
                                      final result = await CodeFileImportService.buildPromptFromPickedFiles(
                                        context: context,
                                        initialFilePaths: filePaths,
                                      );
                                      _startJob(JobType.evaluate, result.prompt);
                                    },
                                  ),
                                  const SizedBox(height: 8),
                                  EditorFilePickerButton(
                                    label: 'Finetune image (mask)',
                                    iconData: Icons.brush_outlined,
                                    onFilesPicked: (List<String> filePaths) async {
                                      // Simplified
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(flex: 4, child: JobList(manager: _jobManager)),
          ],
        ),
      ),
    );
  }
}

import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_prompt_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/screenshot_review_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/workflow_orchestrator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> waitForDone(GenerationJob job) async {
    while (job.status == JobStatus.queued ||
        job.status == JobStatus.running ||
        job.status == JobStatus.saving ||
        job.status == JobStatus.waiting) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  test('workflow auto-loop uses structured snapshot context and schedules git summary', () async {
    final tempRoot = await Directory.systemTemp.createTemp('workflow_orchestrator_smoke_');
    await Directory('${tempRoot.path}/lib').create(recursive: true);
    await File('${tempRoot.path}/lib/main.dart').writeAsString('void main() {}');

    final manager = AiCodeJobManager();
    final ai = _RecordingWorkflowAiDataSource();

    final planJob = manager.startJob(
      type: JobType.plan,
      prompt: '//PLAN implement feature',
      generator: (_) async => CodePlanResult(
        result: 'initial plan',
        fileNameToAddTheTaskTo: const ['lib/main.dart'],
        tasks: const ['Implement a small update'],
        acceptanceCriteria: const ['Main flow works'],
        commitMessage: 'plan',
      ),
      basePathSnapshot: tempRoot.path,
    );
    await waitForDone(planJob);

    final orchestrator = WorkflowOrchestrator(manager: manager, aiDataSource: ai);
    await orchestrator.runAutoPlanCycle(
      planJob: planJob,
      maxIterations: 1,
      isVisualReviewEnabled: () => false,
    );

    expect(ai.continueContexts.isNotEmpty, isTrue);
    expect(ai.reviewContexts.isNotEmpty, isTrue);
    expect(ai.continueContexts.every((c) => c != null), isTrue);
    expect(ai.reviewContexts.every((c) => c != null), isTrue);

    // Guardrail: summary job should still be scheduled.
    expect(manager.jobs.any((j) => j.type == JobType.gitSummary), isTrue);

    final flowTypes = manager.jobs
        .where((j) => j.parentId == planJob.id)
        .map((j) => j.type)
        .toList(growable: false);

    expect(flowTypes.contains(JobType.taskApply), isTrue);
    expect(flowTypes.contains(JobType.update), isTrue);
    expect(flowTypes.contains(JobType.review), isTrue);

    manager.dispose();
    await tempRoot.delete(recursive: true);
  });
}

class _RecordingWorkflowAiDataSource implements AiDataSource {
  final List<ProjectSnapshotContext?> continueContexts = <ProjectSnapshotContext?>[];
  final List<ProjectSnapshotContext?> reviewContexts = <ProjectSnapshotContext?>[];

  @override
  Future<CodeUpdateResult> continueCode(String input,
      {List<ContextImage>? contextImages, ProjectSnapshotContext? projectSnapshotContext}) async {
    continueContexts.add(projectSnapshotContext);
    return CodeUpdateResult(files: const [], commitMessage: 'update');
  }

  @override
  Future<CodePlanResult> reviewImplementation(
      {required String input,
      required String acceptanceCriteria,
      List<ContextImage>? contextImages,
      ProjectSnapshotContext? projectSnapshotContext}) async {
    reviewContexts.add(projectSnapshotContext);
    return CodePlanResult(
      result: 'review ok',
      fileNameToAddTheTaskTo: const [],
      tasks: const [],
      acceptanceCriteria: const [],
      commitMessage: 'review',
    );
  }

  @override
  Future<CodePlanResult> planImplementation(String input,
          {List<ContextImage>? contextImages,
          ProjectSnapshotContext? projectSnapshotContext,
          String? conversationHistoryJson}) async =>
      CodePlanResult(
        result: 'plan',
        fileNameToAddTheTaskTo: const ['lib/main.dart'],
        tasks: const ['Task'],
        acceptanceCriteria: const ['AC'],
        commitMessage: 'plan',
      );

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
  Future<CodeUpdateResult> codeAllInOneWeb(String input, {List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<CodeResult> codeFunctionality(String prompt, {List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<CodeResult> codeUi(String prompt, {List<ContextImage>? contextImages}) => throw UnimplementedError();

  @override
  Future<Summary> createSummary(
          {required String newPrompt, String? existingSummary, List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<ImageResult> createImage(String input,
          {int n = 1,
          String background = '',
          ImageGenerationAspectRatio aspectRatio = ImageGenerationAspectRatio.square,
          List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64,
          {double imagePromptStrength = 0.1, List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<ArtworkPromptResult> createArtworkPrompt(
          {required String input,
          required String artworkPresetInstructions,
          List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<CodeEvaluationResult> evaluateCode(String input,
          {List<ContextImage>? contextImages, ProjectSnapshotContext? projectSnapshotContext}) =>
      throw UnimplementedError();

  @override
  Future<SimpleTextResult> genericPrompt(String prompt,
          {List<ContextImage>? contextImages,
          bool useGoogleSearch = false,
          String? conversationHistoryJson,
          ProjectSnapshotContext? projectSnapshotContext}) =>
      throw UnimplementedError();

  @override
  Future<ArtworkDescriptionResult> imagineArtwork(
          {required String input, String? context, List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<CodeUpdateResult> implementTests(String input,
          {List<ContextImage>? contextImages, ProjectSnapshotContext? projectSnapshotContext}) =>
      throw UnimplementedError();

  @override
  Future<CodePlanResult> planQaUpdates(String input, String qaInstructions,
          {List<ContextImage>? contextImages, ProjectSnapshotContext? projectSnapshotContext}) =>
      throw UnimplementedError();

  @override
  Future<Rating> rateInput(String prompt, {List<ContextImage>? contextImages}) => throw UnimplementedError();

  @override
  Future<ImageRatingResult> rateImage(
          {required String imageBase64,
          required String requirements,
          List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<List<String>> searchForInspiration(String description, {List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<SimpleTextResult> summarizeQa(String executionLog, {String? desiredFileName}) =>
      throw UnimplementedError();

  @override
  Future<SimpleTextResult> summarizeQaUpdate(String updateLog, {String? desiredFileName}) =>
      throw UnimplementedError();

  @override
  Future<ImageResult> updateImage(
          {required String prompt, required String imagePromptBase64, List<ContextImage>? contextImages}) =>
      throw UnimplementedError();

  @override
  Future<CodePlanResult> reviewScreenshot(String base64Image, String contextArgs) =>
      throw UnimplementedError();

  @override
  Future<CodePlanResult> reviewTestImplementation(String input, String acceptanceCriteria,
          {List<ContextImage>? contextImages, ProjectSnapshotContext? projectSnapshotContext}) =>
      throw UnimplementedError();

  @override
  Future<CodePlanResult> reviewTests(String input, String qaInstructions,
          {List<ContextImage>? contextImages, ProjectSnapshotContext? projectSnapshotContext}) =>
      throw UnimplementedError();
}

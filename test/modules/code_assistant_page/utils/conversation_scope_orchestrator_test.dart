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

  test('auto-loop preserves taskApply -> update -> review sequencing and does not call plan again', () async {
    final tempRoot = await Directory.systemTemp.createTemp('workflow_sequence_');
    await Directory('${tempRoot.path}/lib').create(recursive: true);
    await File('${tempRoot.path}/lib/main.dart').writeAsString('void main() {}');

    final manager = AiCodeJobManager();
    final ai = _SequenceAiDataSource();

    final planJob = manager.startJob(
      type: JobType.plan,
      prompt: '//PLAN sequence test',
      basePathSnapshot: tempRoot.path,
      generator: (_) async => CodePlanResult(
        result: 'plan',
        fileNameToAddTheTaskTo: const ['lib/main.dart'],
        tasks: const ['Task 1'],
        acceptanceCriteria: const ['AC1'],
        commitMessage: 'plan',
      ),
    );
    await waitForDone(planJob);

    final orchestrator = WorkflowOrchestrator(manager: manager, aiDataSource: ai);
    await orchestrator.runAutoPlanCycle(
      planJob: planJob,
      maxIterations: 1,
      isVisualReviewEnabled: () => false,
    );

    expect(ai.planCalls, equals(0));

    final subjobs = manager.jobs
        .where((j) => j.parentId == planJob.id)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final types = subjobs.map((j) => j.type).toList(growable: false);

    final applyIdx = types.indexOf(JobType.taskApply);
    final updateIdx = types.indexOf(JobType.update);
    final reviewIdx = types.indexOf(JobType.review);

    expect(applyIdx >= 0, isTrue);
    expect(updateIdx > applyIdx, isTrue);
    expect(reviewIdx > updateIdx, isTrue);

    manager.dispose();
    await tempRoot.delete(recursive: true);
  });
}

class _SequenceAiDataSource implements AiDataSource {
  int planCalls = 0;

  @override
  Future<CodeUpdateResult> continueCode(String input,
          {List<ContextImage>? contextImages, ProjectSnapshotContext? projectSnapshotContext}) async =>
      CodeUpdateResult(files: const [], commitMessage: 'update');

  @override
  Future<CodePlanResult> reviewImplementation(
          {required String input,
          required String acceptanceCriteria,
          List<ContextImage>? contextImages,
          ProjectSnapshotContext? projectSnapshotContext}) async =>
      CodePlanResult(
        result: 'review',
        fileNameToAddTheTaskTo: const [],
        tasks: const [],
        acceptanceCriteria: const [],
        commitMessage: 'review',
      );

  @override
  Future<CodePlanResult> planImplementation(String input,
      {List<ContextImage>? contextImages,
      ProjectSnapshotContext? projectSnapshotContext,
      String? conversationHistoryJson}) async {
    planCalls += 1;
    return CodePlanResult(
      result: 'plan',
      fileNameToAddTheTaskTo: const [],
      tasks: const [],
      acceptanceCriteria: const [],
      commitMessage: 'plan',
    );
  }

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

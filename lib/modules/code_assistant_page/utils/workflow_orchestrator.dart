//PLAN update the logic when handling image requests in the flow with _handleImageGenerations to handle all image generations during the flow completely sequential one by one (no more parallel generation jobs) and when an image generation job does not succeed here, wait 3 seconds and retry the job up to 5 times before moving on to either the next image generation job or overall in the flow. Also update the _runFlutterPubGet to run fvm flutter pub get instead, if there's a .fvm folder in the project root. The pub get process must also only be executed once, when the whole orchestration flow is done.
//PLAN Next part is, updating the ai data source selection dropdown to have one AI selected for all tasks except image generation and one for image generation. Add the image generation choice drop down above the 'run artwork pipeline' button, but make it visually clear it's not just another button, but selection option. To be also clear on acceptance criteria, the imagined artwork prompts come from the general AI data source selection, just the creation of the actual image utilizes the distinct create image data source choice. Both OpenAi and Gemini can be selected in the new image generation data source choice.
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
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart';
import 'project_config.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_summary_service.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';

/// Orchestrates automatic cycles: apply tasks -> update -> review.
class WorkflowOrchestrator {
  final AiCodeJobManager manager;
  final AiDataSource aiDataSource;

  WorkflowOrchestrator({required this.manager, required this.aiDataSource});

  Future<void> runAutoPlanCycle({
    required GenerationJob planJob,
    int maxIterations = 3,
    List<ContextImage>? globalContextImages,
    Future<List<ContextImage>?> Function(List<ContextImage>)? onVisualReview,
  }) async {
    // Validate plan result
    if (planJob.result is! CodePlanResult) return;
    final root = planJob.basePathSnapshot;
    final groupId = planJob.id;

    List<String> currentTasks = List<String>.from((planJob.result as CodePlanResult).tasks);
    List<String> currentFiles = List<String>.from((planJob.result as CodePlanResult).fileNameToAddTheTaskTo);
    final String acceptanceCriteria = (planJob.result as CodePlanResult).acceptanceCriteria.join('\n');

    Set<String> lastTaskSet = <String>{};

    // Review context accumulates changes across iterations if the user modifies it during visual review.
    List<ContextImage> reviewContext = List.from(globalContextImages ?? []);

    int iteration = 1;
    int performedIterations = 0; // count completed apply->update->review cycles

    // Track failure to decide on final git merge
    bool cycleFailed = false;

    while (iteration <= maxIterations) {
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

      // Update
      final snapshot = await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: root);

      final updateJob = await _startWithRetries(
        type: JobType.update,
        prompt: snapshot,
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

      // --- NEW: Inspect for requested images and handle them parallel ---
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

          // Convert successful paths to context images and add to review context
          for (final path in generatedImagePaths) {
            final fileName = path.split('/').last;
            // Avoid duplicates based on path
            if (!reviewContext.any((img) => img.path == path)) {
              reviewContext.add(ContextImage(
                id: DateTime.now().microsecondsSinceEpoch.toString(),
                path: path,
                description: 'Generated asset: $fileName',
              ));
            }
          }
        }

        // Always run pub get after a successful code update, regardless of image generation.
        // The AI might have added dependencies or we just want to ensure everything is consistent.
        await _runFlutterPubGet(root);
      }
      // -----------------------------------------------------------------

      // Check for visual review requirement
      if (onVisualReview != null) {
        try {
          final modifiedImages = await onVisualReview.call(reviewContext);
          if (modifiedImages != null) {
            reviewContext = modifiedImages;
          }
        } catch (e) {
          print('Visual review failed: $e');
        }
      }

      // Review
      final snapshotAfter = await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: root);

      final reviewJob = await _startWithRetries(
        type: JobType.review,
        prompt: 'Review project vs acceptance criteria',
        generator: (_) => aiDataSource.reviewImplementation(
          input: snapshotAfter,
          acceptanceCriteria: acceptanceCriteria,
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

      // One full cycle performed successfully
      performedIterations += 1;

      // Extract next tasks
      if (reviewJob.result is CodePlanResult) {
        final r = reviewJob.result as CodePlanResult;
        final nextTasks = List<String>.from(r.tasks);
        final nextFiles = List<String>.from(r.fileNameToAddTheTaskTo);

        final nextSet = nextTasks.toSet();
        if (nextSet.isEmpty) break; // done
        if (nextSet.length == lastTaskSet.length && nextSet.containsAll(lastTaskSet)) {
          // No changes, stop to avoid infinite loop
          break;
        }
        currentTasks = nextTasks;
        currentFiles = nextFiles;
        lastTaskSet = nextSet;
      } else {
        break;
      }

      iteration += 1;
      if (iteration > maxIterations) break;
    }

    final integrationBranch = GitWorkflowContext.instance.getIntegrationBranchForRoot(root);
    final workingBranch = GitWorkflowContext.instance.getWorkingBranchForRoot(root);

    // Only attempt merge if the cycle did NOT fail.
    // If it failed, we leave the working branch checked out for manual inspection.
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

    // Always schedule a final Git summary job at the end of the cycle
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

  /// Parallel image generation handler
  Future<List<String>> _handleImageGenerations({
    required CodeUpdateResult result,
    required String root,
    required int iteration,
    required String planJobId,
    required String groupId,
  }) async {
    // Map: Job ID -> Target Asset Name
    final Map<String, String> jobToAssetName = {};
    final jobs = <GenerationJob>[];

    // 1. Start all image jobs in parallel
    for (int i = 0; i < result.imageAssetNames.length; i++) {
      final assetName = result.imageAssetNames[i];
      if (assetName.trim().isEmpty) continue;

      // Use corresponding prompt or fallback to filename if missing
      final prompt = (i < result.imagePrompts.length) ? result.imagePrompts[i] : assetName;

      // Parse aspect ratio if available
      final ratioStr =
          (i < result.imageAssetAspectRatios.length) ? result.imageAssetAspectRatios[i] : 'square';
      final ratio = _parseAspectRatio(ratioStr);

      final job = manager.startJob(
        type: JobType.imageCreate,
        prompt: prompt,
        generator: (p) async {
          // Force OpenAI data source for image assets as per requirement
          // Ignoring context images to focus on specific asset generation
          final ds = AiSourceFactory.preferred();
          return ds.createImage(
            p,
            aspectRatio: ratio,
          );
        },
        basePathSnapshot: root,
        titleSuffix: 'asset: $assetName',
        parentId: planJobId,
        groupId: groupId,
        iteration: iteration,
      );

      jobs.add(job);
      jobToAssetName[job.id] = assetName;
    }

    if (jobs.isEmpty) return [];

    // 2. Wait for all to complete
    await Future.wait(jobs.map((j) => _waitForCompletion(j)));

    // 3. Process results: copy generated files to assets/generated_in_flow/
    final successfulPaths = <String>[];

    for (final job in jobs) {
      if (job.status == JobStatus.success && job.result is ImageResult) {
        final imgRes = job.result as ImageResult;
        final targetNameRaw = jobToAssetName[job.id];

        if (targetNameRaw != null && imgRes.savedFilePaths != null && imgRes.savedFilePaths!.isNotEmpty) {
          final srcPath = imgRes.savedFilePaths!.first;
          var targetName = targetNameRaw.trim();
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
          } catch (e) {
            print('Failed to copy asset $targetName: $e');
          }
        }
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
    final pubspec = File('$root/pubspec.yaml');
    if (await pubspec.exists()) {
      try {
        print('Running flutter pub get...');
        await Process.run(
          'flutter',
          ['pub', 'get'],
          workingDirectory: root,
          runInShell: true,
        );
      } catch (e) {
        print('Failed to run flutter pub get: $e');
      }
    }
  }

  Future<void> resumeFromJob(GenerationJob lastJob) async {
    if (lastJob.groupId == null) return;
    // Ensure provider for additional instructions is set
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
      // Run review next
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

    if (lastJob.type == JobType.review && lastJob.result is CodePlanResult) {
      // If review found tasks, continue apply -> update -> review until done
      final r = lastJob.result as CodePlanResult;
      final tasks = List<String>.from(r.tasks);
      final files = List<String>.from(r.fileNameToAddTheTaskTo);
      if (tasks.isEmpty) return;

      // apply
      final applyJob = await _startWithRetries(
        type: JobType.taskApply,
        prompt: 'Apply ${tasks.length} tasks as //TODO comments to the project.',
        generator: (_) async {
          final report = await TaskApplicator.apply(tasks: tasks, fileNames: files, rootPath: root);
          return SimpleTextResult(fileName: 'applied_tasks_resume.md', content: report.toMarkdown());
        },
        root: root,
        titleSuffix: 'apply (resume)',
        parentId: planJob.id,
        groupId: planJob.id,
        iteration: (lastJob.iteration ?? 0) + 1,
      );
      if (applyJob == null || applyJob.status != JobStatus.success) return;

      final snapshot = await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: root);
      final upd = await _startWithRetries(
        type: JobType.update,
        prompt: snapshot,
        generator: (p) => aiDataSource.continueCode(p),
        root: root,
        titleSuffix: 'update (resume)',
        parentId: planJob.id,
        groupId: planJob.id,
        iteration: (lastJob.iteration ?? 0) + 1,
      );
      if (upd == null || upd.status != JobStatus.success) return;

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
      // Ensure provider state for this root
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
      // Wait a bit then retry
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
//TODO Refactor `WorkflowOrchestrator` for sequential image handling and FVM support: 1. **Sequential Images:** Rewrite `_handleImageGenerations`. Iterate through `imageAssetNames`. For each asset: - Start the generation job. - Wait for completion. - If status is NOT success, wait 3 seconds and retry (create a new job for the same prompt/asset). Repeat up to 5 attempts total. If it fails 5 times, log/print error and proceed to next asset. - Ensure the generator used in this method calls `AiSourceFactory.preferredImageGenerator().createImage(...)`. 2. **Pub Get:** Move the `_runFlutterPubGet` call out of the `while` loop in `runAutoPlanCycle`. It should execute `finally` or at the very end of the method, ensuring it runs once. 3. **FVM:** Update `_runFlutterPubGet` to check for `Directory('$root/.fvm').exists()`. If true, run `fvm flutter pub get`. Else run `flutter pub get`.

//PLAN Update the whole orchestration flow end to end by: 1) permanently show a button with direct link the currently the used acceptance criteria for the current orchestrated flowat the top of the whole job viewer section on the code assistant page. 2) Give an option, when viewing the current acceptance criertia, to update them while the flow is running 3) When visual review is toggled do no immidiately show the dialog when the implementation just finished, but rather introduce a manual review 'job' that get's added to the job list with some different coloring and a label 'manual action required' to indicate user input is needed and when tapped on it, it shows the manual review dialog. 4) Add a function to gather all file names from the {project_root}/assets/ folder including all subfolders except a subfolder called 'generated' (generated_in_flow is fine, and must be added) and adds it to the appended string of all code files during the orchestrated loop in the format of "LIST OF ALREADY EXISTING ASSETS. These do not need to be re-generated, UNLESS they explicitly are tasked to be re-done: {List_of_asset_files_seperated_by_new_line_separator}". This asset list must be added when the current appended snapshot is created.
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

    try {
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

        // --- NEW: Inspect for requested images and handle them sequentially ---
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
        final snapshotAfter =
            await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: root);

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
    } finally {
      // Always run pub get at the very end of the orchestration (success or failure)
      await _runFlutterPubGet(root);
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

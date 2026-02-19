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
    bool Function()? isVisualReviewEnabled,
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
                fileName: 'applied_tasks_iteration_$iteration.md',
                content: report.toMarkdown(),
                commitMessage: 'applied task iteration $iteration');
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

        // Visual Review / Manual Action Step
        if (onVisualReview != null && (isVisualReviewEnabled?.call() ?? true)) {
          final completer = Completer<List<ContextImage>?>();

          final visualReviewJob = manager.startJob(
            type: JobType.visualReview,
            prompt: 'Manual Visual Review required.',
            // Dummy generator that waits for completer
            generator: (_) async {
              final res = await completer.future;
              if (res != null) {
                // Update context with result from dialog
                reviewContext = res;
              }
              return SimpleTextResult(
                  fileName: 'visual_review_log.md',
                  content: 'Visual review completed by user.',
                  commitMessage: 'Visual review completed by user.');
            },
            basePathSnapshot: root,
            titleSuffix: 'waiting for user',
            parentId: planJob.id,
            groupId: groupId,
            iteration: iteration,
          );

          // Set status to waiting manually so UI can pick it up
          visualReviewJob.status = JobStatus.waiting;
          // Force notify to update UI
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

        // RE-FETCH AC here to ensure we use the very latest criteria if edited during apply/update
        final freshPlanJob = manager.jobs.firstWhere((j) => j.id == planJob.id, orElse: () => planJob);
        final freshResult = freshPlanJob.result as CodePlanResult;
        final freshCriteria = freshResult.acceptanceCriteria.join('\n');

        // Append asset list for review context
        final assetsSnapshot = await ProjectSnapshotBuilder.buildAssetListSnapshot(
            rootPath: root,
            header: 'List of existing assets, to check if a referenced image from the code is missing:');
        final promptReview = assetsSnapshot.isNotEmpty ? '$snapshotAfter\n\n$assetsSnapshot' : snapshotAfter;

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

        print('ac: $freshCriteria');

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
          // We do NOT update currentTasks here directly for the next loop iteration,
          // because the loop re-fetches the plan result at the start.
          // However, the REVIEW job result is what drives the next iteration.
          // The original plan job is NOT updated by the review job automatically.
          // So we should update the Plan Job with the NEW tasks from the Review.

          // Update the original plan job with the new tasks so the next iteration picks them up
          // and the user can see/edit them in the UI.
          var currentPlanJobAsCodePlanResult = (currentPlanJob.result as CodePlanResult);
          final updatedPlanResult = CodePlanResult(
            result: currentPlanJobAsCodePlanResult.result,
            fileNameToAddTheTaskTo: nextFiles,
            tasks: nextTasks,
            acceptanceCriteria: currentPlanJobAsCodePlanResult.acceptanceCriteria,
            commitMessage: currentPlanJobAsCodePlanResult.commitMessage,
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
          // SQUASH MERGE
          final merge = await git.run([
            'merge',
            '--squash',
            workingBranch
          ], workingDirectory: root);
          
          if (merge.isSuccess) {
            // Commit the squash
            final commit = await git.run(
              ['commit', '-m', 'Merge branch \'$workingBranch\' into $integrationBranch'], 
              workingDirectory: root
            );
            if (commit.isSuccess) {
               // Clean up working branch (force delete needed after squash)
               await git.run(['branch', '-D', workingBranch], workingDirectory: root);
               GitWorkflowContext.instance.setBranchForRoot(root, integrationBranch);
            } else {
               print('Commit failed during auto-merge: ${commit.stderr}');
            }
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
          return SimpleTextResult(
              fileName: 'applied_tasks_resume.md',
              content: report.toMarkdown(),
              commitMessage: 'applied tasks');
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
//TODO In `runAutoPlanCycle`, inside the final merge block, change the commit message arguments from `['commit', '-m', 'Merge branch \'$workingBranch\' into $integrationBranch']` to `['commit', '-m', 'Merge (squash) $workingBranch into $integrationBranch']` to strictly follow the squash merge naming convention.

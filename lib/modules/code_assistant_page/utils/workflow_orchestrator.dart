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
import 'package:ai_project_shaper/modules/code_assistant_page/utils/global_job_starter.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/plan_host_scope_guard.dart';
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
    if (planJob.result is! CodePlanResult) return;
    final root = planJob.basePathSnapshot;
    final groupId = planJob.id;

    Set<String> lastTaskSet = <String>{};
    List<ContextImage> reviewContext = List.from(globalContextImages ?? []);

    int iteration = 1;
    int performedIterations = 0;
    bool cycleFailed = false;

    try {
      while (iteration <= maxIterations) {
        // If user removed/cancelled the root plan job, exit cleanly.
        final hasPlanJob = manager.jobs.any((j) => j.id == planJob.id);
        if (!hasPlanJob) {
          print('Orchestration aborted: plan job was removed/cancelled by user.');
          break;
        }

        final currentPlanJob = manager.jobs.firstWhere(
          (j) => j.id == planJob.id,
          orElse: () => planJob,
        );

        if (currentPlanJob.status == JobStatus.cancelled || currentPlanJob.isCancelled) {
          print('Orchestration aborted: plan job is cancelled.');
          break;
        }

        if (currentPlanJob.result is! CodePlanResult) {
          print('Orchestration aborted: Plan job result is no longer valid.');
          break;
        }

        final planResult = currentPlanJob.result as CodePlanResult;
        final currentTasks = List<String>.from(planResult.tasks);
        final currentFiles = List<String>.from(planResult.fileNameToAddTheTaskTo);

        if (currentTasks.isEmpty) break;

        // Hard guard for implementation-plan flow:
        // reject tasks targeting project-root test/ and integration_test/.
        final guarded = PlanHostScopeGuard.filterPlanTasks(
          tasks: currentTasks,
          fileNames: currentFiles,
          projectRoot: root,
        );

        if (guarded.hasBlocked) {
          print(
              '[PlanGuard][auto-loop][iter $iteration] skipped ${guarded.blocked.length} task(s) targeting disallowed host-scope paths.');
          for (final b in guarded.blocked) {
            final raw = b.rawFileName.trim().isEmpty ? '(missing file label)' : b.rawFileName;
            print('  - #${b.index + 1}: $raw -> ${b.normalizedRelativePath} | ${b.reason}');
          }
        }

        final applyJob = await _startWithRetries(
          type: JobType.taskApply,
          prompt: 'Apply ${currentTasks.length} tasks as //TODO comments to the project.',
          generator: (_) async {
            final report = await TaskApplicator.apply(
              tasks: guarded.allowedTasks,
              fileNames: guarded.allowedFileNames,
              rootPath: root,
            );

            final md = StringBuffer()..writeln(report.toMarkdown());
            if (guarded.hasBlocked) {
              md
                ..writeln()
                ..writeln(guarded.blockedAsMarkdown(
                    heading: 'Host-scope guard (implementation-plan auto-loop)'));
            }

            return SimpleTextResult(
              fileName: 'applied_tasks_iteration_$iteration.md',
              content: md.toString(),
              commitMessage: 'applied task iteration $iteration',
            );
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

        // All tasks were blocked by host-scope guard. Stop the loop gracefully.
        if (!guarded.hasAllowed) {
          print(
              '[PlanGuard][auto-loop][iter $iteration] no eligible tasks remain after guard filtering; stopping auto-loop.');
          break;
        }

        final updateSnapshotContext = await ProjectSnapshotBuilder.buildProjectSnapshotContext(rootPath: root);

        final updateJob = await _startWithRetries(
          type: JobType.update,
          prompt: 'Continue implementation based on attached project snapshot.',
          generator: (_) => aiDataSource.continueCode(
            'Continue implementation for pending TODO tasks using attached project context.',
            contextImages: reviewContext,
            projectSnapshotContext: updateSnapshotContext,
          ),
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

        if (updateJob.result is CodeUpdateResult) {
          final res = updateJob.result as CodeUpdateResult;
          if (res.imageAssets.isNotEmpty) {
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

        if (onVisualReview != null && (isVisualReviewEnabled?.call() ?? true)) {
          final completer = Completer<List<ContextImage>?>();

          final humanReviewJob = manager.startJob(
            type: JobType.visualReview,
            prompt: 'Manual Human Review required.',
            generator: (_) async {
              final res = await completer.future;
              if (res != null) {
                reviewContext = res;
              }
              return SimpleTextResult(
                  fileName: 'human_review_log.md',
                  content: 'Human review completed by user.',
                  commitMessage: 'Human review completed by user.');
            },
            basePathSnapshot: root,
            titleSuffix: 'waiting for human',
            parentId: planJob.id,
            groupId: groupId,
            iteration: iteration,
          );

          humanReviewJob.status = JobStatus.waiting;
          manager.notifyListeners();

          GlobalJobStarter.instance.registerPendingUI(humanReviewJob.id, (context) async {
            try {
              final modifiedImages = await VisualReviewDialog.show(context, initialImages: reviewContext);
              completer.complete(modifiedImages);
            } catch (e) {
              completer.completeError(e);
            }
          });

          await _waitForCompletion(humanReviewJob);
          if (humanReviewJob.status != JobStatus.success) {
            cycleFailed = true;
            break;
          }
        }

        final freshPlanJob = manager.jobs.firstWhere((j) => j.id == planJob.id, orElse: () => planJob);
        final freshResult = freshPlanJob.result as CodePlanResult;
        final freshCriteria = freshResult.acceptanceCriteria.join('\n');

        final reviewSnapshotContext = await ProjectSnapshotBuilder.buildProjectSnapshotContext(rootPath: root);

        final reviewJob = await _startWithRetries(
          type: JobType.review,
          prompt: 'Review project vs acceptance criteria',
          generator: (_) => aiDataSource.reviewImplementation(
            input: 'Review attached project context against acceptance criteria.',
            acceptanceCriteria: freshCriteria,
            contextImages: reviewContext,
            projectSnapshotContext: reviewSnapshotContext,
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
          if (nextSet.isEmpty) break;
          if (nextSet.length == lastTaskSet.length && nextSet.containsAll(lastTaskSet)) {
            break;
          }

          final currentPlanJobAsCodePlanResult = (currentPlanJob.result as CodePlanResult);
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
      await _runFlutterPubGet(root);
    }

    final integrationBranch = GitWorkflowContext.instance.getIntegrationBranchForRoot(root);
    final workingBranch = GitWorkflowContext.instance.getWorkingBranchForRoot(root);

    if (!cycleFailed && integrationBranch != null && workingBranch != null) {
      final git = const GitClient();
      try {
        final co = await git.run(['checkout', integrationBranch], workingDirectory: root);
        if (co.isSuccess) {
          final merge = await git.run(['merge', '--squash', workingBranch], workingDirectory: root);

          if (merge.isSuccess) {
            final commit = await git.run(
                ['commit', '-m', 'Merge (squash) $workingBranch into $integrationBranch'],
                workingDirectory: root);
            if (commit.isSuccess) {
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

  Future<List<String>> _handleImageGenerations({
    required CodeUpdateResult result,
    required String root,
    required int iteration,
    required String planJobId,
    required String groupId,
  }) async {
    final successfulPaths = <String>[];

    for (final asset in result.imageAssets) {
      final assetName = asset.name;
      if (assetName.trim().isEmpty) continue;

      final prompt = asset.prompt.trim().isNotEmpty ? asset.prompt : assetName;
      final ratioStr = asset.aspectRatio;
      final ratio = _parseAspectRatio(ratioStr);

      int attempt = 0;
      bool success = false;

      while (attempt < 5 && !success) {
        attempt++;

        final job = manager.startJob(
          type: JobType.imageCreate,
          prompt: prompt,
          generator: (p) async {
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
      final reviewSnapshot = await ProjectSnapshotBuilder.buildProjectSnapshotContext(rootPath: root);
      final reviewJob = await _startWithRetries(
        type: JobType.review,
        prompt: 'Review project vs acceptance criteria',
        generator: (_) => aiDataSource.reviewImplementation(
          input: 'Review attached project context against acceptance criteria.',
          acceptanceCriteria: criteria,
          projectSnapshotContext: reviewSnapshot,
        ),
        root: root,
        titleSuffix: 'review (resume)',
        parentId: planJob.id,
        groupId: planJob.id,
        iteration: (lastJob.iteration ?? 0) + 1,
      );
      if (reviewJob?.status == JobStatus.cancelled) return;
      return;
    }

    if (lastJob.type == JobType.review && lastJob.result is CodePlanResult) {
      final r = lastJob.result as CodePlanResult;
      final tasks = List<String>.from(r.tasks);
      final files = List<String>.from(r.fileNameToAddTheTaskTo);
      if (tasks.isEmpty) return;

      final guarded = PlanHostScopeGuard.filterPlanTasks(
        tasks: tasks,
        fileNames: files,
        projectRoot: root,
      );

      if (guarded.hasBlocked) {
        print(
            '[PlanGuard][resume] skipped ${guarded.blocked.length} task(s) targeting disallowed host-scope paths.');
        for (final b in guarded.blocked) {
          final raw = b.rawFileName.trim().isEmpty ? '(missing file label)' : b.rawFileName;
          print('  - #${b.index + 1}: $raw -> ${b.normalizedRelativePath} | ${b.reason}');
        }
      }

      final applyJob = await _startWithRetries(
        type: JobType.taskApply,
        prompt: 'Apply ${tasks.length} tasks as //TODO comments to the project.',
        generator: (_) async {
          final report = await TaskApplicator.apply(
            tasks: guarded.allowedTasks,
            fileNames: guarded.allowedFileNames,
            rootPath: root,
          );

          final md = StringBuffer()..writeln(report.toMarkdown());
          if (guarded.hasBlocked) {
            md
              ..writeln()
              ..writeln(guarded.blockedAsMarkdown(
                heading: 'Host-scope guard (implementation-plan resume)',
              ));
          }

          return SimpleTextResult(
            fileName: 'applied_tasks_resume.md',
            content: md.toString(),
            commitMessage: 'applied tasks',
          );
        },
        root: root,
        titleSuffix: 'apply (resume)',
        parentId: planJob.id,
        groupId: planJob.id,
        iteration: (lastJob.iteration ?? 0) + 1,
      );
      if (applyJob == null || applyJob.status != JobStatus.success) return;

      if (!guarded.hasAllowed) {
        print('[PlanGuard][resume] no eligible tasks remain after guard filtering; stop resume chain.');
        return;
      }

      final updateSnapshot = await ProjectSnapshotBuilder.buildProjectSnapshotContext(rootPath: root);
      final upd = await _startWithRetries(
        type: JobType.update,
        prompt: 'Continue implementation (resume)',
        generator: (_) => aiDataSource.continueCode(
          'Continue implementation for pending TODO tasks using attached project context.',
          projectSnapshotContext: updateSnapshot,
        ),
        root: root,
        titleSuffix: 'update (resume)',
        parentId: planJob.id,
        groupId: planJob.id,
        iteration: (lastJob.iteration ?? 0) + 1,
      );
      if (upd == null || upd.status != JobStatus.success) return;

      final reviewSnapshot = await ProjectSnapshotBuilder.buildProjectSnapshotContext(rootPath: root);
      await _startWithRetries(
        type: JobType.review,
        prompt: 'Review project vs acceptance criteria',
        generator: (_) => aiDataSource.reviewImplementation(
          input: 'Review attached project context against acceptance criteria.',
          acceptanceCriteria: criteria,
          projectSnapshotContext: reviewSnapshot,
        ),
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

      // Terminal on user cancellation: do not schedule any retry attempt.
      if (job.status == JobStatus.cancelled || job.isCancelled) {
        return job;
      }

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

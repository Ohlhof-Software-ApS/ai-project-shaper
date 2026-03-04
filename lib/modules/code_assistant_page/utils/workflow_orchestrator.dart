//PLAN We will update some parts of the git usages: CR1) When the orchestrated flow sees image creation requests in the recent code update result and begins iterating through them and creates one after the other we currently get a commit saying 'empty commit message' for every single image. That makes sense as that's the way the general commit after generally any task is done works. However in the case of images that does not make sense. Instead the usage must change to only do one image requests with a hard coded commit message like 'add newly generated images' to both reduce the cases of meaningless 'empty commit message' commits and group the image generation task as one. CR2) When the only files changing in the current git diff are outside the coreProjectFolderName of ProjectConfig or ProjectConfigProvider like e.g. _raw.json or any file in kPlanningMetaDir folder AND we are not generating images right now we do not commit when a task is done. These are cases where function like e.g. Ask Generic Assistant write e.g. a new answer.md file and updates conversation and _raw.json in a result and no actual project content changed. These files can be automatically checked in when the next actual project content change gets checked in. To draw the line clear the CR1 still commits the whole bunch on images even though they are outside the core folder so this rule. Check the whole current git commit usage to define the rules to meet this description of change. CR3) Update the ai branching present in the orchestrated flows. When an orchestrated flow starts, it should make sure it is currently on the 'dev' branch and if not change to the dev branch. If no dev branch exists try to go the master branch (fallback main branch if no branch is called master) and from that create the dev branch and check it out. After that initial checking and potential changing of branches will the project always be on the dev branch. Then create a new branch called ai/{orchestrated-flow-name e.g. plan-from-prompt or plan-from-comments}_{sort of unique timestamp identifier like milliseconds since epoch} from the dev branch and check out that new branch so the project is on the temporary ai branch which is logically the exact same state as the dev branch. Then proceeds normally to run the looping jobs and when done meaning when the JobType.gitSummary is executed at the end of every orchestrated flow we will from now on merge the just created temporary ai branch back into dev and when that merge succeeds we delete the temporary ai branch. This should also happen when the user canceled the orchestrated flow CHORES/INVESTIGATION/CLEAN-UP) There is a legacy git logic about squashing the commits that apparently still lives in the code but has not been executed in the recent few orchestrated loops. The has also been a merge logic back into dev in the past. Analyze these potential outdated logic blocks regarding the git logic and clean them up to make sure no obsolete/unused legacy logic lives on and the above defined logic works cleanly. Be especially detailed about where in the code you plan to remove things inside the human readable markdown on that section, providing code snippets + comments.
import 'dart:async';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/global_job_starter.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/plan_host_scope_guard.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/visual_review_dialog.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_summary_service.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';
import 'package:flutter/material.dart';

import 'project_config.dart';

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

    // Fresh orchestration request for this group.
    GlobalJobStarter.instance.clearGroupCancellation(groupId);

    Set<String> lastTaskSet = <String>{};
    List<ContextImage> reviewContext = List.from(globalContextImages ?? []);

    int iteration = 1;
    int performedIterations = 0;
    bool cycleFailed = false;
    bool terminatedByCancellation = false;

    try {
      while (iteration <= maxIterations) {
        if (_isGroupTerminated(groupId, planJob.id)) {
          terminatedByCancellation = true;
          break;
        }

        final currentPlanJob = manager.jobs.firstWhere(
          (j) => j.id == planJob.id,
          orElse: () => planJob,
        );

        if (currentPlanJob.result is! CodePlanResult) {
          print('Orchestration aborted: Plan job result is no longer valid.');
          break;
        }

        final planResult = currentPlanJob.result as CodePlanResult;
        final currentTasks = List<String>.from(planResult.tasks);
        final currentFiles = List<String>.from(planResult.fileNameToAddTheTaskTo);

        if (currentTasks.isEmpty) break;

        // Scoped write policy for implementation-plan flow.
        final guarded = await PlanHostScopeGuard.filterPlanTasks(
          tasks: currentTasks,
          fileNames: currentFiles,
          projectRoot: root,
        );

        if (guarded.hasBlocked) {
          print(
              '[PlanScopeGuard][auto-loop][iter $iteration] skipped ${guarded.blocked.length} task(s) due to scoped write policy.');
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
                    heading: 'Scoped write policy (implementation-plan auto-loop)'));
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

        if (applyJob == null) {
          terminatedByCancellation = true;
          break;
        }

        if (applyJob.status != JobStatus.success) {
          cycleFailed = true;
          break;
        }

        // All tasks were blocked by scoped write policy. Stop the loop gracefully.
        if (!guarded.hasAllowed) {
          print(
              '[PlanScopeGuard][auto-loop][iter $iteration] no eligible tasks remain after scope filtering; stopping auto-loop.');
          break;
        }

        if (_isGroupTerminated(groupId, planJob.id)) {
          terminatedByCancellation = true;
          break;
        }

        final updatedProjectFileList =
            await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(rootPath: root);

        final updateJob = await _startWithRetries(
          type: JobType.update,
          prompt: 'Continue implementation based on attached project snapshot.',
          generator: (_) => aiDataSource.continueCode(
            contextImages: reviewContext,
            projectFiles: updatedProjectFileList,
          ),
          root: root,
          titleSuffix: 'update • iter $iteration',
          parentId: planJob.id,
          groupId: groupId,
          iteration: iteration,
        );

        if (updateJob == null) {
          terminatedByCancellation = true;
          break;
        }

        if (updateJob.status != JobStatus.success) {
          cycleFailed = true;
          break;
        }

        if (updateJob.result is CodeUpdateResult) {
          final res = updateJob.result as CodeUpdateResult;
          if (res.imageAssets.isNotEmpty) {
            final imageBatchResult = await _handleImageGenerations(
              result: res,
              root: root,
              iteration: iteration,
              planJobId: planJob.id,
              groupId: groupId,
            );

            if (imageBatchResult.wasCancelled) {
              terminatedByCancellation = true;
              break;
            }

            for (final path in imageBatchResult.generatedImagePaths) {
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
            if (GlobalJobStarter.instance.isGroupCancelled(groupId)) {
              if (!completer.isCompleted) {
                completer.complete(null);
              }
              return;
            }
            try {
              final modifiedImages = await VisualReviewDialog.show(context, initialImages: reviewContext);
              completer.complete(modifiedImages);
            } catch (e) {
              completer.completeError(e);
            }
          }, groupId: groupId);

          await _waitForCompletion(humanReviewJob);

          if (_isGroupTerminated(groupId, planJob.id)) {
            terminatedByCancellation = true;
            break;
          }

          if (humanReviewJob.status != JobStatus.success) {
            cycleFailed = true;
            break;
          }
        }

        final freshPlanJob = manager.jobs.firstWhere((j) => j.id == planJob.id, orElse: () => planJob);
        final freshResult = freshPlanJob.result as CodePlanResult;
        final freshCriteria = freshResult.acceptanceCriteria.join('\n');

        final reviewProjectFiles = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(rootPath: root);

        final reviewJob = await _startWithRetries(
          type: JobType.review,
          prompt: 'Review project vs acceptance criteria',
          generator: (_) => aiDataSource.reviewImplementation(
              input: 'Review attached project context against acceptance criteria.',
              acceptanceCriteria: freshCriteria,
              contextImages: reviewContext,
              projectFiles: reviewProjectFiles),
          root: root,
          titleSuffix: 'review • iter $iteration',
          parentId: planJob.id,
          groupId: groupId,
          iteration: iteration,
        );

        if (reviewJob == null) {
          terminatedByCancellation = true;
          break;
        }

        if (reviewJob.status != JobStatus.success) {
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

    await _finalizeWorkingBranchLifecycle(root: root);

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

    if (cycleFailed) {
      print('Auto plan cycle finished with failures.');
    }
    if (terminatedByCancellation) {
      print('Auto plan cycle terminated by cancellation.');
    }
  }

  Future<_ImageGenerationBatchResult> _handleImageGenerations({
    required CodeUpdateResult result,
    required String root,
    required int iteration,
    required String planJobId,
    required String groupId,
  }) async {
    final successfulPaths = <String>[];

    for (final asset in result.imageAssets) {
      if (_isGroupTerminated(groupId, planJobId)) {
        return _ImageGenerationBatchResult(
          generatedImagePaths: successfulPaths,
          wasCancelled: true,
        );
      }

      final rawAssetName = asset.name.trim();
      if (rawAssetName.isEmpty) continue;

      final prompt = asset.prompt.trim().isNotEmpty ? asset.prompt.trim() : rawAssetName;
      final ratio = _parseAspectRatio(asset.aspectRatio);

      final imageJob = await _startWithRetries(
        type: JobType.imageCreate,
        prompt: prompt,
        generator: (p) async {
          final ds = AiSourceFactory.preferredImageGenerator();
          return ds.createImage(
            p,
            aspectRatio: ratio,
          );
        },
        root: root,
        titleSuffix: 'asset: $rawAssetName',
        parentId: planJobId,
        groupId: groupId,
        iteration: iteration,
        maxAttempts: 5,
        autoCommitEnabled: false,
      );

      if (imageJob == null) {
        return _ImageGenerationBatchResult(
          generatedImagePaths: successfulPaths,
          wasCancelled: true,
        );
      }

      if (imageJob.status == JobStatus.cancelled || imageJob.isCancelled) {
        GlobalJobStarter.instance.markGroupCancelled(groupId, reason: 'asset generation cancelled');
        return _ImageGenerationBatchResult(
          generatedImagePaths: successfulPaths,
          wasCancelled: true,
        );
      }

      if (imageJob.status != JobStatus.success || imageJob.result is! ImageResult) {
        final outcome = imageJob.outcome;
        final reason = outcome?.reasonLabel ?? imageJob.error ?? 'unknown failure';
        final retryable = outcome?.retryable ?? false;
        print(
          'Failed to generate asset "$rawAssetName" after retry policy '
          '(status=${imageJob.status.name}, retryable=$retryable, reason=$reason).',
        );
        continue;
      }

      final imgRes = imageJob.result as ImageResult;
      if (imgRes.savedFilePaths == null || imgRes.savedFilePaths!.isEmpty) {
        print('Image generation succeeded for "$rawAssetName" but produced no saved file path.');
        continue;
      }

      final copiedPath = await _copyGeneratedAssetToInFlowDir(
        sourcePath: imgRes.savedFilePaths!.first,
        targetRoot: root,
        assetName: rawAssetName,
      );

      if (copiedPath != null) {
        successfulPaths.add(copiedPath);
      } else {
        print('Failed to copy generated asset "$rawAssetName" into assets/generated_in_flow.');
      }
    }

    if (successfulPaths.isNotEmpty) {
      await _commitGeneratedImagesBatch(root: root);
    }

    return _ImageGenerationBatchResult(
      generatedImagePaths: successfulPaths,
      wasCancelled: false,
    );
  }

  Future<void> _commitGeneratedImagesBatch({required String root}) async {
    final git = const GitClient();

    try {
      final onDesiredBranch = await GitWorkflowContext.instance.ensureOnBranch(client: git, root: root);
      if (!onDesiredBranch) {
        print('Image batch commit skipped: cannot ensure desired working branch.');
        return;
      }

      final statusRes = await git.run(['status', '--porcelain'], workingDirectory: root);
      if (!statusRes.isSuccess) {
        print('Image batch commit skipped: git status failed.');
        return;
      }

      final changedFiles = _parseChangedPathsFromPorcelain(statusRes.stdout);
      if (changedFiles.isEmpty) return;

      final hasGeneratedInFlowChange = changedFiles.any(
        (p) => p == 'assets/generated_in_flow' || p.startsWith('assets/generated_in_flow/'),
      );
      if (!hasGeneratedInFlowChange) {
        return;
      }

      await git.run(['add', '-A'], workingDirectory: root);
      final commitRes = await git.run(
        ['commit', '-m', 'add newly generated images'],
        workingDirectory: root,
      );

      if (!commitRes.isSuccess) {
        print('Image batch commit skipped/failed: ${commitRes.stderr}');
      }
    } catch (e) {
      print('Image batch commit failed with error: $e');
    }
  }

  List<String> _parseChangedPathsFromPorcelain(String stdout) {
    final out = <String>[];

    for (final rawLine in stdout.split('\n')) {
      final line = rawLine.trimRight();
      if (line.trim().isEmpty) continue;

      var pathPart = line.length > 3 ? line.substring(3).trim() : '';
      if (pathPart.isEmpty) continue;

      final arrowIdx = pathPart.indexOf('->');
      if (arrowIdx != -1) {
        pathPart = pathPart.substring(arrowIdx + 2).trim();
      }

      if (pathPart.startsWith('"') && pathPart.endsWith('"') && pathPart.length > 1) {
        pathPart = pathPart.substring(1, pathPart.length - 1);
      }

      final normalized = pathPart.replaceAll('\\', '/').trim();
      if (normalized.isEmpty) continue;
      out.add(normalized);
    }

    return out;
  }

  Future<void> _finalizeWorkingBranchLifecycle({required String root}) async {
    final integrationBranch = GitWorkflowContext.instance.getIntegrationBranchForRoot(root);
    final workingBranch = GitWorkflowContext.instance.getWorkingBranchForRoot(root);

    if ((integrationBranch ?? '').trim().isEmpty || (workingBranch ?? '').trim().isEmpty) {
      return;
    }

    if (integrationBranch == workingBranch) {
      return;
    }

    final git = const GitClient();

    try {
      final inside = await git.run(['rev-parse', '--is-inside-work-tree'], workingDirectory: root);
      if (!inside.isSuccess) return;

      final workingExists = await _localBranchExists(git: git, root: root, branch: workingBranch!);
      if (!workingExists) {
        final checkoutIntegration = await git.run(['checkout', integrationBranch!], workingDirectory: root);
        if (checkoutIntegration.isSuccess) {
          GitWorkflowContext.instance.setBranchForRoot(root, integrationBranch);
          GitWorkflowContext.instance.setIntegrationBranchForRoot(root, integrationBranch);
        }
        return;
      }

      final checkoutIntegration = await git.run(['checkout', integrationBranch!], workingDirectory: root);
      if (!checkoutIntegration.isSuccess) {
        print('Finalize merge skipped: failed to checkout "$integrationBranch": ${checkoutIntegration.stderr}');
        return;
      }

      final mergeRes = await git.run(['merge', workingBranch], workingDirectory: root);
      if (!mergeRes.isSuccess) {
        await git.run(['merge', '--abort'], workingDirectory: root);
        await git.run(['checkout', workingBranch], workingDirectory: root);
        print('Finalize merge failed for "$workingBranch" -> "$integrationBranch": ${mergeRes.stderr}');
        return;
      }

      final deleteRes = await git.run(['branch', '-D', workingBranch], workingDirectory: root);
      if (!deleteRes.isSuccess) {
        print('Merged branch but failed to delete "$workingBranch": ${deleteRes.stderr}');
      }

      GitWorkflowContext.instance.setBranchForRoot(root, integrationBranch);
      GitWorkflowContext.instance.setIntegrationBranchForRoot(root, integrationBranch);
    } catch (e) {
      print('Finalize working branch lifecycle failed: $e');
    }
  }

  Future<bool> _localBranchExists({
    required GitClient git,
    required String root,
    required String branch,
  }) async {
    final res = await git.run(
      ['show-ref', '--verify', '--quiet', 'refs/heads/$branch'],
      workingDirectory: root,
    );
    return res.isSuccess;
  }

  Future<String?> _copyGeneratedAssetToInFlowDir({
    required String sourcePath,
    required String targetRoot,
    required String assetName,
  }) async {
    try {
      final sourceFile = File(sourcePath);
      if (!await sourceFile.exists()) {
        print('Source generated asset does not exist: $sourcePath');
        return null;
      }

      final safeName = PersistantFileHelper.sanitizeFileName(assetName.trim());
      if (safeName.trim().isEmpty) {
        print('Generated asset name is invalid after sanitization: "$assetName"');
        return null;
      }

      final targetName = safeName.toLowerCase().endsWith('.png') ? safeName : '$safeName.png';

      final targetDir = Directory('$targetRoot/assets/generated_in_flow');
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }

      final targetFile = File('${targetDir.path}/$targetName');
      await sourceFile.copy(targetFile.path);

      print('Copied generated asset to ${targetFile.path}');
      return targetFile.path;
    } catch (e) {
      print('Error while copying generated asset "$assetName": $e');
      return null;
    }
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
    if (GlobalJobStarter.instance.isGroupCancelled(lastJob.groupId)) return;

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
      final reviewSnapshotProjectFileList =
          await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(rootPath: root);
      final reviewJob = await _startWithRetries(
        type: JobType.review,
        prompt: 'Review project vs acceptance criteria',
        generator: (_) => aiDataSource.reviewImplementation(
            input: 'Review attached project context against acceptance criteria.',
            acceptanceCriteria: criteria,
            projectFiles: reviewSnapshotProjectFileList),
        root: root,
        titleSuffix: 'review (resume)',
        parentId: planJob.id,
        groupId: planJob.id,
        iteration: (lastJob.iteration ?? 0) + 1,
      );
      if (reviewJob?.status == JobStatus.cancelled) {
        GlobalJobStarter.instance.markGroupCancelled(planJob.id, reason: 'resume review cancelled');
      }
      return;
    }

    if (lastJob.type == JobType.review && lastJob.result is CodePlanResult) {
      final r = lastJob.result as CodePlanResult;
      final tasks = List<String>.from(r.tasks);
      final files = List<String>.from(r.fileNameToAddTheTaskTo);
      if (tasks.isEmpty) return;

      final guarded = await PlanHostScopeGuard.filterPlanTasks(
        tasks: tasks,
        fileNames: files,
        projectRoot: root,
      );

      if (guarded.hasBlocked) {
        print(
            '[PlanScopeGuard][resume] skipped ${guarded.blocked.length} task(s) due to scoped write policy.');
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
                heading: 'Scoped write policy (implementation-plan resume)',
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
        print('[PlanScopeGuard][resume] no eligible tasks remain after scope filtering; stop resume chain.');
        return;
      }

      final updatedProjectFileList = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(rootPath: root);
      final upd = await _startWithRetries(
        type: JobType.update,
        prompt: 'Continue implementation (resume)',
        generator: (_) => aiDataSource.continueCode(
          projectFiles: updatedProjectFileList,
        ),
        root: root,
        titleSuffix: 'update (resume)',
        parentId: planJob.id,
        groupId: planJob.id,
        iteration: (lastJob.iteration ?? 0) + 1,
      );
      if (upd == null || upd.status != JobStatus.success) return;

      final reviewProjectFileList = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(rootPath: root);
      await _startWithRetries(
        type: JobType.review,
        prompt: 'Review project vs acceptance criteria',
        generator: (_) => aiDataSource.reviewImplementation(
          input: 'Review attached project context against acceptance criteria.',
          acceptanceCriteria: criteria,
          projectFiles: reviewProjectFileList,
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
    int maxAttempts = 5,
    bool autoCommitEnabled = true,
  }) async {
    int attempt = 0;
    final attemptStartHistory = <DateTime>[];

    while (attempt < maxAttempts) {
      if (_isGroupTerminated(groupId, parentId)) {
        GlobalJobStarter.instance.markGroupCancelled(groupId, reason: 'group terminated before retry');
        return null;
      }

      attempt += 1;

      // Retry policy contract:
      // - attempt #2: immediate retry (no wait)
      // - attempt #3+#4+#5: evaluate the start-time delta between the
      //   previous two attempts and wait 60s only when that delta <= 15s.
      final previousAttemptDelta = _deltaBetweenPreviousAttemptStarts(attemptStartHistory);
      if (attempt >= 3 &&
          previousAttemptDelta != null &&
          previousAttemptDelta <= const Duration(seconds: 15)) {
        final waited = await _runVisibleBackoffWait(
          root: root,
          parentId: parentId,
          groupId: groupId,
          iteration: iteration,
          attempt: attempt,
          waitDuration: const Duration(seconds: 60),
        );
        if (!waited) {
          GlobalJobStarter.instance.markGroupCancelled(groupId, reason: 'backoff wait interrupted/cancelled');
          return null;
        }
      }

      await ProjectConfigProvider.setCurrentForRoot(root);

      final attemptStart = DateTime.now();
      attemptStartHistory.add(attemptStart);

      final job = manager.startJob(
        type: type,
        prompt: prompt,
        generator: generator,
        basePathSnapshot: root,
        titleSuffix: '$titleSuffix • attempt $attempt/$maxAttempts',
        parentId: parentId,
        groupId: groupId,
        iteration: iteration,
        autoCommitEnabled: autoCommitEnabled,
      );
      await _waitForCompletion(job);

      if (job.status == JobStatus.success) return job;

      if (job.status == JobStatus.cancelled || job.isCancelled) {
        GlobalJobStarter.instance.markGroupCancelled(groupId, reason: 'job cancelled during retry flow');
        return job;
      }

      final retryable = _isRetryableFailure(job);
      if (!retryable) {
        return job;
      }

      if (attempt >= maxAttempts) {
        return job;
      }

      // attempt #2 is immediate by design; loop continues with no additional wait here.
    }

    return null;
  }

  bool _isRetryableFailure(GenerationJob job) {
    if (job.status != JobStatus.error) return false;
    final outcome = job.outcome;
    if (outcome == null) return false;
    if (outcome.category == JobOutcomeCategory.userCancelled) return false;
    return outcome.retryable;
  }

  Duration? _deltaBetweenPreviousAttemptStarts(List<DateTime> attemptStartHistory) {
    if (attemptStartHistory.length < 2) return null;

    final previousStart = attemptStartHistory[attemptStartHistory.length - 1];
    final prePreviousStart = attemptStartHistory[attemptStartHistory.length - 2];
    return previousStart.difference(prePreviousStart);
  }

  bool _isGroupTerminated(String groupId, String parentJobId) {
    if (GlobalJobStarter.instance.isGroupCancelled(groupId)) return true;

    final parentIdx = manager.jobs.indexWhere((j) => j.id == parentJobId);
    if (parentIdx == -1) return true;

    final parent = manager.jobs[parentIdx];
    if (parent.status == JobStatus.cancelled || parent.isCancelled) return true;

    return false;
  }

  Future<bool> _runVisibleBackoffWait({
    required String root,
    required String parentId,
    required String groupId,
    required int iteration,
    required int attempt,
    required Duration waitDuration,
  }) async {
    if (_isGroupTerminated(groupId, parentId)) return false;

    final secs = waitDuration.inSeconds;
    final waitJob = manager.startJob(
      type: JobType.generic,
      prompt: 'Retry backoff wait for $secs seconds before attempt $attempt.',
      generator: (_) async {
        final started = DateTime.now();
        while (DateTime.now().difference(started) < waitDuration) {
          if (_isGroupTerminated(groupId, parentId)) {
            return SimpleTextResult(
              fileName: '$kPlanningMetaDir/retry_wait_cancelled_iter_${iteration}_attempt_$attempt.md',
              content: 'Retry backoff wait cancelled by user/group cancellation.',
              commitMessage: 'retry wait cancelled',
            );
          }
          await Future<void>.delayed(const Duration(seconds: 1));
        }

        return SimpleTextResult(
          fileName: '$kPlanningMetaDir/retry_wait_iter_${iteration}_attempt_$attempt.md',
          content:
              'Applied retry backoff wait of ${waitDuration.inSeconds}s because previous attempt failed quickly (<=15s).',
          commitMessage: 'retry backoff wait',
        );
      },
      basePathSnapshot: root,
      titleSuffix: 'retry-wait • iter $iteration • attempt $attempt',
      parentId: parentId,
      groupId: groupId,
      iteration: iteration,
    );

    await _waitForCompletion(waitJob);

    if (_isGroupTerminated(groupId, parentId)) return false;
    if (waitJob.status == JobStatus.cancelled || waitJob.isCancelled) return false;
    return true;
  }

  Future<void> _waitForCompletion(GenerationJob job) async {
    while (true) {
      final stillTracked = manager.jobs.any((j) => j.id == job.id);
      if (!stillTracked) return;

      if (job.status == JobStatus.success ||
          job.status == JobStatus.error ||
          job.status == JobStatus.cancelled) {
        return;
      }
      await Future.delayed(const Duration(milliseconds: 250));
    }
  }
}

class _ImageGenerationBatchResult {
  final List<String> generatedImagePaths;
  final bool wasCancelled;

  const _ImageGenerationBatchResult({
    required this.generatedImagePaths,
    required this.wasCancelled,
  });
}

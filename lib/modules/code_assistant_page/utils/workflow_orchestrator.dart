import 'dart:async';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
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
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/marker_comment_cleaner.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/plan_host_scope_guard.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_summary_service.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';

import 'project_config.dart';

/// Orchestrates automatic cycles: apply tasks -> update -> review.
class WorkflowOrchestrator {
  final AiCodeJobManager manager;

  WorkflowOrchestrator({required this.manager});

  Future<void> runAutoPlanCycle({
    required GenerationJob planJob,
    int maxIterations = 3,
    List<ContextImage>? globalContextImages,
    Future<List<ContextImage>?> Function(List<ContextImage>)? onVisualReview,
    bool Function()? isVisualReviewEnabled,
    List<String>? scopeFolderPaths,
    bool autoWarn = false,
    Future<bool> Function(String)? onAutoWarnRequest,
  }) async {
    if (planJob.result is! CodePlanResult) return;

    final root = planJob.basePathSnapshot;
    final groupId = planJob.id;

    final workflowScopeFolderPaths = _resolveWorkflowScopes(
      groupId,
      scopeFolderPaths,
    );

    if (workflowScopeFolderPaths != null && workflowScopeFolderPaths.isNotEmpty) {
      GlobalJobStarter.instance.registerGroupScopes(groupId, workflowScopeFolderPaths);
    }

    final snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(root);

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

        final guarded = await PlanHostScopeGuard.filterPlanTasks(
          tasks: currentTasks,
          fileNames: currentFiles,
          projectRoot: root,
          scopeFolderPaths: workflowScopeFolderPaths,
        );

        if (guarded.hasBlocked) {
          print(
            '[PlanScopeGuard][auto-loop][iter $iteration] skipped ${guarded.blocked.length} task(s) due to scoped write policy.',
          );
          for (final b in guarded.blocked) {
            final raw = b.rawFileName.trim().isEmpty ? '(missing file label)' : b.rawFileName;
            print('  - #${b.index + 1}: $raw -> ${b.normalizedRelativePath} | ${b.reason}');
          }
        }

        final applyJob = await _startWithRetries(
          type: JobType.taskApply,
          prompt: 'Apply ${currentTasks.length} tasks as //TODO comments to the project.',
          generator: (_) async {
            final cap = guarded.allowedTasks.length > 7 ? 7 : guarded.allowedTasks.length;
            final report = await TaskApplicator.apply(
              tasks: guarded.allowedTasks.sublist(0, cap),
              fileNames: guarded.allowedFileNames,
              rootPath: root,
              scopeFolderPaths: workflowScopeFolderPaths,
            );

            final md = StringBuffer()..writeln(report.toMarkdown());

            if (guarded.hasBlocked) {
              md
                ..writeln()
                ..writeln(
                  guarded.blockedAsMarkdown(
                    heading: 'Scoped write policy (implementation-plan auto-loop)',
                  ),
                );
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
          scopeFolderPaths: workflowScopeFolderPaths,
        );

        if (applyJob == null) {
          terminatedByCancellation = true;
          break;
        }

        if (applyJob.status != JobStatus.success) {
          cycleFailed = true;
          break;
        }

        if (!guarded.hasAllowed) {
          print(
            '[PlanScopeGuard][auto-loop][iter $iteration] no eligible tasks remain after scope filtering; stopping auto-loop.',
          );
          break;
        }

        if (_isGroupTerminated(groupId, planJob.id)) {
          terminatedByCancellation = true;
          break;
        }

        final updatedProjectFileList = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
          rootPath: root,
          scopeFolderPaths: workflowScopeFolderPaths,
          snapshot: snapshot,
        );

        if (autoWarn) {
          final configName = snapshot.configName;
          final allowedExts = await ProjectConfigProvider.getAllowedFileExtensions(
            root,
            scopeFolderPath: _primaryScope(workflowScopeFolderPaths),
            snapshot: snapshot,
          );
          final fileNames = updatedProjectFileList.map((e) => e.filePath).join('\n');
          final debugString =
              "Active Config: $configName\nCore Folders: ${(workflowScopeFolderPaths ?? []).join(', ')}\nAllowed Extensions: ${allowedExts.join(', ')}\nFiles:\n$fileNames";
          if (onAutoWarnRequest != null) {
            final proceed = await onAutoWarnRequest(debugString);
            if (!proceed) {
              GlobalJobStarter.instance.markGroupCancelled(groupId, reason: 'autoWarn cancelled');
              terminatedByCancellation = true;
              break;
            }
          }
        }

        final updateJob = await _startWithRetries(
          type: JobType.update,
          prompt: 'Continue implementation based on attached project snapshot.',
          generator: (_) async {
            final primaryScope = _primaryScope(workflowScopeFolderPaths);
            final addIns = await ProjectConfigProvider.getAdditionalAiInstructions(
              root,
              scopeFolderPath: primaryScope,
              snapshot: snapshot,
            );

            final ds = AiSourceFactory.create(
              projectRoot: root,
              additionalInstructions: addIns,
            );

            return ds.continueCode(
              contextImages: reviewContext,
              projectFiles: updatedProjectFileList,
              scopeFolderPaths: workflowScopeFolderPaths,
            );
          },
          root: root,
          titleSuffix: 'update • iter $iteration',
          parentId: planJob.id,
          groupId: groupId,
          iteration: iteration,
          scopeFolderPaths: workflowScopeFolderPaths,
        );

        if (updateJob == null) {
          terminatedByCancellation = true;
          break;
        }

        if (updateJob.status != JobStatus.success) {
          cycleFailed = true;
          break;
        }

        try {
          await MarkerCommentCleaner.cleanProject(
            rootPath: root,
            kinds: {MarkerKind.plan, MarkerKind.todo, MarkerKind.question},
            scopeFolderPaths: snapshot.activeFolderAbsPaths,
          );
        } catch (e) {
          print('Failed to clean AI markers before review: $e');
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
              scopeFolderPaths: workflowScopeFolderPaths,
            );

            if (imageBatchResult.wasCancelled) {
              terminatedByCancellation = true;
              break;
            }

            for (final path in imageBatchResult.generatedImagePaths) {
              final fileName = path.split('/').last;

              if (!reviewContext.any((img) => img.path == path)) {
                reviewContext.add(
                  ContextImage(
                    id: DateTime.now().microsecondsSinceEpoch.toString(),
                    path: path,
                    description: 'Generated asset: $fileName',
                  ),
                );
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
                commitMessage: 'Human review completed by user.',
              );
            },
            basePathSnapshot: root,
            titleSuffix: 'waiting for human',
            parentId: planJob.id,
            groupId: groupId,
            iteration: iteration,
          );

          humanReviewJob.status = JobStatus.waiting;
          manager.notifyListeners();

          GlobalJobStarter.instance.registerPendingAction<List<ContextImage>?>(
            humanReviewJob.id,
            reviewContext,
            completer,
            groupId: groupId,
          );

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

        final freshPlanJob = manager.jobs.firstWhere(
          (j) => j.id == planJob.id,
          orElse: () => planJob,
        );

        final freshResult = freshPlanJob.result as CodePlanResult;
        final freshCriteria = freshResult.acceptanceCriteria.join('\n');

        final reviewProjectFiles = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
          rootPath: root,
          scopeFolderPaths: workflowScopeFolderPaths,
          snapshot: snapshot,
        );

        if (autoWarn) {
          final configName = snapshot.configName;
          final allowedExts = await ProjectConfigProvider.getAllowedFileExtensions(
            root,
            scopeFolderPath: _primaryScope(workflowScopeFolderPaths),
            snapshot: snapshot,
          );
          final fileNames = reviewProjectFiles.map((e) => e.filePath).join('\n');
          final debugString =
              "Active Config: $configName\nCore Folders: ${(workflowScopeFolderPaths ?? []).join(', ')}\nAllowed Extensions: ${allowedExts.join(', ')}\nFiles:\n$fileNames";
          if (onAutoWarnRequest != null) {
            final proceed = await onAutoWarnRequest(debugString);
            if (!proceed) {
              GlobalJobStarter.instance.markGroupCancelled(groupId, reason: 'autoWarn cancelled');
              terminatedByCancellation = true;
              break;
            }
          }
        }

        final reviewJob = await _startWithRetries(
          type: JobType.review,
          prompt: 'Review project vs acceptance criteria',
          generator: (_) async {
            final primaryScope = _primaryScope(workflowScopeFolderPaths);
            final addIns = await ProjectConfigProvider.getAdditionalAiInstructions(
              root,
              scopeFolderPath: primaryScope,
              snapshot: snapshot,
            );

            final ds = AiSourceFactory.create(
              projectRoot: root,
              additionalInstructions: addIns,
            );

            return ds.reviewImplementation(
              input: 'Review attached project context against acceptance criteria.',
              acceptanceCriteria: freshCriteria,
              contextImages: reviewContext,
              projectFiles: reviewProjectFiles,
              scopeFolderPaths: workflowScopeFolderPaths,
            );
          },
          root: root,
          titleSuffix: 'review • iter $iteration',
          parentId: planJob.id,
          groupId: groupId,
          iteration: iteration,
          scopeFolderPaths: workflowScopeFolderPaths,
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

          final currentPlanJobAsCodePlanResult = currentPlanJob.result as CodePlanResult;

          final updatedPlanResult = CodePlanResult(
            result: currentPlanJobAsCodePlanResult.result,
            fileNameToAddTheTaskTo: nextFiles,
            tasks: nextTasks,
            acceptanceCriteria: currentPlanJobAsCodePlanResult.acceptanceCriteria,
            commitMessage: currentPlanJobAsCodePlanResult.commitMessage,
            rawJson: currentPlanJobAsCodePlanResult.rawJson,
          );

          manager.updateJobResult(planJob.id, updatedPlanResult);

          lastTaskSet = nextSet;
        } else {
          break;
        }

        iteration += 1;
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
    List<String>? scopeFolderPaths,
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

      String mappedAspectRatio = '1:1';
      final rawRatio = asset.aspectRatio.trim().toLowerCase();

      if (rawRatio.contains('landscape')) {
        mappedAspectRatio = '16:9';
      } else if (rawRatio.contains('portrait')) {
        mappedAspectRatio = '9:16';
      } else if (rawRatio.contains('square')) {
        mappedAspectRatio = '1:1';
      } else if (rawRatio.isNotEmpty) {
        mappedAspectRatio = rawRatio;
      }

      final imageJob = await _startWithRetries(
        type: JobType.imageCreate,
        prompt: prompt,
        generator: (p) async {
          final primaryScope = _primaryScope(scopeFolderPaths);
          final addIns = await ProjectConfigProvider.getAdditionalAiInstructions(
            root,
            scopeFolderPath: primaryScope,
          );

          final ds = AiSourceFactory.createImageGenerator(
            projectRoot: root,
            additionalInstructions: addIns,
          );

          return ds.createImage(
            p,
            aspectRatio: mappedAspectRatio,
            resolution: '1K',
          );
        },
        root: root,
        titleSuffix: 'asset: $rawAssetName',
        parentId: planJobId,
        groupId: groupId,
        iteration: iteration,
        maxAttempts: 5,
        autoCommitEnabled: false,
        scopeFolderPaths: scopeFolderPaths,
      );

      if (imageJob == null) {
        return _ImageGenerationBatchResult(
          generatedImagePaths: successfulPaths,
          wasCancelled: true,
        );
      }

      if (imageJob.status == JobStatus.cancelled || imageJob.isCancelled) {
        GlobalJobStarter.instance.markGroupCancelled(
          groupId,
          reason: 'asset generation cancelled',
        );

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
      final onDesiredBranch = await GitWorkflowContext.instance.ensureOnBranch(
        client: git,
        root: root,
      );

      if (!onDesiredBranch) {
        print('Image batch commit skipped: cannot ensure desired working branch.');
        return;
      }

      final statusRes = await git.run(
        ['status', '--porcelain'],
        workingDirectory: root,
      );

      if (!statusRes.isSuccess) {
        print('Image batch commit skipped: git status failed.');
        return;
      }

      final changedFiles = _parseChangedPathsFromPorcelain(statusRes.stdout);
      if (changedFiles.isEmpty) return;

      final hasGeneratedInFlowChange = changedFiles.any(
        (p) => p == 'assets/generated_in_flow' || p.startsWith('assets/generated_in_flow/'),
      );

      if (!hasGeneratedInFlowChange) return;

      await git.run(
        ['add', '-A'],
        workingDirectory: root,
      );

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
      final inside = await git.run(
        ['rev-parse', '--is-inside-work-tree'],
        workingDirectory: root,
      );

      if (!inside.isSuccess) return;

      final workingExists = await _localBranchExists(
        git: git,
        root: root,
        branch: workingBranch!,
      );

      if (!workingExists) {
        final checkoutIntegration = await git.run(
          ['checkout', integrationBranch!],
          workingDirectory: root,
        );

        if (checkoutIntegration.isSuccess) {
          GitWorkflowContext.instance.setBranchForRoot(root, integrationBranch);
          GitWorkflowContext.instance.setIntegrationBranchForRoot(root, integrationBranch);
        }

        return;
      }

      final prep = await _prepareFinalizeMergePendingChanges(
        git: git,
        root: root,
        workingBranch: workingBranch,
      );

      if (!prep.success) {
        print('Finalize merge skipped: ${prep.reason}');
        return;
      }

      final checkoutIntegration = await git.run(
        ['checkout', integrationBranch!],
        workingDirectory: root,
      );

      if (!checkoutIntegration.isSuccess) {
        print(
          'Finalize merge skipped: failed to checkout "$integrationBranch": ${checkoutIntegration.stderr}',
        );
        return;
      }

      final mergeRes = await git.run(
        ['merge', workingBranch],
        workingDirectory: root,
      );

      if (!mergeRes.isSuccess) {
        await git.run(
          ['merge', '--abort'],
          workingDirectory: root,
        );

        await git.run(
          ['checkout', workingBranch],
          workingDirectory: root,
        );

        print('Finalize merge failed for "$workingBranch" -> "$integrationBranch": ${mergeRes.stderr}');
        return;
      }

      final deleteRes = await git.run(
        ['branch', '-D', workingBranch],
        workingDirectory: root,
      );

      if (!deleteRes.isSuccess) {
        print('Merged branch but failed to delete "$workingBranch": ${deleteRes.stderr}');
      }

      GitWorkflowContext.instance.setBranchForRoot(root, integrationBranch);
      GitWorkflowContext.instance.setIntegrationBranchForRoot(root, integrationBranch);
    } catch (e) {
      print('Finalize working branch lifecycle failed: $e');
    }
  }

  Future<_FinalizePreparationResult> _prepareFinalizeMergePendingChanges({
    required GitClient git,
    required String root,
    required String workingBranch,
  }) async {
    final targetBranch = workingBranch.trim();

    if (targetBranch.isEmpty) {
      return const _FinalizePreparationResult.failure(
        'missing working branch context; cannot prepare finalize merge',
      );
    }

    try {
      final inside = await git.run(
        ['rev-parse', '--is-inside-work-tree'],
        workingDirectory: root,
      );

      if (!inside.isSuccess) {
        return _FinalizePreparationResult.failure(
          'not a git repository at "$root"',
        );
      }

      final currentRes = await git.run(
        ['rev-parse', '--abbrev-ref', 'HEAD'],
        workingDirectory: root,
      );

      if (!currentRes.isSuccess) {
        return _FinalizePreparationResult.failure(
          'failed to determine current branch: ${_gitErrorSummary(currentRes)}',
        );
      }

      final currentBranch = currentRes.stdout.trim();

      if (currentBranch != targetBranch) {
        final checkoutRes = await git.run(
          ['checkout', targetBranch],
          workingDirectory: root,
        );

        if (!checkoutRes.isSuccess) {
          return _FinalizePreparationResult.failure(
            'failed to checkout orchestration working branch "$targetBranch": ${_gitErrorSummary(checkoutRes)}',
          );
        }
      }

      final statusRes = await git.run(
        ['status', '--porcelain'],
        workingDirectory: root,
      );

      if (!statusRes.isSuccess) {
        return _FinalizePreparationResult.failure(
          'failed to inspect working tree status: ${_gitErrorSummary(statusRes)}',
        );
      }

      if (statusRes.stdout.trim().isEmpty) {
        return const _FinalizePreparationResult.success(
          'no pending changes before finalize merge',
        );
      }

      final addRes = await git.run(
        ['add', '-A'],
        workingDirectory: root,
      );

      if (!addRes.isSuccess) {
        return _FinalizePreparationResult.failure(
          'failed to stage pending changes: ${_gitErrorSummary(addRes)}',
        );
      }

      const commitMessage = 'chore: finalize orchestration pending changes';
      final commitRes = await git.run(
        ['commit', '-m', commitMessage],
        workingDirectory: root,
      );

      if (commitRes.isSuccess) {
        return const _FinalizePreparationResult.success(
          'pending changes committed for finalize merge',
        );
      }

      if (_isBenignNothingToCommit(commitRes)) {
        return const _FinalizePreparationResult.success(
          'nothing to commit after staging pending changes',
        );
      }

      return _FinalizePreparationResult.failure(
        'failed to commit pending changes: ${_gitErrorSummary(commitRes)}',
      );
    } catch (e) {
      return _FinalizePreparationResult.failure(
        'unexpected error while preparing finalize merge: $e',
      );
    }
  }

  bool _isBenignNothingToCommit(GitResult result) {
    final combined = '${result.stdout}\n${result.stderr}'.toLowerCase();

    return combined.contains('nothing to commit') ||
        combined.contains('working tree clean') ||
        combined.contains('no changes added to commit');
  }

  String _gitErrorSummary(GitResult result) {
    final err = result.stderr.trim();
    if (err.isNotEmpty) return err;

    final out = result.stdout.trim();
    if (out.isNotEmpty) return out;

    return 'unknown git error (exit code ${result.exitCode})';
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

  Future<void> resumeFromJob(
    GenerationJob lastJob, {
    List<String>? scopeFolderPaths,
  }) async {
    if (lastJob.groupId == null) return;
    if (GlobalJobStarter.instance.isGroupCancelled(lastJob.groupId)) return;

    final effectiveScopeFolderPaths = _resolveWorkflowScopes(
      lastJob.groupId,
      scopeFolderPaths,
    );

    if (effectiveScopeFolderPaths != null && effectiveScopeFolderPaths.isNotEmpty) {
      GlobalJobStarter.instance.registerGroupScopes(lastJob.groupId!, effectiveScopeFolderPaths);
    }

    final primaryScope = _primaryScope(effectiveScopeFolderPaths);
    final snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(lastJob.basePathSnapshot);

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
      final reviewSnapshotProjectFileList = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
        rootPath: root,
        scopeFolderPaths: effectiveScopeFolderPaths,
        snapshot: snapshot,
      );

      final reviewJob = await _startWithRetries(
        type: JobType.review,
        prompt: 'Review project vs acceptance criteria',
        generator: (_) async {
          final addIns = await ProjectConfigProvider.getAdditionalAiInstructions(
            root,
            scopeFolderPath: primaryScope,
            snapshot: snapshot,
          );

          final ds = AiSourceFactory.create(
            projectRoot: root,
            additionalInstructions: addIns,
          );

          return ds.reviewImplementation(
            input: 'Review attached project context against acceptance criteria.',
            acceptanceCriteria: criteria,
            projectFiles: reviewSnapshotProjectFileList,
            scopeFolderPaths: effectiveScopeFolderPaths,
          );
        },
        root: root,
        titleSuffix: 'review (resume)',
        parentId: planJob.id,
        groupId: planJob.id,
        iteration: (lastJob.iteration ?? 0) + 1,
        scopeFolderPaths: effectiveScopeFolderPaths,
      );

      if (reviewJob?.status == JobStatus.cancelled) {
        GlobalJobStarter.instance.markGroupCancelled(
          planJob.id,
          reason: 'resume review cancelled',
        );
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
        scopeFolderPaths: effectiveScopeFolderPaths,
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
          final cap = guarded.allowedTasks.length > 7 ? 7 : guarded.allowedTasks.length;
          final report = await TaskApplicator.apply(
            tasks: guarded.allowedTasks.sublist(0, cap),
            fileNames: guarded.allowedFileNames,
            rootPath: root,
            scopeFolderPaths: effectiveScopeFolderPaths,
          );

          final md = StringBuffer()..writeln(report.toMarkdown());

          if (guarded.hasBlocked) {
            md
              ..writeln()
              ..writeln(
                guarded.blockedAsMarkdown(
                  heading: 'Scoped write policy (implementation-plan resume)',
                ),
              );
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
        scopeFolderPaths: effectiveScopeFolderPaths,
      );

      if (applyJob == null || applyJob.status != JobStatus.success) return;

      if (!guarded.hasAllowed) {
        print('[PlanScopeGuard][resume] no eligible tasks remain after scope filtering; stop resume chain.');
        return;
      }

      final updatedProjectFileList = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
        rootPath: root,
        scopeFolderPaths: effectiveScopeFolderPaths,
        snapshot: snapshot,
      );

      final upd = await _startWithRetries(
        type: JobType.update,
        prompt: 'Continue implementation (resume)',
        generator: (_) async {
          final addIns = await ProjectConfigProvider.getAdditionalAiInstructions(
            root,
            scopeFolderPath: primaryScope,
            snapshot: snapshot,
          );

          final ds = AiSourceFactory.create(
            projectRoot: root,
            additionalInstructions: addIns,
          );

          return ds.continueCode(
            projectFiles: updatedProjectFileList,
            scopeFolderPaths: effectiveScopeFolderPaths,
          );
        },
        root: root,
        titleSuffix: 'update (resume)',
        parentId: planJob.id,
        groupId: planJob.id,
        iteration: (lastJob.iteration ?? 0) + 1,
        scopeFolderPaths: effectiveScopeFolderPaths,
      );

      if (upd == null || upd.status != JobStatus.success) return;

      final reviewProjectFileList = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
        rootPath: root,
        scopeFolderPaths: effectiveScopeFolderPaths,
        snapshot: snapshot,
      );

      await _startWithRetries(
        type: JobType.review,
        prompt: 'Review project vs acceptance criteria',
        generator: (_) async {
          final addIns = await ProjectConfigProvider.getAdditionalAiInstructions(
            root,
            scopeFolderPath: primaryScope,
            snapshot: snapshot,
          );

          final ds = AiSourceFactory.create(
            projectRoot: root,
            additionalInstructions: addIns,
          );

          return ds.reviewImplementation(
            input: 'Review attached project context against acceptance criteria.',
            acceptanceCriteria: criteria,
            projectFiles: reviewProjectFileList,
            scopeFolderPaths: effectiveScopeFolderPaths,
          );
        },
        root: root,
        titleSuffix: 'review (resume)',
        parentId: planJob.id,
        groupId: planJob.id,
        iteration: (lastJob.iteration ?? 0) + 1,
        scopeFolderPaths: effectiveScopeFolderPaths,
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
    List<String>? scopeFolderPaths,
  }) async {
    final normalizedScopes = _normalizeScopes(scopeFolderPaths);
    if (normalizedScopes.isNotEmpty) {
      GlobalJobStarter.instance.registerGroupScopes(groupId, normalizedScopes);
    }

    int attempt = 0;
    final attemptStartHistory = <DateTime>[];

    while (attempt < maxAttempts) {
      if (_isGroupTerminated(groupId, parentId)) {
        GlobalJobStarter.instance.markGroupCancelled(
          groupId,
          reason: 'group terminated before retry',
        );
        return null;
      }

      attempt += 1;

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
          GlobalJobStarter.instance.markGroupCancelled(
            groupId,
            reason: 'backoff wait interrupted/cancelled',
          );
          return null;
        }
      }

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
        GlobalJobStarter.instance.markGroupCancelled(
          groupId,
          reason: 'job cancelled during retry flow',
        );
        return job;
      }

      final retryable = _isRetryableFailure(job);
      if (!retryable) {
        return job;
      }

      if (attempt >= maxAttempts) {
        return job;
      }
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

  List<String>? _resolveWorkflowScopes(
    String? groupId,
    List<String>? explicitScopeFolderPaths,
  ) {
    final explicit = _normalizeScopes(explicitScopeFolderPaths);
    if (explicit.isNotEmpty) return explicit;

    final registered = _normalizeScopes(GlobalJobStarter.instance.getGroupScopes(groupId));
    if (registered.isNotEmpty) return registered;

    return null;
  }

  List<String> _normalizeScopes(List<String>? scopes) {
    if (scopes == null || scopes.isEmpty) return const <String>[];

    final out = <String>[];
    final seen = <String>{};

    for (final raw in scopes) {
      final s = raw.trim();
      if (s.isEmpty) continue;

      final normalized = s.replaceAll('\\', '/');
      if (seen.add(normalized)) {
        out.add(normalized);
      }
    }

    return out;
  }

  String? _primaryScope(List<String>? scopes) {
    if (scopes == null || scopes.isEmpty) return null;
    return scopes.first;
  }
}

class _FinalizePreparationResult {
  final bool success;
  final String reason;

  const _FinalizePreparationResult._({
    required this.success,
    required this.reason,
  });

  const _FinalizePreparationResult.success(String reason)
      : this._(
          success: true,
          reason: reason,
        );

  const _FinalizePreparationResult.failure(String reason)
      : this._(
          success: false,
          reason: reason,
        );
}

class _ImageGenerationBatchResult {
  final List<String> generatedImagePaths;
  final bool wasCancelled;

  const _ImageGenerationBatchResult({
    required this.generatedImagePaths,
    required this.wasCancelled,
  });
}
//TODO Align orchestrators with the new `ProjectConfigSnapshot` group registry and `AiDataSource` signatures. 1. In `WorkflowOrchestrator.runAutoPlanCycle`, call `GlobalJobStarter.instance.registerGroupSnapshot(groupId, snapshot)` instead of `registerGroupScopes`. 2. Pass `configSnapshot: snapshot` to `ds.continueCode` and `ds.reviewImplementation` instead of `scopeFolderPaths`. (Do the same in `AssistantWorkflowService.startPlanWorkflow` for `ds.planImplementation`). 3. In `WorkflowOrchestrator.resumeFromJob`, retrieve the snapshot using `GlobalJobStarter.instance.getGroupSnapshot(lastJob.groupId)` and pass it into the data source calls. 4. Remove local methods like `_resolveWorkflowScopes` in `WorkflowOrchestrator` since scope paths are now encapsulated in the snapshot.

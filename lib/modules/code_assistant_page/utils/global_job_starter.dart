import 'dart:async';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/image_finetune_mode.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/workflow_orchestrator.dart';
import 'package:flutter/widgets.dart';

import '../ai_assistant/ai_source_factory.dart';

/// Global starter to allow starting new jobs from deeper parts of the UI (e.g. result viewers, editors)
class GlobalJobStarter {
  GlobalJobStarter._();
  static final GlobalJobStarter instance = GlobalJobStarter._();

  AiCodeJobManager? _manager;

  // Deprecated: kept for backward compatibility. Use per-group registration instead.
  bool _autoResumePlanJobs = true;

  // Per-plan-group auto-resume registry. Only groups registered here will auto-resume.
  final Set<String> _autoResumeGroups = <String>{};

  // Explicitly cancelled orchestration groups.
  final Set<String> _cancelledGroups = <String>{};

  // Registry for pending UI actions that need to be triggered by user interaction (e.g., waiting jobs).
  final Map<String, Function(BuildContext)> _pendingUiActions = {};
  final Map<String, String> _pendingUiActionGroupByJobId = <String, String>{};

  void attach(AiCodeJobManager manager) {
    _manager = manager;
  }

  void detach(AiCodeJobManager manager) {
    if (identical(_manager, manager)) _manager = null;
  }

  // ignore: deprecated_member_use_from_same_package
  void setAutoResume(bool v) {
    _autoResumePlanJobs = v; // global toggle kept for backward compatibility of older flows
  }

  /// Register whether a plan group (identified by its root plan job id) should be eligible for auto-resume.
  void registerAutoResumeForGroup(String groupId, bool enabled) {
    final g = groupId.trim();
    if (g.isEmpty) return;

    if (enabled) {
      if (isGroupCancelled(g)) return;
      _autoResumeGroups.add(g);
    } else {
      _autoResumeGroups.remove(g);
    }
  }

  bool isGroupCancelled(String? groupId) {
    final g = (groupId ?? '').trim();
    if (g.isEmpty) return false;
    return _cancelledGroups.contains(g);
  }

  void clearGroupCancellation(String? groupId) {
    final g = (groupId ?? '').trim();
    if (g.isEmpty) return;
    _cancelledGroups.remove(g);
  }

  /// Marks a group as cancelled and disables auto-resume + pending UI actions for that group.
  void markGroupCancelled(String? groupId, {String reason = 'cancelled'}) {
    final g = (groupId ?? '').trim();
    if (g.isEmpty) return;

    _cancelledGroups.add(g);
    _autoResumeGroups.remove(g);

    final toRemove = <String>[];
    _pendingUiActionGroupByJobId.forEach((jobId, mappedGroup) {
      if (mappedGroup == g) {
        toRemove.add(jobId);
      }
    });

    for (final jobId in toRemove) {
      _pendingUiActions.remove(jobId);
      _pendingUiActionGroupByJobId.remove(jobId);
    }

    final m = _manager;
    if (m != null) {
      bool changed = false;
      for (final job in m.jobs) {
        final jobGroup = (job.groupId ?? job.id).trim();
        if (jobGroup != g) continue;

        final isActive = job.status == JobStatus.queued ||
            job.status == JobStatus.running ||
            job.status == JobStatus.saving ||
            job.status == JobStatus.waiting;
        if (!isActive) continue;

        job.isCancelled = true;
        job.status = JobStatus.cancelled;
        job.outcome = JobOutcomeDetails.userCancelled(reason: 'Group cancelled by user');
        changed = true;
      }
      if (changed) {
        m.notifyListeners();
      }
    }

    // ignore: avoid_print
    print('GlobalJobStarter: group "$g" marked cancelled ($reason).');
  }

  /// Registers a UI action for a job that is in waiting status.
  void registerPendingUI(String jobId, Function(BuildContext) action, {String? groupId}) {
    _pendingUiActions[jobId] = action;
    final g = (groupId ?? '').trim();
    if (g.isNotEmpty) {
      _pendingUiActionGroupByJobId[jobId] = g;
    }
  }

  /// Executes and removes a pending UI action if available.
  void executePendingUI(String jobId, BuildContext context) {
    final groupId = _pendingUiActionGroupByJobId[jobId];
    if (isGroupCancelled(groupId)) {
      _pendingUiActions.remove(jobId);
      _pendingUiActionGroupByJobId.remove(jobId);
      return;
    }

    final action = _pendingUiActions.remove(jobId);
    _pendingUiActionGroupByJobId.remove(jobId);
    if (action != null) {
      action(context);
    }
  }

  /// Starts an image finetune job using preferred provider with supplied image and strength.
  /// You can choose between creating a new image from the imagePrompt (createFromImage) or
  /// updating the same image based on new input (updateImage).
  Future<void> startImageFinetuneJob({
    required String prompt,
    required String imageBase64,
    double? imagePromptStrength,
    FinetuneMode mode = FinetuneMode.createFromImage,
    String? titleSuffix,
  }) async {
    final m = _manager;
    if (m == null) return; // not available

    final ds = AiSourceFactory.preferred();
    Future<ImageResult> generator(String _) async {
      if (mode == FinetuneMode.updateImage) {
        final res = await ds.updateImage(prompt: prompt, imagePromptBase64: imageBase64);
        res.styleFolderName = 'finetuned_update';
        return res;
      } else {
        final res = await ds.createImageFromImage(
          prompt,
          imageBase64,
          imagePromptStrength: imagePromptStrength ?? 0.1,
        );
        res.styleFolderName = 'finetuned_from_image';
        return res;
      }
    }

    m.startJob(
      type: JobType.imageFinetune,
      prompt: prompt,
      generator: generator,
      basePathSnapshot: currentGlobalEditorRootPath,
      titleSuffix: titleSuffix,
    );
  }

  /// Generic helper to start any sub-job tied to a group (e.g. a plan workflow).
  /// - parentId: id of the immediate parent job (usually the plan job)
  /// - groupId: id of the overarching group (use the plan job id)
  /// - iteration: current iteration number (starting at 1)
  GenerationJob? startSubJob({
    required JobType type,
    required String prompt,
    required Future<PersistableResult> Function(String) generator,
    String? titleSuffix,
    String? parentId,
    String? groupId,
    int? iteration,
  }) {
    final m = _manager;
    if (m == null) return null;

    final effectiveGroup = (groupId ?? '').trim();
    if (isGroupCancelled(effectiveGroup.isEmpty ? null : effectiveGroup)) {
      return null;
    }

    if ((parentId ?? '').trim().isNotEmpty) {
      final parentExists = m.jobs.any((j) => j.id == parentId);
      if (!parentExists) {
        markGroupCancelled(effectiveGroup.isEmpty ? null : effectiveGroup,
            reason: 'parent job missing before scheduling sub-job');
        return null;
      }

      final parent = m.jobs.firstWhere((j) => j.id == parentId);
      final parentCancelled = parent.status == JobStatus.cancelled || parent.isCancelled;
      if (parentCancelled) {
        markGroupCancelled(effectiveGroup.isEmpty ? null : effectiveGroup,
            reason: 'parent job cancelled');
        return null;
      }
    }

    return m.startJob(
      type: type,
      prompt: prompt,
      generator: generator,
      basePathSnapshot: currentGlobalEditorRootPath,
      titleSuffix: titleSuffix,
      parentId: parentId,
      groupId: groupId,
      iteration: iteration,
    );
  }

  /// Runs an automated plan workflow cycle for a given plan job.
  /// Delegates to WorkflowOrchestrator to manage apply -> update -> review loops.
  Future<void> runPlanWorkflowAuto(
    GenerationJob planJob, {
    int maxIterations = 3,
    List<ContextImage>? globalContextImages,
    Future<List<ContextImage>?> Function(List<ContextImage>)? onVisualReview,
    bool Function()? isVisualReviewEnabled,
  }) async {
    final m = _manager;
    if (m == null) return;

    // Ensure project config for additional instructions
    await ProjectConfigProvider.setCurrentForRoot(currentGlobalEditorRootPath);

    // This is an explicit fresh auto-run request for this group.
    clearGroupCancellation(planJob.id);
    registerAutoResumeForGroup(planJob.id, true);

    final ds = AiSourceFactory.preferred();
    final orchestrator = WorkflowOrchestrator(manager: m, aiDataSource: ds);
    await orchestrator.runAutoPlanCycle(
      planJob: planJob,
      maxIterations: maxIterations,
      globalContextImages: globalContextImages,
      onVisualReview: onVisualReview,
      isVisualReviewEnabled: isVisualReviewEnabled,
    );
  }

  /// Watches [job] until it completes. If it succeeds and looks like part of a plan group,
  /// auto-resume the remaining steps (update -> review, or full loop after review) when enabled
  /// for the corresponding plan group.
  Future<void> watchAndMaybeResume(GenerationJob job) async {
    final m = _manager;
    if (m == null) return;

    // poll
    while (true) {
      // If job has been removed from manager, treat it as terminal cancellation and
      // disable future auto-resume for this group.
      final stillTracked = m.jobs.any((j) => j.id == job.id);
      if (!stillTracked) {
        markGroupCancelled(job.groupId, reason: 'job removed from manager');
        return;
      }

      if (job.isCancelled || job.status == JobStatus.cancelled) {
        markGroupCancelled(job.groupId, reason: 'job cancelled');
        return;
      }

      if (job.status == JobStatus.success ||
          job.status == JobStatus.error ||
          job.status == JobStatus.cancelled) {
        break;
      }
      await Future.delayed(const Duration(milliseconds: 250));
    }

    // Per-group gating: only auto-resume if the plan group was registered for it.
    if (job.status != JobStatus.success) {
      if (job.status == JobStatus.cancelled || job.isCancelled) {
        markGroupCancelled(job.groupId, reason: 'terminal cancelled');
      }
      return;
    }
    if (job.groupId == null) return;
    if (isGroupCancelled(job.groupId)) return;
    if (!_autoResumeGroups.contains(job.groupId)) return;
    if (job.type != JobType.update && job.type != JobType.review && job.type != JobType.taskApply) return;

    await ProjectConfigProvider.setCurrentForRoot(job.basePathSnapshot);

    final ds = AiSourceFactory.preferred();
    final orchestrator = WorkflowOrchestrator(manager: m, aiDataSource: ds);
    await orchestrator.resumeFromJob(job);
  }
}

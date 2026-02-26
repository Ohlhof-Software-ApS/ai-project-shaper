

import 'dart:async';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/constants.dart';
import 'package:flutter/widgets.dart';
import 'image_finetune_mode.dart';
import 'workflow_orchestrator.dart';
import 'project_config.dart';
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

  // Registry for pending UI actions that need to be triggered by user interaction (e.g., waiting jobs).
  final Map<String, Function(BuildContext)> _pendingUiActions = {};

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
    if (enabled) {
      _autoResumeGroups.add(groupId);
    } else {
      _autoResumeGroups.remove(groupId);
    }
  }

  /// Registers a UI action for a job that is in waiting status.
  void registerPendingUI(String jobId, Function(BuildContext) action) {
    _pendingUiActions[jobId] = action;
  }

  /// Executes and removes a pending UI action if available.
  void executePendingUI(String jobId, BuildContext context) {
    final action = _pendingUiActions.remove(jobId);
    if (action != null) {
      action(context);
    }
  }

  /// Starts an image finetune job using BlackForestDatasourceImpl with supplied image and strength.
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

    // Enable auto-resume only for this group when this automated run is initiated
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
        _disableAutoResumeForGroup(job.groupId);
        return;
      }

      if (job.isCancelled || job.status == JobStatus.cancelled) {
        _disableAutoResumeForGroup(job.groupId);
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
        _disableAutoResumeForGroup(job.groupId);
      }
      return;
    }
    if (job.groupId == null) return;
    if (!_autoResumeGroups.contains(job.groupId)) return;
    if (job.type != JobType.update && job.type != JobType.review && job.type != JobType.taskApply) return;

    await ProjectConfigProvider.setCurrentForRoot(job.basePathSnapshot);

    final ds = AiSourceFactory.preferred();
    final orchestrator = WorkflowOrchestrator(manager: m, aiDataSource: ds);
    await orchestrator.resumeFromJob(job);
  }

  void _disableAutoResumeForGroup(String? groupId) {
    if (groupId == null || groupId.trim().isEmpty) return;
    _autoResumeGroups.remove(groupId);
  }
}

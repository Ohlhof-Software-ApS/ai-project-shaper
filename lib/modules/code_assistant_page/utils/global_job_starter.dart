import 'dart:async';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/workflow_orchestrator.dart';
import 'package:flutter/widgets.dart';

import '../ai_assistant/ai_source_factory.dart';

class PendingAction<T> {
  final String jobId;
  final dynamic payload;
  final Completer<T> completer;
  final String? groupId;

  PendingAction({
    required this.jobId,
    required this.payload,
    required this.completer,
    this.groupId,
  });
}

/// Global starter to allow starting new jobs from deeper parts of the UI (e.g. result viewers, editors)
class GlobalJobStarter {
  GlobalJobStarter._();
  static final GlobalJobStarter instance = GlobalJobStarter._();

  AiCodeJobManager? _manager;

  // Per-plan-group auto-resume registry. Only groups registered here will auto-resume.
  final Set<String> _autoResumeGroups = <String>{};

  // Explicitly cancelled orchestration groups.
  final Set<String> _cancelledGroups = <String>{};

  // Group scope context captured at orchestration start; reused by auto-resume.
  final Map<String, String> _groupScopeById = <String, String>{};

  // Registry for pending UI actions that need to be triggered by user interaction (e.g., waiting jobs).
  final Map<String, PendingAction> _pendingActions = {};

  void attach(AiCodeJobManager manager) {
    _manager = manager;
  }

  void detach(AiCodeJobManager manager) {
    if (identical(_manager, manager)) _manager = null;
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
    _groupScopeById.remove(g);

    final toRemove = <String>[];
    _pendingActions.forEach((jobId, action) {
      if (action.groupId == g) {
        toRemove.add(jobId);
      }
    });

    for (final jobId in toRemove) {
      final action = _pendingActions.remove(jobId);
      if (action != null && !action.completer.isCompleted) {
        action.completer.complete(null);
      }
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

  void registerPendingAction<T>(
    String jobId,
    dynamic payload,
    Completer<T> completer, {
    String? groupId,
  }) {
    _pendingActions[jobId] = PendingAction<T>(
      jobId: jobId,
      payload: payload,
      completer: completer,
      groupId: groupId,
    );
  }

  void resolvePendingAction(String jobId, dynamic result) {
    final action = _pendingActions.remove(jobId);
    if (action != null && !action.completer.isCompleted) {
      action.completer.complete(result);
    }
  }

  PendingAction? getPendingAction(String jobId) {
    return _pendingActions[jobId];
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
    bool autoCommitEnabled = true,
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
        markGroupCancelled(effectiveGroup.isEmpty ? null : effectiveGroup, reason: 'parent job cancelled');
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
      autoCommitEnabled: autoCommitEnabled,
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
    String? scopeFolderPath,
  }) async {
    final m = _manager;
    if (m == null) return;

    final root = planJob.basePathSnapshot;
    final effectiveScope = _resolveEffectiveScopeForRoot(
      root,
      preferredScopeFolderPath: scopeFolderPath,
    );

    // Ensure project config for additional instructions in the same scope context.
    await ProjectConfigProvider.setCurrentForRoot(root, scopeFolderPath: effectiveScope);

    final capturedScope = ProjectConfigProvider.getCurrentScopeFolderPath(root);
    if ((capturedScope ?? '').trim().isNotEmpty) {
      _groupScopeById[planJob.id] = capturedScope!;
    } else {
      _groupScopeById.remove(planJob.id);
    }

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
      scopeFolderPath: capturedScope,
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

    final root = job.basePathSnapshot;
    final groupScope = _groupScopeById[job.groupId!] ??
        _resolveEffectiveScopeForRoot(
          root,
          preferredScopeFolderPath: ProjectConfigProvider.getCurrentScopeFolderPath(root),
        );

    await ProjectConfigProvider.setCurrentForRoot(root, scopeFolderPath: groupScope);

    final ds = AiSourceFactory.preferred();
    final orchestrator = WorkflowOrchestrator(manager: m, aiDataSource: ds);
    await orchestrator.resumeFromJob(job, scopeFolderPath: groupScope);
  }

  String? _resolveEffectiveScopeForRoot(
    String root, {
    String? preferredScopeFolderPath,
  }) {
    final preferred = (preferredScopeFolderPath ?? '').trim();
    if (preferred.isNotEmpty) return preferred;

    final existing = (ProjectConfigProvider.getCurrentScopeFolderPath(root) ?? '').trim();
    if (existing.isNotEmpty) return existing;

    return null;
  }
}
//TODO Update `runPlanWorkflowAuto` to accept `List<String>? scopeFolderPaths` instead of `String? scopeFolderPath`. Change `Map<String, String> _groupScopeById` to `Map<String, List<String>> _groupScopesById = <String, List<String>>{};`. Store the entire `scopeFolderPaths` in `_groupScopesById` when scheduling. Add a getter `List<String>? getGroupScopes(String? groupId)` that fetches the scope list. Use it in `watchAndMaybeResume` to pass down the list of scopes to `resumeFromJob`.
//TODO Update `runPlanWorkflowAuto` to accept `List<String>? scopeFolderPaths` instead of `String? scopeFolderPath`. Change `Map<String, String> _groupScopeById` to `Map<String, List<String>> _groupScopesById = <String, List<String>>{};`. Store the entire `scopeFolderPaths` in `_groupScopesById` when scheduling. Add a getter `List<String>? getGroupScopes(String? groupId)` that fetches the scope list. Use it in `watchAndMaybeResume` to pass down the list of scopes to `resumeFromJob`. Update `markGroupCancelled` to remove from `_groupScopesById`.

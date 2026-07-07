import 'dart:async';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/workflow_orchestrator.dart';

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

/// Global starter to allow starting new jobs from deeper parts of the UI
/// such as result viewers, editors, remote control, and orchestration steps.
///
/// Important scope behavior:
/// - Plan workflow scopes are registered by group id.
/// - Child jobs retrieve these scopes from the group registry.
/// - Resume/rerun paths reuse the captured group scopes instead of falling back
///   to stale global/current scope state.
class GlobalJobStarter {
  GlobalJobStarter._();

  static final GlobalJobStarter instance = GlobalJobStarter._();

  AiCodeJobManager? _manager;

  // Per-plan-group auto-resume registry. Only groups registered here will auto-resume.
  final Set<String> _autoResumeGroups = <String>{};

  // Explicitly cancelled orchestration groups.
  final Set<String> _cancelledGroups = <String>{};

  // Group scope context captured at orchestration start; reused by auto-resume.
  final Map<String, List<String>> _groupScopesById = <String, List<String>>{};

  // Registry for pending UI actions that need to be triggered by user interaction.
  final Map<String, PendingAction> _pendingActions = {};

  void attach(AiCodeJobManager manager) {
    _manager = manager;
  }

  void detach(AiCodeJobManager manager) {
    if (identical(_manager, manager)) {
      _manager = null;
    }
  }

  /// Captures the exact selected scopes for an orchestration group.
  ///
  /// The group id should normally be the root plan job id. These scopes are then
  /// reused for child apply/update/review jobs, manual auto-loop, reruns, and
  /// resume flows.
  void registerGroupScopes(String groupId, List<String>? scopes) {
    final g = groupId.trim();
    if (g.isEmpty) return;

    final normalized = _normalizeScopeList(scopes);
    if (normalized.isEmpty) {
      _groupScopesById.remove(g);
      return;
    }

    _groupScopesById[g] = List<String>.unmodifiable(normalized);
  }

  void clearGroupScopes(String? groupId) {
    final g = (groupId ?? '').trim();
    if (g.isEmpty) return;

    _groupScopesById.remove(g);
  }

  List<String>? getGroupScopes(String? groupId) {
    final g = (groupId ?? '').trim();
    if (g.isEmpty) return null;

    final scopes = _groupScopesById[g];
    if (scopes == null || scopes.isEmpty) return null;

    return List<String>.from(scopes);
  }

  /// Register whether a plan group should be eligible for auto-resume.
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

  /// Marks a group as cancelled and disables auto-resume + pending UI actions
  /// for that group.
  void markGroupCancelled(String? groupId, {String reason = 'cancelled'}) {
    final g = (groupId ?? '').trim();
    if (g.isEmpty) return;

    _cancelledGroups.add(g);
    _autoResumeGroups.remove(g);

    // Cancellation intentionally clears scopes because this group must not
    // resume after being explicitly cancelled.
    _groupScopesById.remove(g);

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

  /// Generic helper to start any sub-job tied to a group.
  ///
  /// [basePathSnapshot] is optional for backward compatibility. When omitted,
  /// the current global editor root is used.
  GenerationJob? startSubJob({
    required JobType type,
    required String prompt,
    required Future<PersistableResult> Function(String) generator,
    String? basePathSnapshot,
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
        markGroupCancelled(
          effectiveGroup.isEmpty ? null : effectiveGroup,
          reason: 'parent job missing before scheduling sub-job',
        );
        return null;
      }

      final parent = m.jobs.firstWhere((j) => j.id == parentId);
      final parentCancelled = parent.status == JobStatus.cancelled || parent.isCancelled;

      if (parentCancelled) {
        markGroupCancelled(
          effectiveGroup.isEmpty ? null : effectiveGroup,
          reason: 'parent job cancelled',
        );
        return null;
      }
    }

    return m.startJob(
      type: type,
      prompt: prompt,
      generator: generator,
      basePathSnapshot: basePathSnapshot ?? currentGlobalEditorRootPath,
      titleSuffix: titleSuffix,
      parentId: parentId,
      groupId: groupId,
      iteration: iteration,
      autoCommitEnabled: autoCommitEnabled,
    );
  }

  /// Runs an automated plan workflow cycle for a given plan job.
  Future<void> runPlanWorkflowAuto(
    GenerationJob planJob, {
    int maxIterations = 3,
    List<ContextImage>? globalContextImages,
    Future<List<ContextImage>?> Function(List<ContextImage>)? onVisualReview,
    bool Function()? isVisualReviewEnabled,
    List<String>? scopeFolderPaths,
    bool autoWarn = false,
    Future<bool> Function(String)? onAutoWarnRequest,
  }) async {
    final m = _manager;
    if (m == null) return;

    final root = planJob.basePathSnapshot;

    final incomingScopes = _normalizeScopeList(scopeFolderPaths);
    final existingGroupScopes = _normalizeScopeList(getGroupScopes(planJob.id));
    final requestedScopes = incomingScopes.isNotEmpty ? incomingScopes : existingGroupScopes;

    final primaryScope = requestedScopes.isNotEmpty ? requestedScopes.first : null;

    final effectiveScope = primaryScope ??
        await ProjectConfigProvider.getCoreProjectFolderPath(
          root,
          useOverrideCoreFolder: false,
        );

    await ProjectConfigProvider.setCurrentForRoot(
      root,
      scopeFolderPath: effectiveScope,
    );

    if (requestedScopes.isNotEmpty) {
      registerGroupScopes(planJob.id, requestedScopes);
    } else if (effectiveScope.trim().isNotEmpty) {
      registerGroupScopes(planJob.id, [effectiveScope]);
    } else {
      clearGroupScopes(planJob.id);
    }

    // This is an explicit fresh auto-run request for this group.
    clearGroupCancellation(planJob.id);
    registerAutoResumeForGroup(planJob.id, true);

    final orchestrator = WorkflowOrchestrator(manager: m);

    await orchestrator.runAutoPlanCycle(
      planJob: planJob,
      maxIterations: maxIterations,
      globalContextImages: globalContextImages,
      onVisualReview: onVisualReview,
      isVisualReviewEnabled: isVisualReviewEnabled,
      scopeFolderPaths: getGroupScopes(planJob.id),
      autoWarn: autoWarn,
      onAutoWarnRequest: onAutoWarnRequest,
    );
  }

  /// Watches [job] until it completes. If it succeeds and looks like part of a
  /// plan group, auto-resume the remaining steps when enabled for the group.
  Future<void> watchAndMaybeResume(GenerationJob job) async {
    final m = _manager;
    if (m == null) return;

    while (true) {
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

    if (job.status != JobStatus.success) {
      if (job.status == JobStatus.cancelled || job.isCancelled) {
        markGroupCancelled(job.groupId, reason: 'terminal cancelled');
      }
      return;
    }

    if (job.groupId == null) return;
    if (isGroupCancelled(job.groupId)) return;
    if (!_autoResumeGroups.contains(job.groupId)) return;

    if (job.type != JobType.update && job.type != JobType.review && job.type != JobType.taskApply) {
      return;
    }

    final root = job.basePathSnapshot;

    final groupScopes = getGroupScopes(job.groupId!);
    final primaryScope = (groupScopes != null && groupScopes.isNotEmpty) ? groupScopes.first : null;

    final resolvedPrimaryScope = primaryScope ??
        await ProjectConfigProvider.getCoreProjectFolderPath(
          root,
          useOverrideCoreFolder: false,
        );

    await ProjectConfigProvider.setCurrentForRoot(
      root,
      scopeFolderPath: resolvedPrimaryScope,
    );

    final finalScopes = groupScopes ?? [resolvedPrimaryScope];

    final orchestrator = WorkflowOrchestrator(manager: m);

    await orchestrator.resumeFromJob(
      job,
      scopeFolderPaths: finalScopes,
    );
  }

  List<String> _normalizeScopeList(List<String>? scopes) {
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
}
//TODO Thread `ProjectConfigSnapshot` through orchestration and jobs. Start in `GlobalJobStarter` and adjust related files (`job_manager.dart`, `workflow_orchestrator.dart`, `assistant_workflow_service.dart`): 1. In `GlobalJobStarter`, replace `_groupScopesById` with `Map<String, ProjectConfigSnapshot> _groupSnapshotsById = {};`. Replace `registerGroupScopes` with `void registerGroupSnapshot(String groupId, ProjectConfigSnapshot snapshot)`. Replace `getGroupScopes` with `ProjectConfigSnapshot? getGroupSnapshot(String? groupId)`. Remove `clearGroupScopes`. Ensure `markGroupCancelled` removes the snapshot from the map. 2. In `AiCodeJobManager`, update `startJob` and `rerunJob` to accept a `ProjectConfigSnapshot? configSnapshot` parameter and set it on the instantiated `GenerationJob`. 3. In `AiCodeJobManager._run`, retrieve the snapshot via `final snapshot = job.configSnapshot ?? GlobalJobStarter.instance.getGroupSnapshot(groupKey);`. If present, use `snapshot.activeFolderAbsPaths` for `scopeFolderPaths` (used for `res.saveToDisk` and `_hasChangesInsideEffectiveWriteScopes`). 4. In `WorkflowOrchestrator` and `AssistantWorkflowService`, update calls to `registerGroupScopes` to `registerGroupSnapshot(groupId, snapshot)` using the resolved active snapshot. Pass `configSnapshot: snapshot` to `startJob` and `startSubJob`.

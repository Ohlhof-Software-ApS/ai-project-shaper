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
/// Important scope/config behavior:
/// - Plan workflow config snapshots are registered by group id.
/// - Child jobs retrieve these snapshots from the group registry.
/// - Resume/rerun paths reuse captured snapshots instead of relying on mutable
///   active/current config state.
class GlobalJobStarter {
  GlobalJobStarter._();

  static final GlobalJobStarter instance = GlobalJobStarter._();

  AiCodeJobManager? _manager;

  // Per-plan-group auto-resume registry. Only groups registered here will auto-resume.
  final Set<String> _autoResumeGroups = <String>{};

  // Explicitly cancelled orchestration groups.
  final Set<String> _cancelledGroups = <String>{};

  // Group config context captured at orchestration start; reused by auto-resume.
  final Map<String, ProjectConfigSnapshot> _groupSnapshotsById = {};

  // Group auto-warn state captured at orchestration start; reused by result
  // viewer auto-loop and later resume/rerun paths.
  final Map<String, bool> _groupAutoWarnById = {};
  final Map<String, Future<bool> Function(String)> _groupAutoWarnCallbacksById = {};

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

  void registerGroupSnapshot(String groupId, ProjectConfigSnapshot snapshot) {
    final g = groupId.trim();
    if (g.isEmpty) return;
    _groupSnapshotsById[g] = snapshot;
  }

  void clearGroupSnapshot(String? groupId) {
    final g = (groupId ?? '').trim();
    if (g.isEmpty) return;
    _groupSnapshotsById.remove(g);
  }

  ProjectConfigSnapshot? getGroupSnapshot(String? groupId) {
    final g = (groupId ?? '').trim();
    if (g.isEmpty) return null;
    return _groupSnapshotsById[g];
  }

  void registerGroupAutoWarn(
    String groupId, {
    required bool enabled,
    Future<bool> Function(String)? onAutoWarnRequest,
  }) {
    final g = groupId.trim();
    if (g.isEmpty) return;

    if (!enabled) {
      _groupAutoWarnById.remove(g);
      _groupAutoWarnCallbacksById.remove(g);
      return;
    }

    _groupAutoWarnById[g] = true;

    if (onAutoWarnRequest != null) {
      _groupAutoWarnCallbacksById[g] = onAutoWarnRequest;
    }
  }

  bool getGroupAutoWarn(String? groupId) {
    final g = (groupId ?? '').trim();
    if (g.isEmpty) return false;
    return _groupAutoWarnById[g] ?? false;
  }

  Future<bool> Function(String)? getGroupAutoWarnCallback(String? groupId) {
    final g = (groupId ?? '').trim();
    if (g.isEmpty) return null;
    return _groupAutoWarnCallbacksById[g];
  }

  void clearGroupAutoWarn(String? groupId) {
    final g = (groupId ?? '').trim();
    if (g.isEmpty) return;
    _groupAutoWarnById.remove(g);
    _groupAutoWarnCallbacksById.remove(g);
  }

  /// Backward-compatible convenience accessor.
  ///
  /// Older widgets/call sites used "group scopes" directly. The canonical state
  /// is now the immutable [ProjectConfigSnapshot], but this method keeps older
  /// display code from breaking and returns the captured folder list.
  List<String>? getGroupScopes(
    String? groupId, {
    bool absolute = true,
  }) {
    final snapshot = getGroupSnapshot(groupId);
    if (snapshot == null) return null;
    return absolute ? snapshot.activeFolderAbsPaths : snapshot.activeFolderRelPaths;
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

    // Cancellation intentionally clears snapshots because this group must not
    // resume after being explicitly cancelled.
    _groupSnapshotsById.remove(g);
    _groupAutoWarnById.remove(g);
    _groupAutoWarnCallbacksById.remove(g);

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
  ///
  /// [configSnapshot] is preferred. If omitted, a previously registered group
  /// snapshot is reused.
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
    ProjectConfigSnapshot? configSnapshot,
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

    final effectiveSnapshot =
        configSnapshot ?? (effectiveGroup.isEmpty ? null : getGroupSnapshot(effectiveGroup));

    if (effectiveSnapshot != null && effectiveGroup.isNotEmpty) {
      registerGroupSnapshot(effectiveGroup, effectiveSnapshot);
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
      configSnapshot: effectiveSnapshot,
    );
  }

  /// Runs an automated plan workflow cycle for a given plan job.
  Future<void> runPlanWorkflowAuto(
    GenerationJob planJob, {
    int maxIterations = 3,
    List<ContextImage>? globalContextImages,
    Future<List<ContextImage>?> Function(List<ContextImage>)? onVisualReview,
    bool Function()? isVisualReviewEnabled,
    ProjectConfigSnapshot? configSnapshot,
    bool autoWarn = false,
    Future<bool> Function(String)? onAutoWarnRequest,
  }) async {
    final m = _manager;
    if (m == null) return;

    final root = planJob.basePathSnapshot;
    final groupId = planJob.id;

    final existingSnapshot = getGroupSnapshot(groupId);
    final requestedSnapshot = configSnapshot ?? planJob.configSnapshot ?? existingSnapshot;

    final snapshotToUse = requestedSnapshot ?? await ProjectConfigProvider.resolveActiveConfigSnapshot(root);

    if (snapshotToUse.folderPolicies.isEmpty) {
      throw ProjectConfigException(
        'Cannot run auto plan workflow because config snapshot "${snapshotToUse.configName}" has no folder policies.',
      );
    }

    registerGroupSnapshot(groupId, snapshotToUse);

    final effectiveAutoWarn = autoWarn || getGroupAutoWarn(groupId);
    final effectiveAutoWarnCallback = onAutoWarnRequest ?? getGroupAutoWarnCallback(groupId);

    registerGroupAutoWarn(
      groupId,
      enabled: effectiveAutoWarn,
      onAutoWarnRequest: effectiveAutoWarnCallback,
    );

    // This is an explicit fresh auto-run request for this group.
    clearGroupCancellation(groupId);
    registerAutoResumeForGroup(groupId, true);

    final orchestrator = WorkflowOrchestrator(manager: m);

    await orchestrator.runAutoPlanCycle(
      planJob: planJob,
      maxIterations: maxIterations,
      globalContextImages: globalContextImages,
      onVisualReview: onVisualReview,
      isVisualReviewEnabled: isVisualReviewEnabled,
      configSnapshot: snapshotToUse,
      autoWarn: effectiveAutoWarn,
      onAutoWarnRequest: effectiveAutoWarnCallback,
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
    final groupId = job.groupId!;

    final effectiveSnapshot = job.configSnapshot ??
        getGroupSnapshot(groupId) ??
        await ProjectConfigProvider.resolveActiveConfigSnapshot(root);

    if (effectiveSnapshot.folderPolicies.isEmpty) {
      throw ProjectConfigException(
        'Cannot resume plan workflow because config snapshot "${effectiveSnapshot.configName}" has no folder policies.',
      );
    }

    registerGroupSnapshot(groupId, effectiveSnapshot);

    final effectiveAutoWarn = getGroupAutoWarn(groupId);
    final effectiveAutoWarnCallback = getGroupAutoWarnCallback(groupId);

    final orchestrator = WorkflowOrchestrator(manager: m);

    await orchestrator.resumeFromJob(
      job,
      configSnapshot: effectiveSnapshot,
      autoWarn: effectiveAutoWarn,
      onAutoWarnRequest: effectiveAutoWarnCallback,
    );
  }
}

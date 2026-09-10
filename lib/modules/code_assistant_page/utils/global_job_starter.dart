import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';

/// Shaper 2.0 / WP3: starts grouped sub-jobs (artwork pipeline) from deeper
/// parts of the app and propagates group cancellation.
///
/// The orchestration machinery (group snapshots, auto-resume, pending UI
/// actions, plan auto-loops) is gone; the Build flow lives in WorkPlanService.
class GlobalJobStarter {
  GlobalJobStarter._();

  static final GlobalJobStarter instance = GlobalJobStarter._();

  AiCodeJobManager? _manager;

  final Set<String> _cancelledGroups = <String>{};

  void attach(AiCodeJobManager manager) {
    _manager = manager;
  }

  void detach(AiCodeJobManager manager) {
    if (identical(_manager, manager)) {
      _manager = null;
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

  /// Marks a group cancelled and cancels its still-active jobs.
  void markGroupCancelled(String? groupId, {String reason = 'cancelled'}) {
    final g = (groupId ?? '').trim();
    if (g.isEmpty) return;

    _cancelledGroups.add(g);

    final m = _manager;
    if (m != null) {
      var changed = false;

      for (final job in m.jobs) {
        final jobGroup = (job.groupId ?? job.id).trim();
        if (jobGroup != g) continue;
        if (!job.isActive) continue;

        job.isCancelled = true;
        job.status = JobStatus.cancelled;
        job.outcome = JobOutcomeDetails.userCancelled(reason: 'Group cancelled by user');
        changed = true;
      }

      if (changed) m.notifyListeners();
    }

    print('GlobalJobStarter: group "$g" marked cancelled ($reason).');
  }

  /// Starts a sub-job tied to [groupId]/[parentId]. Returns null when the
  /// group is cancelled or the parent is gone/cancelled.
  GenerationJob? startSubJob({
    required JobType type,
    required String prompt,
    required Future<PersistableResult> Function(String) generator,
    String? basePathSnapshot,
    String? titleSuffix,
    String? parentId,
    String? groupId,
    int? iteration,
    ProjectConfigSnapshot? configSnapshot,
  }) {
    final m = _manager;
    if (m == null) return null;

    final effectiveGroup = (groupId ?? '').trim();
    if (isGroupCancelled(effectiveGroup.isEmpty ? null : effectiveGroup)) {
      return null;
    }

    if ((parentId ?? '').trim().isNotEmpty) {
      final idx = m.jobs.indexWhere((j) => j.id == parentId);
      if (idx == -1) {
        markGroupCancelled(
          effectiveGroup.isEmpty ? null : effectiveGroup,
          reason: 'parent job missing before scheduling sub-job',
        );
        return null;
      }

      final parent = m.jobs[idx];
      if (parent.status == JobStatus.cancelled || parent.isCancelled) {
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
      configSnapshot: configSnapshot,
    );
  }
}

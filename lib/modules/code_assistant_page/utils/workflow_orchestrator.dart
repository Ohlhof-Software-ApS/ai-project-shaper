import 'dart:async';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart';
import 'project_config.dart';

/// Orchestrates automatic cycles: apply tasks -> update -> review.
class WorkflowOrchestrator {
  final AiCodeJobManager manager;
  final AiDataSource aiDataSource;

  WorkflowOrchestrator({required this.manager, required this.aiDataSource});

  Future<void> runAutoPlanCycle({required GenerationJob planJob, int maxIterations = 3}) async {
    // Validate plan result
    if (planJob.result is! CodePlanResult) return;
    final root = planJob.basePathSnapshot;
    final groupId = planJob.id;

    List<String> currentTasks = List<String>.from((planJob.result as CodePlanResult).tasks);
    List<String> currentFiles = List<String>.from((planJob.result as CodePlanResult).fileNames);
    final String acceptanceCriteria = (planJob.result as CodePlanResult).acceptanceCriteria.join('\n');

    Set<String> lastTaskSet = <String>{};

    int iteration = 1;
    while (iteration <= maxIterations) {
      if (currentTasks.isEmpty) break; // nothing to do

      // Apply tasks
      final applyJob = await _startWithRetries(
        type: JobType.taskApply,
        prompt: 'Apply ${currentTasks.length} tasks as //TODO comments to the project.',
        generator: (_) async {
          final report =
              await TaskApplicator.apply(tasks: currentTasks, fileNames: currentFiles, rootPath: root);
          return SimpleTextResult(
              fileName: 'applied_tasks_iteration_$iteration.md', content: report.toMarkdown());
        },
        root: root,
        titleSuffix: 'apply • iter $iteration',
        parentId: planJob.id,
        groupId: groupId,
        iteration: iteration,
      );
      if (applyJob == null || applyJob.status != JobStatus.success) break;

      // Update
      final snapshot = await ProjectSnapshotBuilder.buildSnapshot(rootPath: root);
      final updateJob = await _startWithRetries(
        type: JobType.update,
        prompt: snapshot,
        generator: (p) => aiDataSource.continueCode(p),
        root: root,
        titleSuffix: 'update • iter $iteration',
        parentId: planJob.id,
        groupId: groupId,
        iteration: iteration,
      );
      if (updateJob == null || updateJob.status != JobStatus.success) break;

      // Review
      final snapshotAfter = await ProjectSnapshotBuilder.buildSnapshot(rootPath: root);
      final reviewJob = await _startWithRetries(
        type: JobType.review,
        prompt: 'Review project vs acceptance criteria',
        generator: (_) =>
            aiDataSource.reviewImplementation(input: snapshotAfter, acceptanceCriteria: acceptanceCriteria),
        root: root,
        titleSuffix: 'review • iter $iteration',
        parentId: planJob.id,
        groupId: groupId,
        iteration: iteration,
      );
      if (reviewJob == null || reviewJob.status != JobStatus.success) break;

      // Extract next tasks
      if (reviewJob.result is CodePlanResult) {
        final r = reviewJob.result as CodePlanResult;
        final nextTasks = List<String>.from(r.tasks);
        final nextFiles = List<String>.from(r.fileNames);

        final nextSet = nextTasks.toSet();
        if (nextSet.isEmpty) break; // done
        if (nextSet.length == lastTaskSet.length && nextSet.containsAll(lastTaskSet)) {
          // No changes, stop to avoid infinite loop
          break;
        }
        currentTasks = nextTasks;
        currentFiles = nextFiles;
        lastTaskSet = nextSet;
      } else {
        break;
      }

      iteration += 1;
      if (iteration > maxIterations) break;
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
      final snapshotAfter = await ProjectSnapshotBuilder.buildSnapshot(rootPath: root);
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
      final files = List<String>.from(r.fileNames);
      if (tasks.isEmpty) return;

      // apply
      final applyJob = await _startWithRetries(
        type: JobType.taskApply,
        prompt: 'Apply ${tasks.length} tasks as //TODO comments to the project.',
        generator: (_) async {
          final report = await TaskApplicator.apply(tasks: tasks, fileNames: files, rootPath: root);
          return SimpleTextResult(fileName: 'applied_tasks_resume.md', content: report.toMarkdown());
        },
        root: root,
        titleSuffix: 'apply (resume)',
        parentId: planJob.id,
        groupId: planJob.id,
        iteration: (lastJob.iteration ?? 0) + 1,
      );
      if (applyJob == null || applyJob.status != JobStatus.success) return;

      final snapshot = await ProjectSnapshotBuilder.buildSnapshot(rootPath: root);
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

      final snapshotAfter = await ProjectSnapshotBuilder.buildSnapshot(rootPath: root);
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
//TODO Hook the summary job into the end of WorkflowOrchestrator.runAutoPlanCycle. Track how many full apply->update->review cycles completed (performedIterations). After the loop ends (either tasks empty or max reached), schedule a child job via manager.startJob with type JobType.gitSummary, parentId and groupId equal to the plan job id, titleSuffix like 'summary • iter <performedIterations>', and generator that calls GitSummaryService.build() using GitWorkflowContext.instance.getBaseBranchForRoot(...) and getBaseCommitForRoot(...). Ensure errors are caught and converted into a markdown explanation rather than failing the job.
//TODO Schedule the final Git Summary job at the end of WorkflowOrchestrator.runAutoPlanCycle. Implementation steps: - Track the number of fully completed apply->update->review cycles. For example: introduce `int performedIterations = 0;` and increment it after a successful review step each loop. - After the loop (regardless of stop reason), schedule a child job: ```dart final baseBranch = GitWorkflowContext.instance.getBaseBranchForRoot(root); final baseCommit = GitWorkflowContext.instance.getBaseCommitForRoot(root); final git = const GitClient(); manager.startJob( type: JobType.gitSummary, prompt: 'Git summary', generator: (_) => GitSummaryService.build( projectRoot: root, git: git, baseBranch: baseBranch, baseCommit: baseCommit, iteration: performedIterations, ), basePathSnapshot: root, titleSuffix: 'summary • iter $performedIterations', parentId: planJob.id, groupId: planJob.id, iteration: performedIterations == 0 ? null : performedIterations, ); ``` - Add imports: `git_client.dart`, `git_summary_service.dart`, and `git_workflow_context.dart` at top of file. - Ensure errors from build() are converted to a GitSummaryResult internally (already handled) so no try/catch is necessary here.

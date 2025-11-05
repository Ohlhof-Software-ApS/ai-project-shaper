import 'dart:async';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart';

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

      // 1) Apply tasks as TODOs
      final applyPrompt = 'Apply ${currentTasks.length} tasks as //TODO comments to the project.';
      Future<SimpleTextResult> applyGenerator(String _) async {
        final report = await TaskApplicator.apply(
          tasks: currentTasks,
          fileNames: currentFiles,
          rootPath: root,
        );
        final md = report.toMarkdown();
        return SimpleTextResult(fileName: 'applied_tasks_iteration_$iteration.md', content: md);
      }

      final applyJob = manager.startJob(
        type: JobType.taskApply,
        prompt: applyPrompt,
        generator: applyGenerator,
        basePathSnapshot: root,
        titleSuffix: 'apply • iter $iteration',
        parentId: planJob.id,
        groupId: groupId,
        iteration: iteration,
      );
      await _waitForCompletion(applyJob);
      if (applyJob.status == JobStatus.cancelled || applyJob.status == JobStatus.error) break;

      // 2) Build snapshot and run update
      final snapshot = await ProjectSnapshotBuilder.buildSnapshot(rootPath: root);
      final updateJob = manager.startJob(
        type: JobType.update,
        prompt: snapshot,
        generator: (p) => aiDataSource.continueCode(p),
        basePathSnapshot: root,
        titleSuffix: 'update • iter $iteration',
        parentId: planJob.id,
        groupId: groupId,
        iteration: iteration,
      );
      await _waitForCompletion(updateJob);
      if (updateJob.status == JobStatus.cancelled || updateJob.status == JobStatus.error) break;

      // 3) Review against acceptance criteria
      final snapshotAfter = await ProjectSnapshotBuilder.buildSnapshot(rootPath: root);
      final reviewJob = manager.startJob(
        type: JobType.review,
        prompt: 'Review project vs acceptance criteria',
        generator: (_) => aiDataSource.reviewImplementation(
          input: snapshotAfter,
          acceptanceCriteria: acceptanceCriteria,
        ),
        basePathSnapshot: root,
        titleSuffix: 'review • iter $iteration',
        parentId: planJob.id,
        groupId: groupId,
        iteration: iteration,
      );
      await _waitForCompletion(reviewJob);
      if (reviewJob.status != JobStatus.success) break;

      // Extract next set of tasks from review result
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
        // Prepare for next iteration
        currentTasks = nextTasks;
        currentFiles = nextFiles;
        lastTaskSet = nextSet;
      } else {
        break; // cannot proceed without structured review result
      }

      iteration += 1;
    }
  }

  Future<void> _waitForCompletion(GenerationJob job) async {
    while (true) {
      if (job.status == JobStatus.success || job.status == JobStatus.error || job.status == JobStatus.cancelled) {
        return;
      }
      await Future.delayed(const Duration(milliseconds: 250));
    }
  }
}

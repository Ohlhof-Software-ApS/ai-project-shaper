import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';
import 'package:flutter/material.dart';

/// Manages AI code generation jobs. Supports running multiple jobs in parallel.
class AiCodeJobManager extends ChangeNotifier {
  final List<GenerationJob> _jobs = <GenerationJob>[];

  List<GenerationJob> get jobs => List.unmodifiable(_jobs);

  bool get isBusy => _jobs.any((j) => j.status == JobStatus.running || j.status == JobStatus.saving);

  int get runningCount =>
      _jobs.where((j) => j.status == JobStatus.running || j.status == JobStatus.saving).length;

  /// Starts a job immediately. Multiple jobs can run in parallel.
  /// [generator] returns either a CodeResult or a CodeUpdateResult that supports saveToDisk.
  GenerationJob startJob({
    required JobType type,
    required String prompt,
    required JobGenerator generator,
    required String basePathSnapshot,
    String? titleSuffix,
    String? parentId,
    String? groupId,
    int? iteration,
    String? conversationId,
    String? conversationAnswerId,
  }) {
    final job = GenerationJob(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: type,
      prompt: prompt,
      basePathSnapshot: basePathSnapshot,
      titleSuffix: titleSuffix,
      generator: generator,
      parentId: parentId,
      groupId: groupId,
      iteration: iteration,
      conversationId: conversationId,
      conversationAnswerId: conversationAnswerId,
    );
    _jobs.insert(0, job); // newest first
    notifyListeners();

    _run(job);
    return job;
  }

  /// Re-run a previously created job with exactly the same inputs and generator.
  GenerationJob rerunJob(GenerationJob source) {
    final newJob = GenerationJob(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: source.type,
      prompt: source.prompt,
      basePathSnapshot: source.basePathSnapshot,
      titleSuffix: source.titleSuffix,
      generator: source.generator,
      parentId: source.parentId,
      groupId: source.groupId,
      iteration: source.iteration,
      conversationId: source.conversationId,
      conversationAnswerId: source.conversationAnswerId,
    );
    _jobs.insert(0, newJob);
    notifyListeners();

    _run(newJob);
    return newJob;
  }

  /// Convenience helper to rerun by job id. Returns null if not found.
  GenerationJob? rerunJobById(String id) {
    final src = _jobs.firstWhere((j) => j.id == id, orElse: () => null as GenerationJob);
    if (src == null) return null;
    return rerunJob(src);
  }

  /// Updates the result of an existing job by ID. Used for manual edits to plans etc.
  void updateJobResult(String jobId, PersistableResult newResult) {
    final idx = _jobs.indexWhere((j) => j.id == jobId);
    if (idx != -1) {
      _jobs[idx].result = newResult;
      notifyListeners();
    }
  }

  Future<void> _run(GenerationJob job) async {
    // If the job was cancelled before it even started, bail early
    if (job.isCancelled) {
      job.status = JobStatus.cancelled;
      notifyListeners();
      return;
    }

    try {
      job.status = JobStatus.running;
      job.progress = null;
      notifyListeners();

      final res = await job.generator(job.prompt);

      // If cancelled while the network call was inflight, stop here and do not persist anything.
      if (job.isCancelled) {
        job.status = JobStatus.cancelled;
        notifyListeners();
        return;
      }

      job.result = res;

      job.status = JobStatus.saving;
      notifyListeners();

      if (job.isCancelled) {
        job.status = JobStatus.cancelled;
        notifyListeners();
        return;
      }

      // --- Git branch safety & auto-commit (C2/C4) ---
      // Determine desired branch for this project root, if any.
      final String? desiredBranch = GitWorkflowContext.instance.getBranchForRoot(job.basePathSnapshot);
      GitClient? git;
      bool onBranchBefore = false;

      try {
        if (desiredBranch != null && desiredBranch.trim().isNotEmpty) {
          git = const GitClient();
          onBranchBefore =
              await GitWorkflowContext.instance.ensureOnBranch(client: git, root: job.basePathSnapshot);
          // If ensure fails, we continue and still save files, but might skip commit later.
        }
      } catch (_) {
        // Ignore failures before saving.
      }

      // Always save files regardless of git state (branch switch may fail but saving must not).

      await res.saveToDisk(basePath: job.basePathSnapshot);

      // If no branch was chosen, skip committing entirely as per spec.
      if (desiredBranch != null && desiredBranch.trim().isNotEmpty && git != null) {
        try {
          final onBranchNow =
              await GitWorkflowContext.instance.ensureOnBranch(client: git, root: job.basePathSnapshot);
          if (onBranchBefore && onBranchNow) {
            await git.run(['add', '-A'], workingDirectory: job.basePathSnapshot);
            final msg = ((res.commitMessage ?? '').trim().isNotEmpty) ? res.commitMessage!.trim() : null;
            if (msg != null) {
              await git.run(['commit', '-m', msg], workingDirectory: job.basePathSnapshot);
            }
          }
        } catch (_) {
          // Swallow git errors; do not fail the job because of git issues.
        }
      }

      if (job.isCancelled) {
        job.status = JobStatus.cancelled;
        notifyListeners();
        return;
      }

      job.status = JobStatus.success;
      job.progress = 1.0;
      notifyListeners();
    } catch (e) {
      // If we errored but the job had been cancelled meanwhile, prefer cancelled state.
      if (job.isCancelled) {
        job.status = JobStatus.cancelled;
        notifyListeners();
        return;
      }

      String? rawJson;
      int? statusCode;
      if (e is AiApiException) {
        rawJson = e.rawResponse;
        statusCode = e.statusCode;
      }

      final failedResult = FailedJobResult(
        errorMessage: e.toString(),
        statusCode: statusCode,
        rawJson: rawJson,
      );
      job.result = failedResult;

      try {
        await failedResult.saveToDisk(basePath: job.basePathSnapshot);
      } catch (_) {
        // Avoid throwing on failed persistence paths.
      }

      job.status = JobStatus.error;
      job.error = e.toString();
      notifyListeners();
    }
  }

  /// Cancels a job if it is running/queued/saving and removes it from the list.
  void removeJob(String id) {
    final idx = _jobs.indexWhere((j) => j.id == id);
    if (idx == -1) return;

    final job = _jobs[idx];

    // If still active, mark as cancelled so _run() cooperates and stops before saving.
    if (job.status == JobStatus.queued || job.status == JobStatus.running || job.status == JobStatus.saving) {
      job.isCancelled = true;
      job.status = JobStatus.cancelled;
      job.progress = null;
      job.error = null;
    }

    _jobs.removeAt(idx);
    notifyListeners();
  }

  void clearFinished() {
    _jobs.removeWhere((j) =>
        j.status == JobStatus.success || j.status == JobStatus.error || j.status == JobStatus.cancelled);
    notifyListeners();
  }
}

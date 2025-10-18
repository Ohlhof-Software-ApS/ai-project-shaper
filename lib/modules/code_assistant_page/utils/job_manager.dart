import 'dart:async';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:flutter/foundation.dart';

import 'job_models.dart';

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
    required Future<dynamic> Function(String prompt) generator,
    required String basePathSnapshot,
    String? titleSuffix,
  }) {
    final job = GenerationJob(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: type,
      prompt: prompt,
      basePathSnapshot: basePathSnapshot,
      titleSuffix: titleSuffix,
    );
    _jobs.insert(0, job); // newest first
    notifyListeners();

    unawaited(_run(job, generator));
    return job;
  }

  Future<void> _run(GenerationJob job, Future<dynamic> Function(String prompt) generator) async {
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

      final res = await generator(job.prompt);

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

      await (res as PersistableResult).saveToDisk(basePath: job.basePathSnapshot);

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

      job.status = JobStatus.error;
      job.error = e.toString();
      notifyListeners();
    }
  }

  /// Cancels a job if it is running/queued/saving and removes it from the list.
  /// If the underlying network call is in progress, we cannot abort it here,
  /// but we ensure that the result is ignored and nothing is written to disk.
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

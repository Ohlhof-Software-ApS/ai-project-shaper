//file name: lib/modules/code_assistant_page/ui/code_assistant/job_manager.dart

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'job_models.dart';

/// Manages AI code generation jobs. Supports running multiple jobs in parallel.
class AiCodeJobManager extends ChangeNotifier {
  final List<GenerationJob> _jobs = <GenerationJob>[];

  List<GenerationJob> get jobs => List.unmodifiable(_jobs);

  bool get isBusy => _jobs.any((j) => j.status == JobStatus.running || j.status == JobStatus.saving);

  int get runningCount => _jobs.where((j) => j.status == JobStatus.running || j.status == JobStatus.saving).length;

  /// Starts a job immediately. Multiple jobs can run in parallel.
  /// [generator] returns either a CodeResult or a CodeUpdateResult that supports saveToDisk.
  GenerationJob startJob({
    required JobType type,
    required String prompt,
    required Future<dynamic> Function(String prompt) generator,
    required String basePathSnapshot,
  }) {
    final job = GenerationJob(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: type,
      prompt: prompt,
      basePathSnapshot: basePathSnapshot,
    );
    _jobs.insert(0, job); // newest first
    notifyListeners();

    unawaited(_run(job, generator));
    return job;
  }

  Future<void> _run(GenerationJob job, Future<dynamic> Function(String prompt) generator) async {
    try {
      job.status = JobStatus.running;
      job.progress = null;
      notifyListeners();

      final res = await generator(job.prompt);
      job.result = res;

      job.status = JobStatus.saving;
      notifyListeners();

      // Both CodeResult and CodeUpdateResult provide saveToDisk({ basePath }).
      await (res as dynamic).saveToDisk(basePath: job.basePathSnapshot);

      job.status = JobStatus.success;
      job.progress = 1.0;
      notifyListeners();
    } catch (e) {
      job.status = JobStatus.error;
      job.error = e.toString();
      notifyListeners();
    }
  }

  void removeJob(String id) {
    _jobs.removeWhere((j) => j.id == id);
    notifyListeners();
  }

  void clearFinished() {
    _jobs.removeWhere((j) => j.status == JobStatus.success || j.status == JobStatus.error || j.status == JobStatus.cancelled);
    notifyListeners();
  }
}

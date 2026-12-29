import 'dart:async';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Manages AI jobs. Multiple jobs run in parallel.
///
/// Shaper 2.0 semantics:
/// - `job.basePathSnapshot` is the ANCHOR project root (meta-store key).
/// - Results persist META ONLY via `PersistableResult.saveToDisk(basePath)`
///   (images override this and write into the anchor project's asset area).
/// - No git, no group snapshots, no orchestration: generated code reaches
///   disk exclusively through WorkPlanService.applyWp.
/// - Every terminal transition stamps `finishedAt` (elapsed time in the tile).
class AiCodeJobManager extends ChangeNotifier {
  AiCodeJobManager._internal();

  static final AiCodeJobManager instance = AiCodeJobManager._internal();

  final List<GenerationJob> _jobs = <GenerationJob>[];

  List<GenerationJob> get jobs => List.unmodifiable(_jobs);

  bool get isBusy => _jobs.any((j) => j.status == JobStatus.running || j.status == JobStatus.saving);

  int get runningCount =>
      _jobs.where((j) => j.status == JobStatus.running || j.status == JobStatus.saving).length;

  GenerationJob? jobById(String id) {
    for (final j in _jobs) {
      if (j.id == id) return j;
    }
    return null;
  }

  /// Starts a job immediately.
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
    String? workPlanId,
    int? workPackageIndex,
    bool autoCommitEnabled = false,
    ProjectConfigSnapshot? configSnapshot,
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
      workPlanId: workPlanId,
      workPackageIndex: workPackageIndex,
      autoCommitEnabled: autoCommitEnabled,
      configSnapshot: configSnapshot,
    );

    _jobs.insert(0, job);
    notifyListeners();

    _run(job);
    return job;
  }

  /// Immediately shows a job that failed during pre-flight (config errors...).
  GenerationJob startFailedJob({
    required JobType type,
    required String prompt,
    required String basePathSnapshot,
    required String errorMessage,
  }) {
    return startJob(
      type: type,
      prompt: prompt,
      basePathSnapshot: basePathSnapshot,
      generator: (_) async => FailedJobResult(
        errorMessage: errorMessage,
        failureCategory: JobOutcomeCategory.unknownFailure.name,
      ),
    );
  }

  /// Re-runs a job with exactly the same inputs and generator.
  GenerationJob rerunJob(GenerationJob source, {ProjectConfigSnapshot? configSnapshot}) {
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
      workPlanId: source.workPlanId,
      workPackageIndex: source.workPackageIndex,
      autoCommitEnabled: source.autoCommitEnabled,
      configSnapshot: configSnapshot ?? source.configSnapshot,
    );

    _jobs.insert(0, newJob);
    notifyListeners();

    _run(newJob);
    return newJob;
  }

  GenerationJob? rerunJobById(String id) {
    final source = jobById(id);
    if (source == null) return null;
    return rerunJob(source);
  }

  /// Replaces a job's result (e.g. after the UI enriched it).
  void updateJobResult(String jobId, PersistableResult newResult) {
    final idx = _jobs.indexWhere((j) => j.id == jobId);
    if (idx != -1) {
      _jobs[idx].result = newResult;
      notifyListeners();
    }
  }

  Future<void> _run(GenerationJob job) async {
    if (job.isCancelled) {
      _markCancelled(job, reason: 'User cancelled before start');
      notifyListeners();
      return;
    }

    try {
      job.status = JobStatus.running;
      job.progress = null;
      job.outcome = null;
      job.finishedAt = null;
      notifyListeners();

      final res = await job.generator(job.prompt);

      if (job.isCancelled) {
        _markCancelled(job, reason: 'User cancelled while request was running');
        notifyListeners();
        return;
      }

      job.result = res;
      job.status = JobStatus.saving;
      notifyListeners();

      if (job.isCancelled) {
        _markCancelled(job, reason: 'User cancelled before persistence');
        notifyListeners();
        return;
      }

      await res.saveToDisk(basePath: job.basePathSnapshot);

      if (job.isCancelled) {
        _markCancelled(job, reason: 'User cancelled after persistence');
        notifyListeners();
        return;
      }

      job.status = JobStatus.success;
      job.progress = 1.0;
      job.outcome = const JobOutcomeDetails.success();
      job.finishedAt = DateTime.now();
      notifyListeners();
    } catch (e, st) {
      if (job.isCancelled) {
        _markCancelled(job, reason: 'User cancelled');
        notifyListeners();
        return;
      }

      final outcome = _buildOutcomeFromThrown(e, st);
      job.outcome = outcome;

      String? rawJson;
      int? statusCode;

      if (e is AiApiException) {
        rawJson = e.rawResponse;
        statusCode = e.statusCode > 0 ? e.statusCode : null;
      }

      final failedResult = FailedJobResult(
        errorMessage: e.toString(),
        statusCode: statusCode ?? outcome.statusCode,
        failureCategory: outcome.category.name,
        retryable: outcome.retryable,
        phase: outcome.phase,
        detailsCode: outcome.detailsCode,
        diagnostics: {
          'reasonLabel': outcome.reasonLabel,
          if ((outcome.message ?? '').trim().isNotEmpty) 'message': outcome.message,
          if (outcome.diagnostics != null) 'outcomeDiagnostics': outcome.diagnostics,
        },
        rawJson: rawJson,
      );

      job.result = failedResult;

      try {
        await failedResult.saveToDisk(basePath: job.basePathSnapshot);
      } catch (_) {
        // Never throw on failed persistence paths.
      }

      job.status = JobStatus.error;
      job.error = e.toString();
      job.finishedAt = DateTime.now();
      notifyListeners();
    }
  }

  JobOutcomeDetails _buildOutcomeFromThrown(Object error, StackTrace stackTrace) {
    if (error is AiApiException) {
      final category = _mapAiFailureCategory(error.failureCategory);
      final status = error.statusCode > 0 ? error.statusCode : null;

      return JobOutcomeDetails(
        category: category,
        terminal: true,
        retryable: error.retryable,
        statusCode: status,
        reasonLabel: _reasonLabelFromAiException(error),
        detailsCode: (error.detailsCode ?? '').trim().isEmpty ? null : error.detailsCode,
        phase: error.phase,
        message: error.message,
        diagnostics: {
          'exceptionType': error.runtimeType.toString(),
          if ((error.rawResponse ?? '').trim().isNotEmpty)
            'rawResponsePreview': _truncate(error.rawResponse!),
        },
      );
    }

    if (error is TimeoutException) {
      return JobOutcomeDetails(
        category: JobOutcomeCategory.networkFailure,
        terminal: true,
        retryable: true,
        statusCode: 408,
        reasonLabel: 'HTTP 408',
        detailsCode: 'TIMEOUT',
        phase: 'request_start',
        message: error.message,
      );
    }

    if (error is SocketException) {
      return JobOutcomeDetails(
        category: JobOutcomeCategory.networkFailure,
        terminal: true,
        retryable: true,
        reasonLabel: 'Network error',
        detailsCode: 'SOCKET_EXCEPTION',
        phase: 'request_start',
        message: error.message,
      );
    }

    if (error is http.ClientException) {
      return JobOutcomeDetails(
        category: JobOutcomeCategory.networkFailure,
        terminal: true,
        retryable: true,
        reasonLabel: 'Network client error',
        detailsCode: 'HTTP_CLIENT_EXCEPTION',
        phase: 'request_start',
        message: error.message,
      );
    }

    if (error is FormatException) {
      return JobOutcomeDetails(
        category: JobOutcomeCategory.parseFailure,
        terminal: true,
        retryable: true,
        statusCode: 200,
        reasonLabel: 'HTTP 200 - invalid JSON',
        detailsCode: 'FORMAT_EXCEPTION_PARSE',
        phase: 'response_parse',
        message: error.message,
      );
    }

    return JobOutcomeDetails(
      category: JobOutcomeCategory.unknownFailure,
      terminal: true,
      retryable: false,
      reasonLabel: 'Unknown failure',
      detailsCode: 'UNKNOWN_FAILURE',
      phase: 'request',
      message: error.toString(),
      diagnostics: {
        'exceptionType': error.runtimeType.toString(),
        'stackTrace': _truncate(stackTrace.toString()),
      },
    );
  }

  JobOutcomeCategory _mapAiFailureCategory(AiFailureCategory c) {
    switch (c) {
      case AiFailureCategory.httpFailure:
        return JobOutcomeCategory.httpFailure;
      case AiFailureCategory.parseFailure:
        return JobOutcomeCategory.parseFailure;
      case AiFailureCategory.networkFailure:
        return JobOutcomeCategory.networkFailure;
      case AiFailureCategory.unknownFailure:
        return JobOutcomeCategory.unknownFailure;
    }
  }

  String _reasonLabelFromAiException(AiApiException e) {
    if (e.failureCategory == AiFailureCategory.parseFailure && e.statusCode == 200) {
      return 'HTTP 200 - invalid JSON';
    }

    if (e.statusCode > 0) {
      return 'HTTP ${e.statusCode}';
    }

    switch (e.failureCategory) {
      case AiFailureCategory.networkFailure:
        return 'Network error';
      case AiFailureCategory.parseFailure:
        return 'Parse failure';
      case AiFailureCategory.httpFailure:
        return 'HTTP error';
      case AiFailureCategory.unknownFailure:
        return 'Unknown failure';
    }
  }

  String _truncate(String value, {int maxChars = 800}) {
    final t = value.trim();
    if (t.length <= maxChars) return t;
    return '${t.substring(0, maxChars)}...';
  }

  void _markCancelled(GenerationJob job, {String reason = 'User cancelled'}) {
    job.status = JobStatus.cancelled;
    job.progress = null;
    job.error = null;
    job.outcome = JobOutcomeDetails.userCancelled(reason: reason);
    job.finishedAt ??= DateTime.now();
  }

  /// Cancels a job if active and removes it from the list. Active siblings of
  /// the same group (artwork pipeline) are cancelled too.
  void removeJob(String id) {
    final idx = _jobs.indexWhere((j) => j.id == id);
    if (idx == -1) return;

    final job = _jobs[idx];
    final groupKey = (job.groupId ?? job.id).trim();

    if (groupKey.isNotEmpty) {
      for (final sibling in _jobs) {
        final siblingGroup = (sibling.groupId ?? sibling.id).trim();
        if (siblingGroup != groupKey) continue;
        if (!sibling.isActive) continue;

        sibling.isCancelled = true;

        _markCancelled(
          sibling,
          reason: sibling.id == job.id
              ? 'Cancelled by user'
              : 'Cancelled because grouped run was cancelled by user',
        );
      }
    }

    _jobs.removeAt(idx);
    notifyListeners();
  }

  void clearFinished() {
    _jobs.removeWhere((j) => j.isTerminal);
    notifyListeners();
  }
}

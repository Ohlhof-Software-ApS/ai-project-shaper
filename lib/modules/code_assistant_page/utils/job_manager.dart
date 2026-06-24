import 'dart:async';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/global_job_starter.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Manages AI code generation jobs. Supports running multiple jobs in parallel.
class AiCodeJobManager extends ChangeNotifier {
  AiCodeJobManager._internal();
  static final AiCodeJobManager instance = AiCodeJobManager._internal();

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
    bool autoCommitEnabled = true,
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
      autoCommitEnabled: autoCommitEnabled,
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
      autoCommitEnabled: source.autoCommitEnabled,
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
      _markCancelled(job, reason: 'User cancelled before start');
      notifyListeners();
      return;
    }

    try {
      job.status = JobStatus.running;
      job.progress = null;
      job.outcome = null;
      notifyListeners();

      final res = await job.generator(job.prompt);

      // If cancelled while the network call was inflight, stop here and do not persist anything.
      if (job.isCancelled) {
        _markCancelled(job, reason: 'User cancelled while request was running');
        notifyListeners();
        return;
      }

      job.result = res;

      job.status = JobStatus.saving;
      notifyListeners();

      if (job.isCancelled) {
        _markCancelled(job, reason: 'User cancelled before file persistence');
        notifyListeners();
        return;
      }

      List<String>? scopeFolderPaths = GlobalJobStarter.instance.getGroupScopes(job.groupId);
      if (scopeFolderPaths == null || scopeFolderPaths.isEmpty) {
        final currentScope = ProjectConfigProvider.getCurrentScopeFolderPath(job.basePathSnapshot);
        if (currentScope != null && currentScope.isNotEmpty) {
          scopeFolderPaths = [currentScope];
        } else {
          final coreAbs = await ProjectConfigProvider.getCoreProjectFolderPath(job.basePathSnapshot);
          scopeFolderPaths = [coreAbs];
        }
      }

      // --- Git branch safety and persistence ---
      final String? desiredBranch = GitWorkflowContext.instance.getBranchForRoot(job.basePathSnapshot);
      GitClient? git;
      bool onBranchBefore = false;

      try {
        if (desiredBranch != null && desiredBranch.trim().isNotEmpty) {
          git = const GitClient();
          onBranchBefore =
              await GitWorkflowContext.instance.ensureOnBranch(client: git, root: job.basePathSnapshot);
        }
      } catch (_) {
        // Ignore failures before saving.
      }

      await res.saveToDisk(basePath: job.basePathSnapshot, scopeFolderPaths: scopeFolderPaths);

      // Commit rules
      final canAttemptCommit =
          job.autoCommitEnabled && desiredBranch != null && desiredBranch.trim().isNotEmpty && git != null;

      if (canAttemptCommit) {
        try {
          final onBranchNow =
              await GitWorkflowContext.instance.ensureOnBranch(client: git!, root: job.basePathSnapshot);

          if (onBranchBefore && onBranchNow) {
            final changedFiles = await _listChangedFiles(git!, job.basePathSnapshot);

            if (changedFiles.isNotEmpty) {
              final isImageJob = job.type == JobType.imageCreate || res is ImageResult;

              // Keep normal auto-commit behavior scope-restricted for regular jobs.
              // Broad finalize commits (`git add -A` across lingering files) are
              // intentionally handled only in WorkflowOrchestrator finalize merge prep.
              bool shouldCommit = false;
              if (isImageJob) {
                shouldCommit = true;
              } else {
                shouldCommit = await _hasChangesInsideEffectiveCoreFolder(
                  rootPath: job.basePathSnapshot,
                  changedFiles: changedFiles,
                  groupId: job.groupId,
                );
              }

              if (shouldCommit) {
                final commitMessage = _resolveCommitMessage(
                  result: res,
                  isImageJob: isImageJob,
                );

                if (commitMessage != null) {
                  await git!.run(['add', '-A'], workingDirectory: job.basePathSnapshot);
                  await git!.run(['commit', '-m', commitMessage], workingDirectory: job.basePathSnapshot);
                }
              }
            }
          }
        } catch (_) {
          // Never fail the job because git commit was skipped/failed.
        }
      }

      if (job.isCancelled) {
        _markCancelled(job, reason: 'User cancelled after persistence');
        notifyListeners();
        return;
      }

      job.status = JobStatus.success;
      job.progress = 1.0;
      job.outcome = const JobOutcomeDetails.success();
      notifyListeners();
    } catch (e, st) {
      // If we errored but the job had been cancelled meanwhile, prefer cancelled state.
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
        // Avoid throwing on failed persistence paths.
      }

      job.status = JobStatus.error;
      job.error = e.toString();
      notifyListeners();
    }
  }

  Future<List<String>> _listChangedFiles(GitClient git, String rootPath) async {
    final res = await git.run(['status', '--porcelain'], workingDirectory: rootPath);
    if (!res.isSuccess) return const [];

    final out = <String>[];

    for (final rawLine in res.stdout.split('\n')) {
      final line = rawLine.trimRight();
      if (line.trim().isEmpty) continue;

      var pathPart = line.length > 3 ? line.substring(3).trim() : '';
      if (pathPart.isEmpty) continue;

      // Rename format: old -> new
      final arrowIdx = pathPart.indexOf('->');
      if (arrowIdx != -1) {
        pathPart = pathPart.substring(arrowIdx + 2).trim();
      }

      // Remove git quoting when present
      if (pathPart.startsWith('"') && pathPart.endsWith('"') && pathPart.length > 1) {
        pathPart = pathPart.substring(1, pathPart.length - 1);
      }

      final normalized = pathPart.replaceAll('\\', '/').trim();
      if (normalized.isEmpty) continue;
      out.add(normalized);
    }

    return out;
  }

  Future<bool> _hasChangesInsideEffectiveCoreFolder({
    required String rootPath,
    required List<String> changedFiles,
    String? groupId,
  }) async {
    try {
      if (groupId != null) {
        final groupScopes = GlobalJobStarter.instance.getGroupScopes(groupId);
        if (groupScopes != null && groupScopes.isNotEmpty) {
          for (final scope in groupScopes) {
            final effectiveCoreAbs = await ProjectConfigProvider.getCoreProjectFolderPath(
              rootPath,
              scopeFolderPath: scope,
            );
            final coreRelative = _toProjectRelativePath(effectiveCoreAbs, rootPath);
            final normalizedCore = _normalizeFolderPath(coreRelative);

            if (normalizedCore.isEmpty) return changedFiles.isNotEmpty;

            for (final file in changedFiles) {
              final normalizedFile = file.replaceAll('\\', '/').trim();
              if (normalizedFile == normalizedCore || normalizedFile.startsWith('$normalizedCore/')) {
                return true;
              }
            }
          }
          return false;
        }
      }

      final scopeFolderPath = ProjectConfigProvider.getCurrentScopeFolderPath(rootPath);
      final effectiveCoreAbs = await ProjectConfigProvider.getCoreProjectFolderPath(
        rootPath,
        scopeFolderPath: scopeFolderPath,
      );

      final coreRelative = _toProjectRelativePath(effectiveCoreAbs, rootPath);
      final normalizedCore = _normalizeFolderPath(coreRelative);
      if (normalizedCore.isEmpty) return changedFiles.isNotEmpty;

      for (final file in changedFiles) {
        final normalizedFile = file.replaceAll('\\', '/').trim();
        if (normalizedFile == normalizedCore || normalizedFile.startsWith('$normalizedCore/')) {
          return true;
        }
      }

      return false;
    } catch (_) {
      // Conservative fallback: if we cannot resolve scoped core boundary,
      // don't block commits for non-image jobs.
      return changedFiles.isNotEmpty;
    }
  }

  String _toProjectRelativePath(String maybeAbsolutePath, String rootPath) {
    final rootNorm = rootPath.replaceAll('\\', '/').trim();
    final pathNorm = maybeAbsolutePath.replaceAll('\\', '/').trim();

    if (pathNorm == rootNorm) return '';
    if (pathNorm.startsWith('$rootNorm/')) {
      return pathNorm.substring(rootNorm.length + 1);
    }

    return pathNorm;
  }

  String _normalizeFolderPath(String raw) {
    var v = raw.replaceAll('\\', '/').trim();
    while (v.startsWith('/')) {
      v = v.substring(1);
    }
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    return v;
  }

  bool _isPlaceholderCommitMessage(String message) {
    final trimmed = message.trim().toLowerCase();
    if (trimmed.isEmpty) return true;
    if (trimmed == kEmptyCm.toLowerCase()) return true;
    if (trimmed == 'empty commit message') return true;
    return false;
  }

  String? _resolveCommitMessage({
    required PersistableResult result,
    required bool isImageJob,
  }) {
    final raw = result.commitMessage;
    final placeholder = _isPlaceholderCommitMessage(raw);

    if (isImageJob) {
      return placeholder ? 'add newly generated images' : raw.trim();
    }

    if (placeholder) return null;
    return raw.trim();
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
      default:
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
      default:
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
  }

  /// Cancels a job if it is running/queued/saving and removes it from the list.
  ///
  /// Group cancellation propagation:
  /// - If this job belongs to a group, all active jobs in the same group are
  ///   marked cancelled (terminal, non-retryable) so downstream orchestration
  ///   can stop deterministically.
  void removeJob(String id) {
    final idx = _jobs.indexWhere((j) => j.id == id);
    if (idx == -1) return;

    final job = _jobs[idx];
    final groupKey = (job.groupId ?? job.id).trim();

    if (groupKey.isNotEmpty) {
      for (final sibling in _jobs) {
        final siblingGroup = (sibling.groupId ?? sibling.id).trim();
        if (siblingGroup != groupKey) continue;

        final isActive = sibling.status == JobStatus.queued ||
            sibling.status == JobStatus.running ||
            sibling.status == JobStatus.saving ||
            sibling.status == JobStatus.waiting;

        if (!isActive) continue;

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
    _jobs.removeWhere((j) =>
        j.status == JobStatus.success || j.status == JobStatus.error || j.status == JobStatus.cancelled);
    notifyListeners();
  }
}

import 'dart:async';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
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

    _jobs.insert(0, job);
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
    GenerationJob? source;

    for (final job in _jobs) {
      if (job.id == id) {
        source = job;
        break;
      }
    }

    if (source == null) return null;
    return rerunJob(source);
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

      final groupKey = (job.groupId ?? job.id).trim();

      List<String>? scopeFolderPaths = GlobalJobStarter.instance.getGroupScopes(groupKey);

      if (scopeFolderPaths == null || scopeFolderPaths.isEmpty) {
        final currentScope = ProjectConfigProvider.getCurrentScopeFolderPath(job.basePathSnapshot);

        if (currentScope != null && currentScope.isNotEmpty) {
          scopeFolderPaths = [currentScope];
        } else {
          final coreAbs = await ProjectConfigProvider.getCoreProjectFolderPath(
            job.basePathSnapshot,
            useOverrideCoreFolder: false,
          );
          scopeFolderPaths = [coreAbs];
        }
      }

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
        // Ignore branch check failure before saving. The job result should still persist.
      }

      await res.saveToDisk(
        basePath: job.basePathSnapshot,
        scopeFolderPaths: scopeFolderPaths,
      );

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

              bool shouldCommit = false;

              if (isImageJob) {
                shouldCommit = true;
              } else {
                shouldCommit = await _hasChangesInsideEffectiveWriteScopes(
                  rootPath: job.basePathSnapshot,
                  changedFiles: changedFiles,
                  groupId: groupKey,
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

      final arrowIdx = pathPart.indexOf('->');
      if (arrowIdx != -1) {
        pathPart = pathPart.substring(arrowIdx + 2).trim();
      }

      if (pathPart.startsWith('"') && pathPart.endsWith('"') && pathPart.length > 1) {
        pathPart = pathPart.substring(1, pathPart.length - 1);
      }

      final normalized = pathPart.replaceAll('\\', '/').trim();
      if (normalized.isEmpty) continue;

      out.add(normalized);
    }

    return out;
  }

  Future<bool> _hasChangesInsideEffectiveWriteScopes({
    required String rootPath,
    required List<String> changedFiles,
    String? groupId,
  }) async {
    try {
      final normalizedChanged = changedFiles.map((f) => f.replaceAll('\\', '/').trim()).where((f) {
        return f.isNotEmpty;
      }).toList(growable: false);

      if (normalizedChanged.isEmpty) return false;

      if ((groupId ?? '').trim().isNotEmpty) {
        final groupScopes = GlobalJobStarter.instance.getGroupScopes(groupId);

        if (groupScopes != null && groupScopes.isNotEmpty) {
          for (final scope in groupScopes) {
            final scopeRel = _scopeToProjectRelativePath(scope, rootPath);
            final normalizedScope = _normalizeFolderPath(scopeRel);

            if (normalizedScope.isEmpty) {
              return normalizedChanged.isNotEmpty;
            }

            for (final file in normalizedChanged) {
              if (file == normalizedScope || file.startsWith('$normalizedScope/')) {
                return true;
              }
            }
          }

          return false;
        }
      }

      final currentScope = ProjectConfigProvider.getCurrentScopeFolderPath(rootPath);

      if ((currentScope ?? '').trim().isNotEmpty) {
        final currentScopeRel = _scopeToProjectRelativePath(currentScope!, rootPath);
        final normalizedCurrentScope = _normalizeFolderPath(currentScopeRel);

        if (normalizedCurrentScope.isEmpty) {
          return normalizedChanged.isNotEmpty;
        }

        for (final file in normalizedChanged) {
          if (file == normalizedCurrentScope || file.startsWith('$normalizedCurrentScope/')) {
            return true;
          }
        }

        return false;
      }

      final effectiveCoreAbs = await ProjectConfigProvider.getCoreProjectFolderPath(
        rootPath,
        useOverrideCoreFolder: false,
      );

      final coreRelative = _toProjectRelativePath(effectiveCoreAbs, rootPath);
      final normalizedCore = _normalizeFolderPath(coreRelative);

      if (normalizedCore.isEmpty) return normalizedChanged.isNotEmpty;

      for (final file in normalizedChanged) {
        if (file == normalizedCore || file.startsWith('$normalizedCore/')) {
          return true;
        }
      }

      return false;
    } catch (_) {
      // Conservative fallback: if scope resolution itself fails, do not block commits.
      return changedFiles.isNotEmpty;
    }
  }

  String _scopeToProjectRelativePath(String rawScope, String rootPath) {
    var scope = rawScope.replaceAll('\\', '/').trim();
    final root = rootPath.replaceAll('\\', '/').trim();

    if (scope.isEmpty) return '';

    if (_isAbsolutePath(scope)) {
      return _toProjectRelativePath(scope, root);
    }

    while (scope.startsWith('/')) {
      scope = scope.substring(1);
    }

    return scope;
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

    while (v.endsWith('/') && v.length > 1) {
      v = v.substring(0, v.length - 1);
    }

    return v;
  }

  bool _isAbsolutePath(String p) {
    if (p.startsWith('/')) return true;
    return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(p);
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
  ///   marked cancelled so downstream orchestration can stop deterministically.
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
    _jobs.removeWhere(
      (j) => j.status == JobStatus.success || j.status == JobStatus.error || j.status == JobStatus.cancelled,
    );

    notifyListeners();
  }
}
//TODO Update `AiCodeJobManager` so every job can carry and persist with its frozen `ProjectConfigSnapshot`. Add a `configSnapshot` parameter to `startJob` and preserve it in reruns. When saving results, pass the snapshot to `PersistableResult.saveToDisk`; if a code-producing job lacks a required snapshot, fail closed with a `FailedJobResult` explaining the missing config snapshot. Remove fallback to `ProjectConfigProvider.getCurrentScopeFolderPath`, `getCoreProjectFolderPath`, or any default `lib/src` scope when deciding save scopes or git commit scope. Commit filtering must use the job/group snapshot folder list. Failure handling should persist a useful failed-job report whenever config validation, folder readability, path policy, or extension policy blocks a job.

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
///
/// WP3/WP4 semantics:
/// - job.basePathSnapshot remains the ANCHOR project root (meta-store key).
/// - Code persistence anchors at the captured snapshot's effectiveRootPath
///   (handled inside PersistableResult.saveToDisk).
/// - Auto-commit runs PER REPOSITORY for all repos registered for the anchor
///   (multi-repo orchestrations); legacy single-repo behavior is preserved.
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
      autoCommitEnabled: autoCommitEnabled,
      configSnapshot: configSnapshot,
    );

    _jobs.insert(0, job);
    notifyListeners();

    _run(job);
    return job;
  }

  /// Helper to immediately create and display a job that failed during pre-flight (e.g. config errors).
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

  /// Re-run a previously created job with exactly the same inputs and generator.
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
      autoCommitEnabled: source.autoCommitEnabled,
      configSnapshot: configSnapshot ?? source.configSnapshot,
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

      final ProjectConfigSnapshot? effectiveSnapshot =
          job.configSnapshot ?? GlobalJobStarter.instance.getGroupSnapshot(groupKey);

      final resultRequiresStrictScopes = _resultRequiresStrictScopedPersistence(res);

      if (resultRequiresStrictScopes) {
        if (effectiveSnapshot == null) {
          throw ProjectConfigException(
            'Generated code output requires a captured config snapshot, '
            'but none was available for job ${job.id}. '
            'This job will not be saved because persistence must not fall back to mutable active config state.',
          );
        }

        if (effectiveSnapshot.folderPolicies.isEmpty) {
          throw ProjectConfigException(
            'Generated code output requires a captured config snapshot with at least one folder policy, '
            'but snapshot "${effectiveSnapshot.configName}" has none.',
          );
        }
      }

      if (effectiveSnapshot != null && groupKey.isNotEmpty) {
        GlobalJobStarter.instance.registerGroupSnapshot(groupKey, effectiveSnapshot);
      }

      // WP3: write scopes only for persistence policy.
      final List<String>? writeScopeFolderPaths = effectiveSnapshot?.activeWriteFolderAbsPaths;

      if (resultRequiresStrictScopes && (writeScopeFolderPaths == null || writeScopeFolderPaths.isEmpty)) {
        throw ProjectConfigException(
          'Generated code output requires at least one WRITABLE configured folder, '
          'but snapshot "${effectiveSnapshot?.configName}" has only read-only scopes for job ${job.id}.',
        );
      }

      // WP4: repositories participating in this job's orchestration.
      final anchorRoot = job.basePathSnapshot;
      final repoRoots = _resolveParticipatingRepoRoots(anchorRoot);

      GitClient? git;
      final onBranchBeforeByRepo = <String, bool>{};

      if (repoRoots.isNotEmpty) {
        git = const GitClient();
        for (final repoRoot in repoRoots) {
          try {
            onBranchBeforeByRepo[repoRoot] =
                await GitWorkflowContext.instance.ensureOnBranch(client: git, root: repoRoot);
          } catch (_) {
            // Ignore branch check failure before saving. The job result should still persist.
            onBranchBeforeByRepo[repoRoot] = false;
          }
        }
      }

      await res.saveToDisk(
        basePath: anchorRoot,
        scopeFolderPaths: writeScopeFolderPaths,
        configSnapshot: effectiveSnapshot,
      );

      final canAttemptCommit = job.autoCommitEnabled && git != null && repoRoots.isNotEmpty;

      if (canAttemptCommit) {
        final isImageJob = job.type == JobType.imageCreate || res is ImageResult;

        for (final repoRoot in repoRoots) {
          try {
            if (onBranchBeforeByRepo[repoRoot] != true) continue;

            final onBranchNow =
                await GitWorkflowContext.instance.ensureOnBranch(client: git!, root: repoRoot);
            if (!onBranchNow) continue;

            final changedFiles = await _listChangedFiles(git, repoRoot);
            if (changedFiles.isEmpty) continue;

            bool shouldCommit = false;

            if (isImageJob) {
              // Images always land inside the anchor project; commit only its repo.
              shouldCommit = _isPathInsideRoot(repoRoot, anchorRoot);
            } else {
              shouldCommit = await _hasRepoWriteScopedChanges(
                repoRoot: repoRoot,
                anchorRoot: anchorRoot,
                changedFiles: changedFiles,
                groupId: groupKey,
                configSnapshot: effectiveSnapshot,
              );
            }

            if (shouldCommit) {
              final commitMessage = _resolveCommitMessage(
                result: res,
                isImageJob: isImageJob,
              );

              if (commitMessage != null) {
                await git.run(['add', '-A'], workingDirectory: repoRoot);
                await git.run(['commit', '-m', commitMessage], workingDirectory: repoRoot);
              }
            }
          } catch (_) {
            // Never fail the job because a git commit was skipped/failed in one repo.
          }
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

  /// WP4: resolves the repositories participating in this job's orchestration.
  /// - Multi-repo orchestrations register their repo set per anchor root.
  /// - Legacy flows registered branch info directly under the anchor root.
  /// - No branch context at all => no git side effects (empty list).
  List<String> _resolveParticipatingRepoRoots(String anchorRoot) {
    final registered = GitWorkflowContext.instance.getRepoRootsForAnchor(anchorRoot);
    if (registered.isNotEmpty) return registered;

    final legacyBranch = GitWorkflowContext.instance.getBranchForRoot(anchorRoot);
    if ((legacyBranch ?? '').trim().isNotEmpty) {
      return <String>[anchorRoot];
    }

    return const <String>[];
  }

  bool _resultRequiresStrictScopedPersistence(PersistableResult result) {
    final files = result.filesToPersistWithRaw();

    for (final path in files.keys) {
      if (result.shouldPersistUsingStrictSelectedScopes(path)) {
        return true;
      }
    }

    return false;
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

  /// WP4: maps repo-relative changed files to EFFECTIVE-ROOT-relative paths and
  /// checks them against the snapshot's WRITE policies only.
  Future<bool> _hasRepoWriteScopedChanges({
    required String repoRoot,
    required String anchorRoot,
    required List<String> changedFiles,
    String? groupId,
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    try {
      final snapshot = configSnapshot ??
          ((groupId ?? '').trim().isEmpty ? null : GlobalJobStarter.instance.getGroupSnapshot(groupId!)) ??
          await ProjectConfigProvider.resolveActiveConfigSnapshot(anchorRoot);

      if (snapshot.folderPolicies.isEmpty) return false;

      final effRoot = _normalizePath(snapshot.effectiveRootPath);
      final repo = _normalizePath(repoRoot);

      for (final raw in changedFiles) {
        final file = raw.replaceAll('\\', '/').trim();
        if (file.isEmpty) continue;

        final abs = '$repo/$file';

        String effRel;
        if (abs == effRoot) {
          continue;
        } else if (abs.startsWith('$effRoot/')) {
          effRel = abs.substring(effRoot.length + 1);
        } else {
          // Changed file lives outside the effective root; never in scope.
          continue;
        }

        final policy = snapshot.matchingFolderPolicyForRelativePath(effRel);
        if (policy != null && !policy.isReadOnly) {
          return true;
        }
      }

      return false;
    } catch (_) {
      // Scope/config resolution failure should not create a permissive commit path.
      return false;
    }
  }

  bool _isPathInsideRoot(String rootPath, String path) {
    final root = _normalizePath(rootPath);
    final p = _normalizePath(path);
    return p == root || p.startsWith('$root/');
  }

  String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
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
    _jobs.removeWhere((j) =>
        j.status == JobStatus.success || j.status == JobStatus.error || j.status == JobStatus.cancelled);

    notifyListeners();
  }
}

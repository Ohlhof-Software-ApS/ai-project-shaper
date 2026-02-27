import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/screenshot_review_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/qa_agentic_settings.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/global_job_starter.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/qa_agentic_report_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/qa_runtime_install_report.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/qa_runtime_installer.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';

/// Orchestrates QA flows: update loop, execution loop, and the new agentic flow.
class QaWorkflowOrchestrator {
  final AiCodeJobManager manager;
  final AiDataSource aiDataSource;
  final String rootPath;
  final GitClient _git = const GitClient();

  static const String kTargetDeviceId = '00008101-001224903C46001E';
  static const String kTargetDeviceName = 'iPhone 12 Mini';

  QaWorkflowOrchestrator({required this.manager, required this.aiDataSource, required this.rootPath});

  // --- QA Update Loop ---
  Future<void> runUpdateLoop(GenerationJob parentJob) async {
    final branchInfo = await _initializeGitBranch(prefix: 'qa-update');
    final qaBranch = branchInfo.workingBranch;
    final integrationBranch = branchInfo.integrationBranch;

    if (qaBranch == null) {
      print('Failed to initialize QA Update branch. Aborting.');
      return;
    }

    final updateLog = StringBuffer();
    updateLog.writeln('# QA Update Session Log');
    updateLog.writeln('Date: ${DateTime.now()}');

    bool cancelled = false;

    try {
      cancelled = await _runImprovementLoop(parentJob, qaBranch, updateLog);

      if (cancelled) {
        updateLog.writeln('\nFlow cancelled by user. Summary closure was triggered.');
      }

      final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
      final reverseTimestamp = _reverseString(ts);
      final summaryFileName = 'qa_update_summary_$reverseTimestamp.md';

      final summaryJob = await _startWithPolicyRetries(
        parentJob: parentJob,
        type: JobType.generic,
        prompt: 'Summarize QA Update Session',
        generator: (_) async {
          return aiDataSource.summarizeQaUpdate(updateLog.toString(), desiredFileName: summaryFileName);
        },
        basePath: rootPath,
        titleSuffix: 'qa update report',
        parentId: parentJob.id,
        groupId: parentJob.id,
      );

      if (summaryJob == null || summaryJob.status != JobStatus.success) {
        return;
      }

      if (!cancelled) {
        await _gitCommit(qaBranch, 'QA: Update Summary');
        if (integrationBranch != null) {
          await _mergeBack(qaBranch, integrationBranch);
        }
      }
    } catch (e) {
      print('QA Update Flow Error: $e');
      if (integrationBranch != null) {
        await _git.run(['checkout', integrationBranch], workingDirectory: rootPath);
      }
    }
  }

  // --- QA Execution Loop ---
  Future<void> runExecutionLoop(GenerationJob parentJob) async {
    final branchInfo = await _initializeGitBranch(prefix: 'qa-run');
    final qaBranch = branchInfo.workingBranch;
    final integrationBranch = branchInfo.integrationBranch;

    if (qaBranch == null) {
      print('Failed to initialize QA Execution branch. Aborting.');
      return;
    }

    String executionLog = '';
    bool cancelled = false;

    try {
      final sessionTimestamp = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());

      if (_isFlowCancelled(parentJob)) {
        cancelled = true;
      } else {
        await _ensureTestDriverExists(parentJob, sessionTimestamp);
      }

      if (!cancelled) {
        executionLog = await _runTestsAndReviewScreenshots(parentJob, sessionTimestamp);
      }

      if (_isFlowCancelled(parentJob)) {
        cancelled = true;
      }

      final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
      final reverseTimestamp = _reverseString(ts);
      final summaryFileName = 'qa_execution_summary_$reverseTimestamp.md';

      final summaryPayload = cancelled
          ? 'QA execution flow cancelled by user before completion.\n\nPartial log:\n$executionLog'
          : executionLog;

      final summaryJob = await _startWithPolicyRetries(
        parentJob: parentJob,
        type: JobType.generic,
        prompt: 'Summarize QA Execution Session',
        generator: (_) async {
          return aiDataSource.summarizeQa(summaryPayload, desiredFileName: summaryFileName);
        },
        basePath: rootPath,
        titleSuffix: 'qa exec report',
        parentId: parentJob.id,
        groupId: parentJob.id,
      );

      if (summaryJob == null || summaryJob.status != JobStatus.success) {
        return;
      }

      if (!cancelled) {
        await _gitCommit(qaBranch, 'QA: Execution Summary');
        if (integrationBranch != null) {
          await _mergeBack(qaBranch, integrationBranch);
        }
      }
    } catch (e) {
      print('QA Execution Flow Error: $e');
      if (integrationBranch != null) {
        await _git.run(['checkout', integrationBranch], workingDirectory: rootPath);
      }
    }
  }

  // --- Agentic QA Flow ---
  Future<void> runAgenticQaFlow(
    GenerationJob parentJob, {
    bool autoFix = false,
    String? scenario,
    String? goal,
    QaAgenticSettings? runtimeSettings,
    void Function(String phase, String message)? onPhaseUpdate,
  }) async {
    _emitPhase(onPhaseUpdate, 'init', 'Preparing agentic QA branch.');

    final branchInfo = await _initializeGitBranch(prefix: 'qa-agentic');
    final qaBranch = branchInfo.workingBranch;
    final integrationBranch = branchInfo.integrationBranch;

    if (qaBranch == null) {
      _emitPhase(onPhaseUpdate, 'error', 'Failed to initialize Agentic QA branch.');
      print('Failed to initialize Agentic QA branch. Aborting.');
      return;
    }

    _emitPhase(onPhaseUpdate, 'branch_ready', 'Using working branch: $qaBranch');

    if (!await _isFlutterTargetProject()) {
      final msg = 'Target project is not a Flutter project (missing pubspec.yaml). Agentic QA aborted.';
      _emitPhase(onPhaseUpdate, 'error', msg);
      print(msg);
      return;
    }

    final resolvedRuntimeSettings = (runtimeSettings ?? const QaAgenticSettings()).normalized();

    try {
      if (_isFlowCancelled(parentJob)) {
        _emitPhase(onPhaseUpdate, 'done', 'Agentic QA cancelled before install.');
        await _persistCancellationClosure(parentJob, flowName: 'agentic');
        return;
      }

      _emitPhase(onPhaseUpdate, 'install_start', 'Installing QA runtime templates.');

      final installJob = await _startWithPolicyRetries(
        parentJob: parentJob,
        type: JobType.taskApply,
        prompt: 'Install QA runtime templates into target project',
        generator: (_) async {
          final installer = QaRuntimeInstaller(templateProjectRoot: kAiShaperProjectRootPath);
          final report = await installer.installRuntime(targetProjectRoot: rootPath);
          return QaRuntimeInstallResult(
            report: report,
            commitMessage: 'Install QA runtime templates',
          );
        },
        basePath: rootPath,
        titleSuffix: 'runtime install',
        parentId: parentJob.id,
        groupId: parentJob.id,
      );

      if (installJob == null || installJob.status != JobStatus.success) {
        _emitPhase(onPhaseUpdate, 'install_failed', 'Runtime template install failed/cancelled.');
        if (_isFlowCancelled(parentJob)) {
          await _persistCancellationClosure(parentJob, flowName: 'agentic');
        }
        return;
      }

      _emitPhase(onPhaseUpdate, 'install_done', 'Runtime templates installed.');
      await _gitCommit(qaBranch, 'QA: Runtime Installer');

      if (_isFlowCancelled(parentJob)) {
        _emitPhase(onPhaseUpdate, 'done', 'Agentic QA cancelled after install.');
        await _persistCancellationClosure(parentJob, flowName: 'agentic');
        return;
      }

      final sessionId = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
      _emitPhase(onPhaseUpdate, 'run_start', 'Starting exploratory runtime (session: $sessionId).');

      final runJob = await _startWithPolicyRetries(
        parentJob: parentJob,
        type: JobType.qaRun,
        prompt: 'Run agentic exploratory QA',
        generator: (_) => _executeAgenticRun(
          sessionId: sessionId,
          scenario: scenario,
          goal: goal,
          autoFixEnabled: autoFix,
          runtimeSettings: resolvedRuntimeSettings,
        ),
        basePath: rootPath,
        titleSuffix: 'agentic exploratory',
        parentId: parentJob.id,
        groupId: parentJob.id,
      );

      if (runJob == null || runJob.status != JobStatus.success) {
        if (_isFlowCancelled(parentJob)) {
          _emitPhase(onPhaseUpdate, 'done', 'Agentic QA cancelled during exploratory run.');
          await _persistCancellationClosure(parentJob, flowName: 'agentic');
        }
        return;
      }

      QaAgenticRunReport? report;
      if (runJob.result is QaAgenticReportResult) {
        report = (runJob.result as QaAgenticReportResult).report;

        _emitPhase(onPhaseUpdate, 'run_done',
            report.passed ? 'Exploratory run passed.' : 'Exploratory run reported issues.');
        _emitPhase(onPhaseUpdate, 'report_start', 'Persisting agentic QA summary artifacts.');

        final reportJob = await _startWithPolicyRetries(
          parentJob: parentJob,
          type: JobType.gitSummary,
          prompt: 'Persist compact agentic QA summary',
          generator: (_) async {
            return SimpleTextResult(
              fileName: '$kPlanningMetaDir/qa_agentic_${report!.metadata.sessionId}/summary.md',
              content: report.toMarkdown(),
              commitMessage: 'Agentic QA summary',
            );
          },
          basePath: rootPath,
          titleSuffix: 'agentic report',
          parentId: parentJob.id,
          groupId: parentJob.id,
        );

        if (reportJob == null || reportJob.status != JobStatus.success) {
          if (_isFlowCancelled(parentJob)) {
            await _persistCancellationClosure(parentJob, flowName: 'agentic');
          }
          return;
        }

        _emitPhase(onPhaseUpdate, 'report_done', 'Agentic QA summary persisted.');
      }

      if (_isFlowCancelled(parentJob)) {
        _emitPhase(onPhaseUpdate, 'done', 'Agentic QA cancelled after reporting.');
        await _persistCancellationClosure(parentJob, flowName: 'agentic');
        return;
      }

      if (autoFix && report != null && report.autoFixTrigger.shouldTrigger) {
        _emitPhase(onPhaseUpdate, 'autofix_start', 'Auto-fix trigger detected. Running QA update loop.');

        final triggerJob = await _startWithPolicyRetries(
          parentJob: parentJob,
          type: JobType.qaUpdate,
          prompt: 'Agentic QA failures detected. Triggering auto-fix orchestration.',
          generator: (_) async {
            return SimpleTextResult(
              fileName: '$kPlanningMetaDir/qa_agentic_${report!.metadata.sessionId}/auto_fix_trigger.md',
              content: report.autoFixTrigger.toJson().toString(),
              commitMessage: 'Agentic QA auto-fix trigger',
            );
          },
          basePath: rootPath,
          titleSuffix: 'auto-fix trigger',
          parentId: parentJob.id,
          groupId: parentJob.id,
        );

        if (triggerJob == null || triggerJob.status != JobStatus.success) {
          if (_isFlowCancelled(parentJob)) {
            await _persistCancellationClosure(parentJob, flowName: 'agentic');
          }
          return;
        }

        final autoFixLog = StringBuffer()
          ..writeln('# Agentic QA Auto-fix')
          ..writeln('Triggered: ${DateTime.now()}')
          ..writeln('Reason: ${report.autoFixTrigger.reason}')
          ..writeln()
          ..writeln('Suspected causes:')
          ..writeln(report.suspectedCauses.map((e) => '- $e').join('\n'));

        final cancelled = await _runImprovementLoop(parentJob, qaBranch, autoFixLog);
        if (cancelled) {
          await _persistCancellationClosure(parentJob, flowName: 'agentic_autofix');
          return;
        }

        _emitPhase(onPhaseUpdate, 'autofix_done', 'Auto-fix loop completed.');
      }

      await _gitCommit(qaBranch, 'QA: Agentic exploratory run artifacts');
      if (integrationBranch != null && !_isFlowCancelled(parentJob)) {
        _emitPhase(onPhaseUpdate, 'merge_start', 'Merging results into $integrationBranch');
        await _mergeBack(qaBranch, integrationBranch);
      }

      _emitPhase(onPhaseUpdate, 'done', 'Agentic QA flow completed.');
    } catch (e) {
      _emitPhase(onPhaseUpdate, 'error', 'Agentic QA flow failed: $e');
      print('Agentic QA flow failed: $e');
      if (integrationBranch != null) {
        await _git.run(['checkout', integrationBranch], workingDirectory: rootPath);
      }
    }
  }

  Future<QaAgenticReportResult> _executeAgenticRun({
    required String sessionId,
    String? scenario,
    String? goal,
    required bool autoFixEnabled,
    required QaAgenticSettings runtimeSettings,
  }) async {
    final startedAt = DateTime.now();
    final timeline = <QaAgenticTimelineEvent>[];
    final reviews = <QaAgenticScreenshotReview>[];
    final suspectedCauses = <String>[];
    final rawLog = StringBuffer();

    final capturedScreenshotsByName = <String, Map<String, dynamic>>{};
    final reviewsByKey = <String, QaAgenticScreenshotReview>{};

    final driverFile = File('$rootPath/$kQaRuntimeDriverTargetRelativePath');
    final targetFile = File('$rootPath/$kQaRuntimeExploratoryTestTargetRelativePath');

    if (!await driverFile.exists() || !await targetFile.exists()) {
      if (!await driverFile.exists()) {
        suspectedCauses.add('Missing driver file: ${driverFile.path}');
      }
      if (!await targetFile.exists()) {
        suspectedCauses.add('Missing exploratory test file: ${targetFile.path}');
      }

      final metadata = QaAgenticRunMetadata(
        sessionId: sessionId,
        targetRoot: rootPath,
        scenario: (scenario ?? '').trim(),
        goal: (goal ?? '').trim(),
        deviceId: kTargetDeviceId,
        deviceName: kTargetDeviceName,
        startedAt: startedAt,
        finishedAt: DateTime.now(),
        exitCode: 1,
      );

      final report = QaAgenticReportBuilder.build(
        metadata: metadata,
        passed: false,
        timeline: timeline,
        screenshotReviews: reviews,
        suspectedCauses: suspectedCauses,
        autoFixTrigger: QaAutoFixTriggerPayload(
          shouldTrigger: autoFixEnabled,
          reason: 'Runtime files missing before run.',
          payload: {
            'driverPath': driverFile.path,
            'targetPath': targetFile.path,
            'sessionId': sessionId,
          },
        ),
      );

      return QaAgenticReportBuilder.toResult(
        report: report,
        rawExecutionLog: rawLog.toString(),
        commitMessage: 'Agentic QA failed (missing runtime files)',
      );
    }

    final useFvm = await Directory('$rootPath/.fvm').exists();
    final executable = useFvm ? 'fvm' : 'flutter';

    final args = <String>[
      if (useFvm) 'flutter',
      'drive',
      '-d',
      kTargetDeviceId,
      '--driver=${driverFile.path}',
      '--target=${targetFile.path}',
      ..._buildRuntimeDefineArgs(
        sessionId: sessionId,
        scenario: (scenario ?? '').trim(),
        goal: (goal ?? '').trim(),
        settings: runtimeSettings,
      ),
    ];

    final redactedArgs = args.map(_redactSensitiveArg).toList(growable: false);

    timeline.add(QaAgenticTimelineEvent(
      timestamp: DateTime.now(),
      type: 'run_start',
      message: 'Starting exploratory runtime',
      data: {
        'sessionId': sessionId,
        'executable': executable,
        'args': redactedArgs,
      },
    ));

    final process = await Process.start(
      executable,
      args,
      workingDirectory: rootPath,
      runInShell: true,
    );

    void handleLine(String line, {required bool isStdErr}) {
      rawLog.writeln(isStdErr ? '[STDERR] $line' : line);

      final markerEvent = _tryParseMarkerJson(line, kQaRuntimeEventMarker);
      if (markerEvent != null) {
        timeline.add(QaAgenticTimelineEvent(
          timestamp: DateTime.now(),
          type: markerEvent['type']?.toString() ?? 'runtime_event',
          message: markerEvent['message']?.toString() ?? 'runtime event',
          data: Map<String, dynamic>.from(markerEvent),
        ));

        final eventType = (markerEvent['type'] ?? '').toString().toLowerCase().trim();
        if (eventType == 'screenshot_review') {
          final parsed = _parseRuntimeScreenshotReviewEvent(
            event: markerEvent,
            capturedScreenshotsByName: capturedScreenshotsByName,
            defaultSessionId: sessionId,
          );
          if (parsed != null) {
            reviewsByKey[parsed.key] = parsed.review;
          }
        }
      }

      final markerReport = _tryParseMarkerJson(line, kQaRuntimeReportMarker);
      if (markerReport != null) {
        timeline.add(QaAgenticTimelineEvent(
          timestamp: DateTime.now(),
          type: 'runtime_report',
          message: 'Runtime report marker emitted',
          data: markerReport,
        ));
      }

      final screenshotPayload = _tryParseMarkerJson(line, kQaRuntimeScreenshotMarker);
      if (screenshotPayload != null) {
        final path = (screenshotPayload['path'] ?? '').toString().trim();
        final name = (screenshotPayload['name'] ?? '').toString().trim();
        final payloadSession = (screenshotPayload['sessionId'] ?? '').toString().trim();
        final reviewInstruction = _extractReviewInstruction(screenshotPayload['args']);

        if (payloadSession.isNotEmpty && payloadSession != sessionId) {
          timeline.add(QaAgenticTimelineEvent(
            timestamp: DateTime.now(),
            type: 'session_mismatch',
            message: 'Screenshot payload session mismatch',
            data: {
              'expected': sessionId,
              'actual': payloadSession,
              'path': path,
              'name': name,
            },
          ));
        }

        if (name.isNotEmpty) {
          capturedScreenshotsByName[name] = {
            'path': path,
            'reviewInstruction': reviewInstruction,
            'sessionId': payloadSession.isEmpty ? sessionId : payloadSession,
          };
        }

        timeline.add(QaAgenticTimelineEvent(
          timestamp: DateTime.now(),
          type: 'screenshot_saved',
          message: 'Runtime screenshot persisted by driver',
          data: {
            'sessionId': payloadSession.isEmpty ? sessionId : payloadSession,
            'path': path,
            'name': name,
          },
        ));
      }

      if (isStdErr && line.trim().isNotEmpty) {
        timeline.add(QaAgenticTimelineEvent(
          timestamp: DateTime.now(),
          type: 'stderr',
          message: line,
        ));
      }
    }

    final stdoutFuture = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .forEach((line) => handleLine(line, isStdErr: false));

    final stderrFuture = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .forEach((line) => handleLine(line, isStdErr: true));

    final exitCode = await process.exitCode;
    await Future.wait([stdoutFuture, stderrFuture]);

    if (reviewsByKey.isNotEmpty) {
      reviews.addAll(reviewsByKey.values);
    }

    final hasFailedReview = reviews.any((r) => r.passed == false);
    final explicitBugFinish = timeline.any((e) => e.type == 'finish_bug');
    final passed = exitCode == 0 && !hasFailedReview && !explicitBugFinish;

    if (!passed) {
      if (exitCode != 0) {
        suspectedCauses.add('Process exit code was $exitCode');
      }
      for (final r in reviews.where((e) => e.passed == false)) {
        if (r.summary.trim().isNotEmpty) {
          suspectedCauses.add('Screenshot fail ${r.path}: ${r.summary}');
        } else if ((r.errorMessage ?? '').isNotEmpty) {
          suspectedCauses.add('Screenshot review error ${r.path}: ${r.errorMessage}');
        }
      }
      if (explicitBugFinish) {
        suspectedCauses.add('Runtime loop emitted explicit finish_bug event.');
      }
      if (suspectedCauses.isEmpty) {
        suspectedCauses.add('Unknown failure condition in agentic run.');
      }
    }

    final autoFixTrigger = QaAutoFixTriggerPayload(
      shouldTrigger: autoFixEnabled && !passed,
      reason: passed ? 'Run passed. Auto-fix not required.' : 'Exploratory run detected failures.',
      payload: {
        'sessionId': sessionId,
        'exitCode': exitCode,
        'failedReviewCount': reviews.where((e) => e.passed == false).length,
        'scenario': scenario,
        'goal': goal,
      },
    );

    final metadata = QaAgenticRunMetadata(
      sessionId: sessionId,
      targetRoot: rootPath,
      scenario: (scenario ?? '').trim(),
      goal: (goal ?? '').trim(),
      deviceId: kTargetDeviceId,
      deviceName: kTargetDeviceName,
      startedAt: startedAt,
      finishedAt: DateTime.now(),
      exitCode: exitCode,
    );

    final report = QaAgenticReportBuilder.build(
      metadata: metadata,
      passed: passed,
      timeline: timeline,
      screenshotReviews: reviews,
      suspectedCauses: suspectedCauses,
      autoFixTrigger: autoFixTrigger,
    );

    return QaAgenticReportBuilder.toResult(
      report: report,
      rawExecutionLog: rawLog.toString(),
      commitMessage: passed ? 'Agentic QA passed' : 'Agentic QA found issues',
    );
  }

  _ParsedRuntimeScreenshotReview? _parseRuntimeScreenshotReviewEvent({
    required Map<String, dynamic> event,
    required Map<String, Map<String, dynamic>> capturedScreenshotsByName,
    required String defaultSessionId,
  }) {
    final name = (event['name'] ?? '').toString().trim();
    final linked = name.isNotEmpty ? capturedScreenshotsByName[name] : null;

    final path = ((event['path'] ?? linked?['path'] ?? '')).toString().trim();
    final reviewInstruction =
        ((event['reviewInstruction'] ?? linked?['reviewInstruction'] ?? '')).toString().trim();

    final score = _parseIntLike(event['score']);
    final passed = _parseBoolLike(event['passed']) ??
        ((_parseIntLike(event['passed_int']) ?? -1) == 1 ? true : null);

    var summary = (event['summary'] ?? '').toString().trim();
    var errorMessage = (event['errorMessage'] ?? '').toString().trim();

    final parseError = event['parse_error'] == true;
    final parseMessage = (event['parse_message'] ?? '').toString().trim();

    if (parseError && parseMessage.isNotEmpty && errorMessage.isEmpty) {
      errorMessage = parseMessage;
    }

    if (summary.isEmpty && errorMessage.isNotEmpty) {
      summary = 'Runtime screenshot review failed.';
    }

    final review = QaAgenticScreenshotReview(
      path: path,
      reviewInstruction: reviewInstruction,
      score: score,
      passed: passed,
      summary: summary.isEmpty ? 'No runtime screenshot review summary provided.' : summary,
      errorMessage: errorMessage.isEmpty ? null : errorMessage,
    );

    final key = name.isNotEmpty
        ? name
        : (path.isNotEmpty
            ? path
            : 'review_${defaultSessionId}_${DateTime.now().microsecondsSinceEpoch}');

    return _ParsedRuntimeScreenshotReview(key: key, review: review);
  }

  bool? _parseBoolLike(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value.toInt() == 1;
    if (value is String) {
      final lower = value.trim().toLowerCase();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    return null;
  }

  int? _parseIntLike(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  String _extractReviewInstruction(dynamic args) {
    if (args is Map) {
      final map = Map<String, dynamic>.from(args);
      final direct = (map['review_instruction'] ?? '').toString().trim();
      if (direct.isNotEmpty) return direct;
      return jsonEncode(map);
    }
    if (args is String) {
      final trimmed = args.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return 'Review screenshot against intended current step state.';
  }

  Map<String, dynamic>? _tryParseMarkerJson(String line, String marker) {
    final idx = line.indexOf(marker);
    if (idx < 0) return null;

    final jsonPart = line.substring(idx + marker.length).trim();
    if (jsonPart.isEmpty) return null;

    try {
      final decoded = jsonDecode(jsonPart);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (_) {}
    return null;
  }

  String _sanitizeDefineValue(String input) {
    return input.replaceAll('\n', ' ').replaceAll('\r', ' ').trim();
  }

  String _redactSensitiveArg(String arg) {
    if (arg.startsWith('--dart-define=AI_SHAPER_QA_OPENAI_API_KEY=')) {
      return '--dart-define=AI_SHAPER_QA_OPENAI_API_KEY=[REDACTED]';
    }
    if (arg.startsWith('--dart-define=AI_SHAPER_QA_GEMINI_API_KEY=')) {
      return '--dart-define=AI_SHAPER_QA_GEMINI_API_KEY=[REDACTED]';
    }
    return arg;
  }

  String? _knownApiKeyOrNull(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    if (value == kUnknown) return null;
    return value;
  }

  List<String> _buildRuntimeDefineArgs({
    required String sessionId,
    required String scenario,
    required String goal,
    required QaAgenticSettings settings,
  }) {
    final defineMap = settings.toRuntimeDefineMap(
      sessionId: sessionId,
      scenario: scenario,
      goal: goal,
      openAiApiKey: _knownApiKeyOrNull(kOpenAiApiKey),
      geminiApiKey: _knownApiKeyOrNull(kGeminiApiKey),
    );

    final args = <String>[];
    for (final entry in defineMap.entries) {
      final value = _sanitizeDefineValue(entry.value);
      args.add('--dart-define=${entry.key}=$value');
    }
    return args;
  }

  Future<bool> _isFlutterTargetProject() async {
    final pubspec = File('$rootPath/pubspec.yaml');
    return pubspec.exists();
  }

  Future<GitBranchInfo> _initializeGitBranch({required String prefix}) async {
    String base = 'dev';

    final devCheck = await _git.run(['branch', '--list', 'dev'], workingDirectory: rootPath);
    final devExists = devCheck.isSuccess && devCheck.stdout.trim().isNotEmpty;

    if (!devExists) {
      final currentBranchRes =
          await _git.run(['rev-parse', '--abbrev-ref', 'HEAD'], workingDirectory: rootPath);
      if (currentBranchRes.isSuccess) {
        final current = currentBranchRes.stdout.trim();
        if (current != 'HEAD') base = current;
      }

      final ctxIntegration = GitWorkflowContext.instance.getIntegrationBranchForRoot(rootPath);
      if (ctxIntegration != null) base = ctxIntegration;
    }

    final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
    final qaBranch = 'ai/$prefix-$ts';

    final checkoutBase = await _git.run(['checkout', base], workingDirectory: rootPath);
    if (!checkoutBase.isSuccess) {
      print('Failed to checkout base branch $base: ${checkoutBase.stderr}');
      return GitBranchInfo();
    }

    final createRes = await _git.run(['checkout', '-b', qaBranch], workingDirectory: rootPath);

    if (!createRes.isSuccess) {
      print('Git branch creation failed: ${createRes.stderr}');
      return GitBranchInfo();
    }

    GitWorkflowContext.instance.setBranchForRoot(rootPath, qaBranch);
    GitWorkflowContext.instance.setIntegrationBranchForRoot(rootPath, base);

    return GitBranchInfo(workingBranch: qaBranch, integrationBranch: base);
  }

  Future<bool> _runImprovementLoop(GenerationJob parentJob, String branchName, StringBuffer log) async {
    const maxIterations = 10;
    await ProjectConfigProvider.setCurrentForRoot(rootPath);
    final qaInstructions = ProjectConfigProvider.currentQaInstructions.join('\n');

    if (_isFlowCancelled(parentJob)) {
      return true;
    }

    final initialSnapshotContext = await ProjectSnapshotBuilder.buildProjectSnapshotContext(rootPath: rootPath);

    final planJob = await _startWithPolicyRetries(
      parentJob: parentJob,
      type: JobType.plan,
      prompt: 'Plan QA updates based on QA instructions.',
      generator: (_) => aiDataSource.planQaUpdates(
        'Create a QA update plan from attached project/test context.',
        qaInstructions,
        projectSnapshotContext: initialSnapshotContext,
      ),
      basePath: rootPath,
      titleSuffix: 'qa plan',
      parentId: parentJob.id,
      groupId: parentJob.id,
      iteration: 0,
    );

    if (planJob == null || planJob.status != JobStatus.success || planJob.result is! CodePlanResult) {
      print('QA Planning job failed/cancelled or invalid result. Stopping loop.');
      return _isFlowCancelled(parentJob);
    }

    final plan = planJob.result as CodePlanResult;
    final acceptanceCriteria = plan.acceptanceCriteria.join('\n');
    log.writeln('QA Plan generated. ACs defined. Initial tasks: ${plan.tasks.length}');

    if (plan.tasks.isNotEmpty) {
      final cancelled = await _applyAndImplement(
          parentJob, branchName, log, plan.tasks, plan.fileNameToAddTheTaskTo, 0);
      if (cancelled) return true;
    } else {
      log.writeln('QA Plan found no initial tasks required.');
    }

    for (int i = 1; i <= maxIterations; i++) {
      if (_isFlowCancelled(parentJob)) {
        return true;
      }

      final reviewSnapshotContext = await ProjectSnapshotBuilder.buildProjectSnapshotContext(rootPath: rootPath);

      final reviewJob = await _startWithPolicyRetries(
        parentJob: parentJob,
        type: JobType.review,
        prompt: 'Review test implementation against Acceptance Criteria (Iter $i).',
        generator: (_) => aiDataSource.reviewTestImplementation(
          'Review current tests against ACs using attached project/test context.',
          acceptanceCriteria,
          projectSnapshotContext: reviewSnapshotContext,
        ),
        basePath: rootPath,
        titleSuffix: 'qa review $i',
        parentId: parentJob.id,
        groupId: parentJob.id,
        iteration: i,
      );

      if (reviewJob == null || reviewJob.status != JobStatus.success || reviewJob.result is! CodePlanResult) {
        print('Review job failed/cancelled or invalid result. Stopping loop.');
        return _isFlowCancelled(parentJob);
      }

      final reviewResult = reviewJob.result as CodePlanResult;
      if (reviewResult.tasks.isEmpty) {
        print('QA Review passed with no tasks. Tests satisfy ACs.');
        log.writeln('Iteration $i: Review passed. ACs satisfied.');
        break;
      }

      log.writeln('Iteration $i: ${reviewResult.tasks.length} tasks identified to fix deviations.');

      final cancelled = await _applyAndImplement(
          parentJob, branchName, log, reviewResult.tasks, reviewResult.fileNameToAddTheTaskTo, i);
      if (cancelled) return true;
    }

    return false;
  }

  Future<bool> _applyAndImplement(GenerationJob parentJob, String branchName, StringBuffer log,
      List<String> tasks, List<String> fileNames, int iter) async {
    if (_isFlowCancelled(parentJob)) return true;

    final applyJob = await _startWithPolicyRetries(
      parentJob: parentJob,
      type: JobType.taskApply,
      prompt: 'Apply ${tasks.length} QA tasks (Iter $iter).',
      generator: (_) async {
        final report = await TaskApplicator.apply(tasks: tasks, fileNames: fileNames, rootPath: rootPath);
        return SimpleTextResult(
            fileName: 'qa_applied_tasks_$iter.md',
            content: report.toMarkdown(),
            commitMessage: 'applied qa tasks iter $iter');
      },
      basePath: rootPath,
      titleSuffix: 'qa apply $iter',
      parentId: parentJob.id,
      groupId: parentJob.id,
      iteration: iter,
    );

    if (applyJob == null || applyJob.status != JobStatus.success) {
      return _isFlowCancelled(parentJob);
    }

    if (_isFlowCancelled(parentJob)) return true;
    await _gitCommit(branchName, 'QA: Applied tasks (Iter $iter)');

    final implementationSnapshot = await ProjectSnapshotBuilder.buildProjectSnapshotContext(rootPath: rootPath);

    final implJob = await _startWithPolicyRetries(
      parentJob: parentJob,
      type: JobType.update,
      prompt: 'Implement QA updates (Iter $iter).',
      generator: (_) => aiDataSource.implementTests(
        'Implement QA test updates for applied TODOs using attached context.',
        projectSnapshotContext: implementationSnapshot,
      ),
      basePath: rootPath,
      titleSuffix: 'qa implement $iter',
      parentId: parentJob.id,
      groupId: parentJob.id,
      iteration: iter,
    );

    if (implJob == null || implJob.status != JobStatus.success) {
      return _isFlowCancelled(parentJob);
    }

    if (_isFlowCancelled(parentJob)) return true;
    await _gitCommit(branchName, 'QA: Implemented tests (Iter $iter)');
    log.writeln('Iteration $iter: Implementation completed.');
    return false;
  }

  Future<void> _gitCommit(String branch, String message) async {
    await _git.run(['add', '.'], workingDirectory: rootPath);
    await _git.run(['commit', '-m', message], workingDirectory: rootPath);
  }

  Future<void> _mergeBack(String sourceBranch, String targetBranch) async {
    await _git.run(['checkout', targetBranch], workingDirectory: rootPath);

    final mergeRes = await _git.run(['merge', '--squash', sourceBranch], workingDirectory: rootPath);

    if (mergeRes.isSuccess) {
      final commitRes = await _git.run(['commit', '-m', 'Merge (squash) $sourceBranch into $targetBranch'],
          workingDirectory: rootPath);

      if (commitRes.isSuccess) {
        await _git.run(['branch', '-D', sourceBranch], workingDirectory: rootPath);
        GitWorkflowContext.instance.setBranchForRoot(rootPath, targetBranch);
      } else {
        print('Commit failed after squash merge: ${commitRes.stderr}');
      }
    } else {
      print('Squash merge failed: ${mergeRes.stderr}');
      await _git.run(['merge', '--abort'], workingDirectory: rootPath);
      await _git.run(['checkout', sourceBranch], workingDirectory: rootPath);
    }
  }

  Future<void> _ensureTestDriverExists(GenerationJob parentJob, String sessionTimestamp) async {
    final job = await _startWithPolicyRetries(
      parentJob: parentJob,
      type: JobType.taskApply,
      prompt: 'Setup AI Shaper Test Driver & Infrastructure',
      generator: (_) async {
        final driverContent = _generateDriverContent(sessionTimestamp);
        final visualCheckContent = _generateVisualCheckContent();

        return CodeUpdateResult(
          files: [
            GeneratedCodeFile(fileName: 'test_driver/ai_shaper_driver.dart', code: driverContent),
            GeneratedCodeFile(
                fileName: 'integration_test/helper/visual_check.dart', code: visualCheckContent),
          ],
          commitMessage: 'Setup test driver and visual check helper',
        );
      },
      basePath: rootPath,
      titleSuffix: 'setup infra',
      parentId: parentJob.id,
      groupId: parentJob.id,
    );

    if (job == null || job.status != JobStatus.success) {
      throw StateError('Failed to setup test driver infrastructure.');
    }
  }

  Future<String> _runTestsAndReviewScreenshots(GenerationJob parentJob, String sessionTimestamp) async {
    final job = await _startWithPolicyRetries(
      parentJob: parentJob,
      type: JobType.generic,
      prompt: 'Run Integration Tests on $kTargetDeviceName',
      generator: (_) async {
        final integrationDir = Directory('$rootPath/integration_test');
        if (!await integrationDir.exists()) {
          return SimpleTextResult(
              fileName: 'qa_error.md',
              content: 'No integration_test folder found.',
              commitMessage: 'qa error');
        }

        final testFiles = await integrationDir.list().where((e) => e.path.endsWith('_test.dart')).toList();
        if (testFiles.isEmpty) {
          return SimpleTextResult(
              fileName: 'qa_error.md', content: 'No integration tests found.', commitMessage: 'qa error');
        }

        final logBuffer = StringBuffer();
        logBuffer.writeln('QA Execution Log started at ${DateTime.now()}\n');
        logBuffer.writeln('Target Device: $kTargetDeviceName ($kTargetDeviceId)\n');

        final List<Future<void>> pendingReviews = [];

        for (final testFile in testFiles) {
          final testName = testFile.path.split('/').last;
          logBuffer.writeln('Running test: $testName');

          final process = await Process.start(
            'flutter',
            [
              'drive',
              '-d',
              kTargetDeviceId,
              '--driver=$rootPath/test_driver/ai_shaper_driver.dart',
              '--target=${testFile.path}',
            ],
            workingDirectory: rootPath,
            runInShell: true,
          );

          final stdoutSub =
              process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) async {
            print('[QA-Driver] $line');
            logBuffer.writeln(line);

            if (line.contains(kQaRuntimeScreenshotMarker)) {
              final jsonPart = line.substring(line.indexOf(kQaRuntimeScreenshotMarker) +
                  kQaRuntimeScreenshotMarker.length);
              try {
                final data = jsonDecode(jsonPart);
                final path = data['path'].toString();
                final args = data['args'].toString();

                final file = File(path);

                if (file.existsSync()) {
                  final bytes = file.readAsBytesSync();
                  final b64 = base64Encode(bytes);

                  pendingReviews.add(_processScreenshotReview(parentJob, b64, args, path, logBuffer));
                } else {
                  logBuffer.writeln('Error: Screenshot file not found at $path');
                }
              } catch (e) {
                logBuffer.writeln('Error parsing screenshot msg: $e');
              }
            }
          });

          final stderrSub = process.stderr.transform(utf8.decoder).listen((data) {
            print('[QA-Driver-Err] $data');
            logBuffer.writeln('[STDERR] $data');
          });

          final exitCode = await process.exitCode;
          await Future.delayed(const Duration(seconds: 1));
          logBuffer.writeln('Test $testName finished with exit code $exitCode\n');

          await stdoutSub.cancel();
          await stderrSub.cancel();
        }

        if (pendingReviews.isNotEmpty) {
          logBuffer.writeln('Waiting for ${pendingReviews.length} screenshot reviews to complete...');
          await Future.wait(pendingReviews);
          logBuffer.writeln('All screenshot reviews completed.');
        }

        return SimpleTextResult(
          fileName: 'qa_execution_log.md',
          content: logBuffer.toString(),
          commitMessage: 'QA execution log',
        );
      },
      basePath: rootPath,
      titleSuffix: 'run tests',
      parentId: parentJob.id,
      groupId: parentJob.id,
    );

    if (job == null || job.status != JobStatus.success) {
      if (_isFlowCancelled(parentJob)) {
        return 'QA Execution cancelled by user.';
      }
      return 'QA Execution failed or no log generated.';
    }

    if (job.result is SimpleTextResult) {
      return (job.result as SimpleTextResult).content;
    }
    return 'QA Execution failed or no log generated.';
  }

  Future<void> _processScreenshotReview(
      GenerationJob parentJob, String b64, String args, String path, StringBuffer log) async {
    if (_isFlowCancelled(parentJob)) return;

    final job = await _startWithPolicyRetries(
      parentJob: parentJob,
      type: JobType.visualReview,
      prompt: 'Reviewing screenshot: $path',
      generator: (_) async {
        return aiDataSource.reviewScreenshot(b64, args);
      },
      basePath: rootPath,
      titleSuffix: 'screen check',
      parentId: parentJob.id,
      groupId: parentJob.id,
    );

    if (job == null || job.status != JobStatus.success) {
      log.writeln('Screenshot review failed for $path');
      return;
    }

    if (job.result is ScreenshotReviewResult) {
      final res = job.result as ScreenshotReviewResult;
      log.writeln('\n--- Screenshot Review: $path ---');
      log.writeln('Score: ${res.score}');
      log.writeln('Passed: ${res.passed}');
      log.writeln('Summary: ${res.summary}');
      log.writeln('----------------------------------\n');
    } else {
      log.writeln('Screenshot review failed for $path');
    }
  }

  Future<void> _waitForCompletion(GenerationJob job) async {
    while (
        job.status == JobStatus.queued || job.status == JobStatus.running || job.status == JobStatus.saving) {
      await Future.delayed(const Duration(milliseconds: 200));
    }
  }

  bool _isFlowCancelled(GenerationJob parentJob) {
    if (GlobalJobStarter.instance.isGroupCancelled(parentJob.id)) return true;

    final idx = manager.jobs.indexWhere((j) => j.id == parentJob.id);
    if (idx == -1) return true;

    final current = manager.jobs[idx];
    return current.status == JobStatus.cancelled || current.isCancelled;
  }

  Future<void> _persistCancellationClosure(GenerationJob parentJob, {required String flowName}) async {
    await _startWithPolicyRetries(
      parentJob: parentJob,
      type: JobType.generic,
      prompt: 'Persist cancellation closure for $flowName',
      generator: (_) async {
        return SimpleTextResult(
          fileName:
              '$kPlanningMetaDir/qa_${flowName}_cancelled_${PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now())}.md',
          content: 'Flow "$flowName" was cancelled by user at ${DateTime.now().toIso8601String()}.',
          commitMessage: 'qa flow cancelled closure',
        );
      },
      basePath: rootPath,
      titleSuffix: 'cancelled closure',
      parentId: parentJob.id,
      groupId: parentJob.id,
      maxAttempts: 1,
    );
  }

  Future<GenerationJob?> _startWithPolicyRetries({
    required GenerationJob parentJob,
    required JobType type,
    required String prompt,
    required Future<PersistableResult> Function(String) generator,
    required String basePath,
    required String titleSuffix,
    required String parentId,
    required String groupId,
    int? iteration,
    int maxAttempts = 5,
  }) async {
    int attempt = 0;
    final attemptStartHistory = <DateTime>[];

    while (attempt < maxAttempts) {
      if (_isFlowCancelled(parentJob)) {
        GlobalJobStarter.instance.markGroupCancelled(groupId, reason: 'qa flow parent cancelled');
        return null;
      }

      attempt += 1;

      // Retry policy contract:
      // - attempt #2: immediate retry (no wait)
      // - attempt #3+#4+#5: evaluate the start-time delta between the
      //   previous two attempts and insert a visible 60s wait only when
      //   that delta is <= 15s.
      final previousAttemptDelta = _deltaBetweenPreviousAttemptStarts(attemptStartHistory);
      if (attempt >= 3 &&
          previousAttemptDelta != null &&
          previousAttemptDelta <= const Duration(seconds: 15)) {
        final waited = await _runVisibleBackoffWait(
          parentJob: parentJob,
          basePath: basePath,
          parentId: parentId,
          groupId: groupId,
          iteration: iteration,
          attempt: attempt,
          waitDuration: const Duration(seconds: 60),
        );
        if (!waited) {
          GlobalJobStarter.instance.markGroupCancelled(groupId, reason: 'qa retry wait cancelled');
          return null;
        }
      }

      final attemptStart = DateTime.now();
      attemptStartHistory.add(attemptStart);

      final job = manager.startJob(
        type: type,
        prompt: prompt,
        generator: generator,
        basePathSnapshot: basePath,
        titleSuffix: '$titleSuffix • attempt $attempt/$maxAttempts',
        parentId: parentId,
        groupId: groupId,
        iteration: iteration,
      );

      await _waitForCompletion(job);

      if (job.status == JobStatus.success) return job;

      if (job.status == JobStatus.cancelled || job.isCancelled || _isFlowCancelled(parentJob)) {
        GlobalJobStarter.instance.markGroupCancelled(groupId, reason: 'qa retry job cancelled');
        return job;
      }

      if (!_isRetryableFailure(job)) {
        return job;
      }

      if (attempt >= maxAttempts) {
        return job;
      }
    }

    return null;
  }

  bool _isRetryableFailure(GenerationJob job) {
    if (job.status != JobStatus.error) return false;
    final outcome = job.outcome;
    if (outcome == null) return false;
    if (outcome.category == JobOutcomeCategory.userCancelled) return false;
    return outcome.retryable;
  }

  Duration? _deltaBetweenPreviousAttemptStarts(List<DateTime> attemptStartHistory) {
    if (attemptStartHistory.length < 2) return null;

    final previousStart = attemptStartHistory[attemptStartHistory.length - 1];
    final prePreviousStart = attemptStartHistory[attemptStartHistory.length - 2];
    return previousStart.difference(prePreviousStart);
  }

  Future<bool> _runVisibleBackoffWait({
    required GenerationJob parentJob,
    required String basePath,
    required String parentId,
    required String groupId,
    required int? iteration,
    required int attempt,
    required Duration waitDuration,
  }) async {
    if (_isFlowCancelled(parentJob)) return false;

    final secs = waitDuration.inSeconds;
    final waitJob = manager.startJob(
      type: JobType.generic,
      prompt: 'QA retry backoff wait for $secs seconds before attempt $attempt',
      generator: (_) async {
        final started = DateTime.now();
        while (DateTime.now().difference(started) < waitDuration) {
          if (_isFlowCancelled(parentJob)) {
            return SimpleTextResult(
              fileName:
                  '$kPlanningMetaDir/qa_retry_wait_cancelled_${iteration ?? 0}_attempt_$attempt.md',
              content: 'QA retry wait cancelled by user/group cancellation.',
              commitMessage: 'qa retry wait cancelled',
            );
          }
          await Future<void>.delayed(const Duration(seconds: 1));
        }

        return SimpleTextResult(
          fileName: '$kPlanningMetaDir/qa_retry_wait_${iteration ?? 0}_attempt_$attempt.md',
          content:
              'Applied QA retry backoff wait of ${waitDuration.inSeconds}s because previous attempt failed quickly (<=15s).',
          commitMessage: 'qa retry backoff wait',
        );
      },
      basePathSnapshot: basePath,
      titleSuffix: 'qa retry wait • attempt $attempt',
      parentId: parentId,
      groupId: groupId,
      iteration: iteration,
    );

    await _waitForCompletion(waitJob);

    if (_isFlowCancelled(parentJob)) return false;
    if (waitJob.status == JobStatus.cancelled || waitJob.isCancelled) return false;
    return true;
  }

  String _reverseString(String input) {
    return input.split('').reversed.join('');
  }

  String _generateDriverContent(String sessionTimestamp) {
    return '''
import 'dart:convert';
import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';
import 'package:flutter_driver/flutter_driver.dart';

Future<void> main() async {
  print('🚗 QA_TOOL_DRIVER: Engine Starting...');
  final driver = await FlutterDriver.connect();

  await integrationDriver(
    driver: driver,
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      
      // --- DECODER LOGIC START ---
      String finalName = name;
      Map<String, dynamic> finalArgs = args != null ? Map.from(args) : {};
      const delimiter = '___META___';

      if (name.contains(delimiter)) {
        final parts = name.split(delimiter);
        finalName = parts.first;
        if (parts.length > 1) {
          try {
            // The rest is the json payload
            final jsonPart = parts.sublist(1).join(delimiter);
            final decodedMetadata = jsonDecode(jsonPart);
            if (decodedMetadata is Map<String, dynamic>) {
              finalArgs.addAll(decodedMetadata);
              print('✅ QA_TOOL: Metadata extracted for \$finalName');
            }
          } catch (e) {
            print('⚠️ QA_TOOL: Failed to decode metadata: \$e');
          }
        }
      }
      // --- DECODER LOGIC END ---

      // 1. Save image to disk using the clean name
      final dirName = 'qa_$sessionTimestamp';
      final dir = Directory('$rootPath/screenshots/\$dirName');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      
      final filePath = '\${dir.path}/\$finalName.png';
      final file = File(filePath);
      await file.writeAsBytes(bytes);
      
      // 2. Print special token with the RESTORED args
      final payload = {
        'path': filePath,
        'args': finalArgs,
      };
      
      // Print to stdout so the parent process can read it
      print('$kQaRuntimeScreenshotMarker\${jsonEncode(payload)}');
      
      return true;
    },
  );
}
''';
  }

  String _generateVisualCheckContent() {
    return '''
import 'dart:convert';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_test/flutter_test.dart';

/// A utility to attach QA metadata to screenshots on mobile platforms
/// where the native 'args' parameter is currently unsupported or flaky.
class VisualCheck {
  static const String _delimiter = '___META___';

  final IntegrationTestWidgetsFlutterBinding binding;

  VisualCheck(this.binding);

  /// Takes a screenshot while tunneling the [reviewInstruction] through the name channel.
  Future<void> capture(String name, {required String reviewInstruction}) async {
    // We construct a payload that the driver can verify
    final payload = {
      'review_instruction': reviewInstruction,
      'timestamp': DateTime.now().toIso8601String(),
    };

    // Encode JSON and attach to name with a safe delimiter
    final encodedPayload = jsonEncode(payload);
    final tunnelName = '\$name\$_delimiter\$encodedPayload';

    // Call the original binding WITHOUT the args map to avoid the crash
    await binding.takeScreenshot(tunnelName);
  }
}
''';
  }

  void _emitPhase(void Function(String phase, String message)? onPhaseUpdate, String phase, String message) {
    if (onPhaseUpdate != null) {
      onPhaseUpdate(phase, message);
    }
  }
}

class _ParsedRuntimeScreenshotReview {
  final String key;
  final QaAgenticScreenshotReview review;

  const _ParsedRuntimeScreenshotReview({required this.key, required this.review});
}

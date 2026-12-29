import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/plan_review_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/work_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/wp_execution_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/work_plan/work_plan_stages.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/auto_warn_debug_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_file_applier.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_repo_resolver.dart';
import 'package:flutter/foundation.dart';

/// Shaper 2.0: the Build flow.
///
/// Every AI stage is one [GenerationJob] (the job list stays the progress UI).
/// Plan state lives in [WorkPlanStore]; this service is its only writer.
/// Generated code reaches disk ONLY through [applyWp] → [WorkPlanFileApplier].
///
/// Borrowed from the API for reliability (review round):
/// - every stage call runs through [StructuredCallRetry] (3 attempts, backoff),
/// - token/duration accounting per call → `workplan_<id>/ai_calls.jsonl`,
/// - `running` WPs without an alive job are reconciled to `failed`
///   (the API's boot-time `failInterrupted`), so a crash never wedges a plan,
/// - crafted/revised plans get a file-ownership check (invalid paths,
///   files owned by several WPs) logged as plan history + change summary.
///
/// Guard errors (user mistakes) throw [WorkPlanServiceException]; config
/// resolution failures become a visible failed job.
class WorkPlanServiceException implements Exception {
  final String message;
  const WorkPlanServiceException(this.message);

  @override
  String toString() => message;
}

/// Returned by [WorkPlanService.executeWp]: the job (for the list) plus the
/// future that marks the WP generated/failed once the job is terminal.
class WpExecutionHandle {
  final GenerationJob job;
  final Future<WorkPlan> completion;

  const WpExecutionHandle({required this.job, required this.completion});
}

class WpApplyOutcome {
  final WorkPlanApplyReport report;
  final WorkPlan plan;
  final List<String> commits;
  final List<String> commitErrors;
  final bool markedApplied;

  const WpApplyOutcome({
    required this.report,
    required this.plan,
    required this.commits,
    required this.commitErrors,
    required this.markedApplied,
  });
}

enum AutoRunPhase { idle, executing, applying, reviewing, done }

class AutoRunProgress {
  final String planId;
  final AutoRunPhase phase;
  final int? currentWpIndex;
  final String message;

  const AutoRunProgress({
    required this.planId,
    required this.phase,
    this.currentWpIndex,
    this.message = '',
  });

  bool get isActive => phase != AutoRunPhase.idle && phase != AutoRunPhase.done;
}

class AutoRunSummary {
  final List<int> executedWps = <int>[];
  final List<int> appliedWps = <int>[];
  final List<String> commits = <String>[];
  final List<String> notes = <String>[];
  int? failedWpIndex;
  String? failureReason;
  bool cancelled = false;
  bool? reviewPassed;
  int followUpsAppended = 0;

  bool get succeeded => !cancelled && failedWpIndex == null;

  String toMarkdown() {
    final sb = StringBuffer()
      ..writeln('# Auto-run summary')
      ..writeln()
      ..writeln('- Executed: ${executedWps.map((i) => 'WP $i').join(', ')}')
      ..writeln('- Applied: ${appliedWps.map((i) => 'WP $i').join(', ')}')
      ..writeln('- Commits: ${commits.isEmpty ? '(none)' : commits.length}')
      ..writeln('- Cancelled: $cancelled');

    if (failedWpIndex != null) {
      sb.writeln('- Failed at WP $failedWpIndex: ${failureReason ?? '(no reason)'}');
    }
    if (reviewPassed != null) {
      sb.writeln(
          '- Review: ${reviewPassed! ? 'PASSED' : 'NOT PASSED'} · $followUpsAppended follow-up(s) appended');
    }
    if (notes.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Notes');
      for (final n in notes) {
        sb.writeln('- $n');
      }
    }
    return sb.toString();
  }
}

class _BuildContext {
  final ProjectConfigSnapshot snapshot;
  final List<ProjectFile> files;
  final List<String> sections;

  const _BuildContext({required this.snapshot, required this.files, required this.sections});

  String? get primaryScope =>
      snapshot.activeFolderAbsPaths.isEmpty ? null : snapshot.activeFolderAbsPaths.first;
}

/// One executed stage call: result + retry count + wall time.
class _StageRun {
  final StructuredCallResult result;
  final int retries;
  final Duration duration;

  const _StageRun({required this.result, required this.retries, required this.duration});

  StructuredCallUsage get usage => result.usage;

  /// `84.2k in / 12.1k out tokens · 71s · 1 retry`
  String get label {
    final sb = StringBuffer(usage.label)..write(' · ${duration.inSeconds}s');
    if (retries > 0) sb.write(' · $retries retr${retries == 1 ? 'y' : 'ies'}');
    return sb.toString();
  }
}

class WorkPlanService {
  WorkPlanService._();

  static final WorkPlanService instance = WorkPlanService._();

  WorkPlanStore get _store => WorkPlanStore.instance;
  AiCodeJobManager get _manager => AiCodeJobManager.instance;

  /// Auto-run progress for the build panel. Null = no run.
  final ValueNotifier<AutoRunProgress?> autoRunNotifier = ValueNotifier<AutoRunProgress?>(null);

  bool _autoRunCancelRequested = false;

  bool get isAutoRunning => autoRunNotifier.value?.isActive ?? false;

  // ---------------------------------------------------------------------
  // Stage: craft
  // ---------------------------------------------------------------------

  /// Crafts a new plan from [intent] (+ optional conversation) and makes it
  /// the active plan of [rootPath]. Returns null when preflight was declined.
  Future<GenerationJob?> craft({
    required String rootPath,
    required String intent,
    String? conversationId,
    List<ContextImage> contextImages = const <ContextImage>[],
    bool preflight = false,
    Future<bool> Function(String)? onPreflight,
  }) async {
    final text = intent.trim();
    if (text.isEmpty) {
      throw const WorkPlanServiceException('Enter what you want to build before crafting a plan.');
    }

    final resolved = await _resolveContextOrFailJob(rootPath, type: JobType.planCraft, prompt: text);
    if (resolved.$2 != null) return resolved.$2;
    final bc = resolved.$1!;

    if (!await _preflight(preflight, onPreflight, phase: 'craft work plan', rootPath: rootPath, bc: bc)) {
      return null;
    }

    String? historyJson;
    final convId = (conversationId ?? '').trim();
    if (convId.isNotEmpty) {
      final raw = await ConversationManager.instance.buildHistoryJsonForIds([convId], rootPath);
      final t = raw.trim();
      if (t.isNotEmpty && t != '[]') historyJson = t;
    }

    final input = PlanCraftPart.buildInput(intent: text, hasConversation: historyJson != null);

    return _manager.startJob(
      type: JobType.planCraft,
      prompt: text,
      basePathSnapshot: rootPath,
      configSnapshot: bc.snapshot,
      generator: (_) async {
        final ds = await _dataSource(rootPath, bc);

        final run = await _runStage(
          ds,
          const PlanCraftPart(),
          stage: 'plan_craft',
          input: input,
          bc: bc,
          contextImages: contextImages,
          conversationHistoryJson: historyJson,
        );

        final draft = PlanCraftPart.parse(run.result.json);
        if (draft.workPackages.isEmpty) {
          throw const WorkPlanServiceException(
            'The AI returned a plan without work packages. Sharpen the intent or discuss first, then craft again.',
          );
        }

        var plan = WorkPlan.fromDraft(
          draft,
          projectRoot: rootPath,
          configName: bc.snapshot.configName,
          scopeRelPaths: bc.snapshot.activeFolderRelPaths,
          sourceConversationId: convId.isEmpty ? null : convId,
          prompt: text,
        );

        final warnings = _planFileWarnings(plan, bc.snapshot);
        if (warnings.isNotEmpty) {
          plan = plan.addHistory('plan_check', summary: warnings.map((w) => '- $w').join('\n'));
        }

        await _store.save(plan);
        await _store.setActive(rootPath, plan.id);
        await _logCall(rootPath, plan.id, 'plan_craft', run);

        return WorkPlanResult(
          plan: plan,
          kind: WorkPlanResultKind.craft,
          changeSummary: _summaryWithCheck('', warnings, run),
          commitMessage: run.result.commitMessage.isEmpty
              ? 'Crafted work plan "${plan.name}"'
              : run.result.commitMessage,
          rawJson: run.result.rawResponseJson,
        );
      },
    );
  }

  // ---------------------------------------------------------------------
  // Stage: revise
  // ---------------------------------------------------------------------

  /// Revises [plan] with [notes] (assumption answers, CRs after testing,
  /// re-sorting). Protected WPs survive (see WorkPlan.applyRevision).
  Future<GenerationJob?> revise({
    required WorkPlan plan,
    required String notes,
    List<ContextImage> contextImages = const <ContextImage>[],
    bool preflight = false,
    Future<bool> Function(String)? onPreflight,
  }) async {
    final current = await _reconcileRunning(await _reload(plan));
    if (current.hasRunningWp) {
      throw const WorkPlanServiceException(
          'A work package is running. Wait for it before revising the plan.');
    }

    final rootPath = current.projectRoot;
    final promptLabel = notes.trim().isEmpty ? 'Revise plan "${current.name}"' : notes.trim();

    final resolved = await _resolveContextOrFailJob(rootPath, type: JobType.planRevise, prompt: promptLabel);
    if (resolved.$2 != null) return resolved.$2;
    final bc = resolved.$1!;

    if (!await _preflight(preflight, onPreflight, phase: 'revise work plan', rootPath: rootPath, bc: bc)) {
      return null;
    }

    final input = PlanRevisePart.buildInput(plan: current, notes: notes);

    return _manager.startJob(
      type: JobType.planRevise,
      prompt: promptLabel,
      basePathSnapshot: rootPath,
      configSnapshot: bc.snapshot,
      workPlanId: current.id,
      generator: (_) async {
        final ds = await _dataSource(rootPath, bc);

        final run = await _runStage(
          ds,
          const PlanRevisePart(),
          stage: 'plan_revise',
          input: input,
          bc: bc,
          contextImages: contextImages,
        );

        final draft = PlanRevisePart.parse(run.result.json);

        var latest = await _reload(current);
        latest = latest
            .applyRevision(draft, prompt: notes)
            .copyWith(configName: bc.snapshot.configName, scopeRelPaths: bc.snapshot.activeFolderRelPaths);

        final warnings = _planFileWarnings(latest, bc.snapshot);
        if (warnings.isNotEmpty) {
          latest = latest.addHistory('plan_check', summary: warnings.map((w) => '- $w').join('\n'));
        }

        await _store.save(latest);
        await _logCall(rootPath, latest.id, 'plan_revise', run);

        return WorkPlanResult(
          plan: latest,
          kind: WorkPlanResultKind.revise,
          changeSummary: _summaryWithCheck(draft.changeSummary, warnings, run),
          commitMessage: run.result.commitMessage.isEmpty
              ? 'Revised work plan "${latest.name}"'
              : run.result.commitMessage,
          rawJson: run.result.rawResponseJson,
        );
      },
    );
  }

  // ---------------------------------------------------------------------
  // Stage: execute one WP
  // ---------------------------------------------------------------------

  /// Executes work package [index]. Manual-mode guard: refuses while another
  /// WP is running or generated-but-not-applied (unless [force]).
  Future<WpExecutionHandle?> executeWp({
    required WorkPlan plan,
    required int index,
    String? hint,
    bool force = false,
    bool preflight = false,
    Future<bool> Function(String)? onPreflight,
  }) async {
    var current = await _reconcileRunning(await _reload(plan));

    final wp = current.wpByIndex(index);
    if (wp == null) {
      throw WorkPlanServiceException('Work package $index does not exist in plan "${current.name}".');
    }

    if (wp.status == WorkPackageStatus.running) {
      throw WorkPlanServiceException('WP $index is already running.');
    }

    if (wp.isDone && !force) {
      throw WorkPlanServiceException('WP $index is already ${wp.status.label}. Use force to re-run it.');
    }

    if (!force) {
      if (current.hasRunningWp) {
        throw const WorkPlanServiceException('Another work package is running. Wait for it first.');
      }

      final stale = current.generatedNotApplied;
      if (stale != null && stale.index != index) {
        throw WorkPlanServiceException(
          'WP ${stale.index} is generated but not applied. Apply, skip or discard it first — '
          'otherwise the next executor works on a snapshot that lies.',
        );
      }
    }

    final rootPath = current.projectRoot;
    final promptLabel = 'WP $index — ${wp.title}';

    final resolved = await _resolveContextOrFailJob(rootPath, type: JobType.wpExecute, prompt: promptLabel);
    if (resolved.$2 != null) {
      return WpExecutionHandle(job: resolved.$2!, completion: Future.value(current));
    }
    final bc = resolved.$1!;

    if (!await _preflight(preflight, onPreflight, phase: 'execute WP $index', rootPath: rootPath, bc: bc)) {
      return null;
    }

    current = current.markWp(
      index,
      status: WorkPackageStatus.running,
      historyKind: 'wp_execute',
      historySummary: 'WP $index "${wp.title}" started.',
    );
    await _store.save(current);

    final input = WpExecutePart.buildInput(plan: current, wp: wp, hint: hint);

    final job = _manager.startJob(
      type: JobType.wpExecute,
      prompt: promptLabel,
      titleSuffix: 'WP $index',
      basePathSnapshot: rootPath,
      configSnapshot: bc.snapshot,
      workPlanId: current.id,
      workPackageIndex: index,
      generator: (_) async {
        final ds = await _dataSource(rootPath, bc);

        final run = await _runStage(ds, const WpExecutePart(), stage: 'wp_execute', input: input, bc: bc);
        final output = WpExecutePart.parse(run.result.json);

        await _logCall(rootPath, current.id, 'wp_execute', run, wpIndex: index);

        return WpExecutionResult(
          planId: current.id,
          wpIndex: index,
          wpTitle: wp.title,
          output: output,
          commitMessage:
              run.result.commitMessage.isEmpty ? 'WP $index: ${wp.title}' : run.result.commitMessage,
          rawJson: run.result.rawResponseJson,
        );
      },
    );

    return WpExecutionHandle(
      job: job,
      completion: _trackWpJob(job, rootPath: rootPath, planId: current.id, index: index),
    );
  }

  Future<WorkPlan> _trackWpJob(
    GenerationJob job, {
    required String rootPath,
    required String planId,
    required int index,
  }) async {
    final removed = await _awaitJob(job);

    var plan = await _store.load(rootPath, planId);
    if (plan == null) {
      throw WorkPlanServiceException('Plan $planId vanished while WP $index was running.');
    }

    if (removed || job.status == JobStatus.cancelled) {
      plan = plan.markWp(
        index,
        status: WorkPackageStatus.pending,
        historyKind: 'wp_execute',
        historySummary: 'WP $index cancelled — back to pending.',
      );
      return _store.save(plan);
    }

    final res = job.result;
    if (job.status == JobStatus.success && res is WpExecutionResult) {
      final usage = StructuredCallUsage.fromRawResponse(res.rawJson);
      plan = plan.markWp(
        index,
        status: WorkPackageStatus.generated,
        resultJobId: job.id,
        outputFile: res.outputFileRel,
        executionSummary: res.output.summary,
        parkedManualTasks: res.output.manualTasks,
        historyKind: 'wp_execute',
        historySummary: 'WP $index generated ${res.output.files.length} file(s), '
            '${res.output.manualTasks.length} manual task(s) parked · ${usage.label}'
            '${res.output.files.isEmpty ? ' · WARNING: no files returned — read the summary' : ''}',
      );
      return _store.save(plan);
    }

    plan = plan.markWp(
      index,
      status: WorkPackageStatus.failed,
      resultJobId: job.id,
      historyKind: 'wp_execute',
      historySummary: 'WP $index failed: ${job.error ?? job.outcome?.reasonLabel ?? 'unknown error'}',
    );
    return _store.save(plan);
  }

  // ---------------------------------------------------------------------
  // Apply / skip / discard
  // ---------------------------------------------------------------------

  /// Inspects the generated files against the CURRENT active config.
  Future<List<FileApplyInspection>> inspectWp({
    required WorkPlan plan,
    required WpExecutionResult result,
    Map<String, String>? pathOverrides,
    Set<String>? acceptAsNew,
  }) async {
    final snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(plan.projectRoot);
    final applier = WorkPlanFileApplier(snapshot);
    final list = await applier.inspectAll(
      result.output.files,
      pathOverrides: pathOverrides,
      acceptAsNew: acceptAsNew,
    );
    result.inspections = list;
    return list;
  }

  /// Writes the applicable inspections, marks the WP applied (when anything
  /// was written or the WP had no files), optionally commits per repo.
  Future<WpApplyOutcome> applyWp({
    required WorkPlan plan,
    required WpExecutionResult result,
    required List<FileApplyInspection> inspections,
    bool commit = false,
  }) async {
    final snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(plan.projectRoot);
    final applier = WorkPlanFileApplier(snapshot);

    final report = await applier.apply(inspections);
    result.applyReport = report;

    final commits = <String>[];
    final commitErrors = <String>[];

    var current = await _reload(plan);
    final wp = current.wpByIndex(result.wpIndex);
    final title = wp?.title ?? result.wpTitle;

    if (commit && report.wroteAnything) {
      final r = await _commitApplied(
        effectiveRoot: applier.effectiveRoot,
        report: report,
        message: 'WP ${result.wpIndex}: $title',
      );
      commits.addAll(r.$1);
      commitErrors.addAll(r.$2);
    }

    final markApplied = report.wroteAnything || !result.hasFiles;

    if (markApplied) {
      final summary = StringBuffer()
        ..write('WP ${result.wpIndex} applied: ${report.writtenCount} written '
            '(${report.replacedCount} replaced, ${report.createdCount} created), ${report.skipped.length} skipped.');
      if (!result.hasFiles) summary.write(' (no-op: the executor returned no files)');
      if (commits.isNotEmpty) summary.write(' Commits: ${commits.join('; ')}.');
      if (commitErrors.isNotEmpty) summary.write(' Commit errors: ${commitErrors.join('; ')}.');

      current = current.markWp(
        result.wpIndex,
        status: WorkPackageStatus.applied,
        appliedAt: DateTime.now(),
        historyKind: 'wp_apply',
        historySummary: summary.toString(),
      );
      await _store.save(current);
    } else {
      current = current.addHistory(
        'wp_apply',
        summary:
            'WP ${result.wpIndex}: nothing written (${report.skipped.length} skipped). WP stays generated.',
      );
      await _store.save(current);
    }

    await _persistMeta(plan.projectRoot, result.filesToPersist());

    return WpApplyOutcome(
      report: report,
      plan: current,
      commits: commits,
      commitErrors: commitErrors,
      markedApplied: markApplied,
    );
  }

  Future<WorkPlan> skipWp({required WorkPlan plan, required int index, String reason = ''}) async {
    final current = await _reload(plan);
    final wp = current.wpByIndex(index);
    if (wp == null) throw WorkPlanServiceException('Work package $index does not exist.');
    if (wp.status == WorkPackageStatus.running) {
      throw WorkPlanServiceException('WP $index is running and cannot be skipped now.');
    }

    return _store.save(current.markWp(
      index,
      status: WorkPackageStatus.skipped,
      historyKind: 'wp_skip',
      historySummary: 'WP $index skipped${reason.trim().isEmpty ? '' : ': ${reason.trim()}'}.',
    ));
  }

  /// Drops a generated (not applied) or failed output: WP back to pending.
  Future<WorkPlan> discardWpOutput({required WorkPlan plan, required int index}) async {
    final current = await _reload(plan);
    final wp = current.wpByIndex(index);
    if (wp == null) throw WorkPlanServiceException('Work package $index does not exist.');
    if (wp.status != WorkPackageStatus.generated && wp.status != WorkPackageStatus.failed) {
      throw WorkPlanServiceException(
          'WP $index is ${wp.status.label}; only generated or failed outputs can be discarded.');
    }

    return _store.save(current.markWp(
      index,
      status: WorkPackageStatus.pending,
      historyKind: 'wp_execute',
      historySummary: 'WP $index output discarded — back to pending.',
    ));
  }

  // ---------------------------------------------------------------------
  // Stage: review
  // ---------------------------------------------------------------------

  Future<GenerationJob?> review({
    required WorkPlan plan,
    String focus = '',
    List<ContextImage> contextImages = const <ContextImage>[],
    bool preflight = false,
    Future<bool> Function(String)? onPreflight,
  }) async {
    final current = await _reconcileRunning(await _reload(plan));
    final rootPath = current.projectRoot;
    final promptLabel = focus.trim().isEmpty ? 'Review plan "${current.name}"' : focus.trim();

    final resolved = await _resolveContextOrFailJob(rootPath, type: JobType.planReview, prompt: promptLabel);
    if (resolved.$2 != null) return resolved.$2;
    final bc = resolved.$1!;

    if (!await _preflight(preflight, onPreflight, phase: 'review work plan', rootPath: rootPath, bc: bc)) {
      return null;
    }

    final input = PlanReviewPart.buildInput(plan: current, focus: focus);

    return _manager.startJob(
      type: JobType.planReview,
      prompt: promptLabel,
      basePathSnapshot: rootPath,
      configSnapshot: bc.snapshot,
      workPlanId: current.id,
      generator: (_) async {
        final ds = await _dataSource(rootPath, bc);

        final run = await _runStage(
          ds,
          const PlanReviewPart(),
          stage: 'plan_review',
          input: input,
          bc: bc,
          contextImages: contextImages,
        );

        final output = PlanReviewPart.parse(run.result.json);

        var latest = await _reload(current);
        latest = latest.addHistory(
          'review',
          prompt: focus,
          summary: '${output.passed ? 'PASSED' : 'NOT PASSED'} — '
              '${output.followUpWorkPackages.length} follow-up(s) proposed, '
              '${output.manualTasksToVerify.length} manual task(s) to verify · ${run.label}',
        );
        await _store.save(latest);
        await _logCall(rootPath, latest.id, 'plan_review', run);

        return PlanReviewResult(
          planId: latest.id,
          planName: latest.name,
          focus: focus,
          output: output,
          commitMessage: run.result.commitMessage.isEmpty
              ? 'Reviewed work plan "${latest.name}"'
              : run.result.commitMessage,
          rawJson: run.result.rawResponseJson,
        );
      },
    );
  }

  /// Appends the review's follow-up WPs as pending (source: review) and its
  /// "manual tasks to verify" to the parking list.
  Future<WorkPlan> appendFollowUps({required WorkPlan plan, required PlanReviewResult result}) async {
    var current = await _reload(plan);

    current = current.appendFollowUps(
      result.output.followUpWorkPackages,
      prompt: result.focus,
      summary: 'Review ${result.passed ? 'passed' : 'not passed'}.',
    );

    if (result.output.manualTasksToVerify.isNotEmpty) {
      current = current.addManualTasks(
        result.output.manualTasksToVerify.map((t) => 'Verify: $t').toList(growable: false),
      );
    }

    result.followUpsAppended = true;
    return _store.save(current);
  }

  // ---------------------------------------------------------------------
  // Plan bookkeeping (no AI)
  // ---------------------------------------------------------------------

  Future<WorkPlan> confirmAllOpenAssumptions(WorkPlan plan) async {
    final current = await _reload(plan);
    return _store.save(current.confirmAllOpenAssumptions());
  }

  Future<WorkPlan> updateAssumption(
    WorkPlan plan,
    String id, {
    AssumptionStatus? status,
    String? userNote,
  }) async {
    final current = await _reload(plan);
    return _store.save(current.updateAssumption(id, status: status, userNote: userNote));
  }

  Future<WorkPlan> setManualTaskDone(WorkPlan plan, int position, bool done) async {
    final current = await _reload(plan);
    return _store.save(current.setManualTaskDone(position, done));
  }

  Future<WorkPlan> addManualTask(WorkPlan plan, String text, {int? wpIndex}) async {
    final current = await _reload(plan);
    return _store.save(current.addManualTasks([text], wpIndex: wpIndex));
  }

  /// "Yes to all — go WP n": confirms open assumptions, then executes the
  /// next pending WP.
  Future<WpExecutionHandle?> confirmAllAndRunNext({
    required WorkPlan plan,
    String? hint,
    bool preflight = false,
    Future<bool> Function(String)? onPreflight,
  }) async {
    final confirmed = await confirmAllOpenAssumptions(plan);
    final next = confirmed.nextPendingWp;
    if (next == null) {
      throw const WorkPlanServiceException('No pending work package left to run.');
    }
    return executeWp(
        plan: confirmed, index: next.index, hint: hint, preflight: preflight, onPreflight: onPreflight);
  }

  // ---------------------------------------------------------------------
  // Auto-run
  // ---------------------------------------------------------------------

  void cancelAutoRun() {
    _autoRunCancelRequested = true;
  }

  /// Executes and applies all pending WPs in order, optionally committing per
  /// applied WP, then runs one review round and appends its follow-ups.
  /// Stops on job failure or when a WP's files could not be applied at all.
  Future<AutoRunSummary> autoRun({
    required WorkPlan plan,
    bool commitPerWp = true,
    bool runReview = true,
    String reviewFocus = '',
    List<ContextImage> contextImages = const <ContextImage>[],
    bool preflight = false,
    Future<bool> Function(String)? onPreflight,
  }) async {
    if (isAutoRunning) {
      throw const WorkPlanServiceException('An auto-run is already in progress.');
    }

    _autoRunCancelRequested = false;
    final summary = AutoRunSummary();

    var current = await _reconcileRunning(await _reload(plan));

    if (current.hasRunningWp) {
      throw const WorkPlanServiceException(
          'A work package is running. Wait for it before starting auto-run.');
    }
    final stale = current.generatedNotApplied;
    if (stale != null) {
      throw WorkPlanServiceException(
        'WP ${stale.index} is generated but not applied. Apply, skip or discard it before auto-run.',
      );
    }

    _progress(current.id, AutoRunPhase.executing, message: 'Auto-run started');

    try {
      var first = true;

      while (true) {
        if (_autoRunCancelRequested) {
          summary.cancelled = true;
          break;
        }

        current = await _reload(current);
        final next = current.nextPendingWp;
        if (next == null) break;

        _progress(current.id, AutoRunPhase.executing,
            wp: next.index, message: 'Executing WP ${next.index} — ${next.title}');

        final handle = await executeWp(
          plan: current,
          index: next.index,
          preflight: first && preflight,
          onPreflight: onPreflight,
        );
        first = false;

        if (handle == null) {
          summary.cancelled = true;
          summary.notes.add('Preflight declined before WP ${next.index}.');
          break;
        }

        await _awaitJob(handle.job);
        current = await handle.completion;

        final res = handle.job.result;
        if (handle.job.status != JobStatus.success || res is! WpExecutionResult) {
          if (handle.job.status == JobStatus.cancelled) {
            summary.cancelled = true;
            break;
          }
          summary.failedWpIndex = next.index;
          summary.failureReason = handle.job.error ?? handle.job.outcome?.reasonLabel ?? 'job failed';
          break;
        }

        summary.executedWps.add(next.index);
        if (res.output.files.isEmpty) {
          summary.notes
              .add('WP ${next.index} returned no files — marked applied as a no-op; read its summary.');
        }

        _progress(current.id, AutoRunPhase.applying, wp: next.index, message: 'Applying WP ${next.index}');

        final inspections = await inspectWp(plan: current, result: res);
        final outcome =
            await applyWp(plan: current, result: res, inspections: inspections, commit: commitPerWp);
        current = outcome.plan;

        if (outcome.report.hasSkipped) {
          for (final s in outcome.report.skipped) {
            summary.notes.add('WP ${next.index} skipped file `${s.requestedPath}`: ${s.reason}');
          }
        }
        summary.commits.addAll(outcome.commits);
        summary.notes.addAll(outcome.commitErrors.map((e) => 'WP ${next.index} commit error: $e'));

        if (!outcome.markedApplied) {
          summary.failedWpIndex = next.index;
          summary.failureReason =
              'No file of WP ${next.index} could be applied (blocked or possible path mistakes). Fix manually, then continue.';
          break;
        }

        summary.appliedWps.add(next.index);
      }

      if (summary.succeeded && runReview && summary.executedWps.isNotEmpty) {
        _progress(current.id, AutoRunPhase.reviewing, message: 'Reviewing result against plan');

        final job = await review(plan: current, focus: reviewFocus, contextImages: contextImages);
        if (job != null) {
          await _awaitJob(job);
          final res = job.result;
          if (job.status == JobStatus.success && res is PlanReviewResult) {
            summary.reviewPassed = res.passed;
            if (res.hasFollowUps || res.output.manualTasksToVerify.isNotEmpty) {
              current = await appendFollowUps(plan: current, result: res);
              summary.followUpsAppended = res.output.followUpWorkPackages.length;
            }
          } else {
            summary.notes.add('Review job did not succeed: ${job.error ?? job.status.label}');
          }
        }
      }
    } finally {
      _progress(current.id, AutoRunPhase.done,
          message: summary.cancelled ? 'Auto-run cancelled' : 'Auto-run finished');
      await _persistMeta(current.projectRoot, {
        '${WorkPlanStore.workPlanDirRel(current.id)}/autorun_${DateTime.now().millisecondsSinceEpoch}.md':
            summary.toMarkdown(),
      });
    }

    return summary;
  }

  // ---------------------------------------------------------------------
  // Internals: stage execution, logging, checks
  // ---------------------------------------------------------------------

  /// One stage call with the API's retry semantics + wall time.
  Future<_StageRun> _runStage(
    AiDataSource ds,
    StructuredCallPart part, {
    required String stage,
    required String input,
    required _BuildContext bc,
    List<ContextImage> contextImages = const <ContextImage>[],
    String? conversationHistoryJson,
  }) async {
    var retries = 0;
    final sw = Stopwatch()..start();

    final result = await StructuredCallRetry.run<StructuredCallResult>(
      () => ds.executeStructured(
        part,
        input: input,
        projectFiles: bc.files,
        contextSections: bc.sections,
        contextImages: contextImages,
        conversationHistoryJson: conversationHistoryJson,
      ),
      onRetry: (attempt, error, wait) {
        retries++;
        print('WorkPlanService[$stage]: attempt $attempt failed ($error) — retrying in ${wait.inSeconds}s');
      },
    );

    sw.stop();
    return _StageRun(result: result, retries: retries, duration: sw.elapsed);
  }

  /// Append-only per-call log (the API's ai_call_log, file-based):
  /// `workplan_<id>/ai_calls.jsonl`. Never throws.
  Future<void> _logCall(String rootPath, String planId, String stage, _StageRun run, {int? wpIndex}) async {
    try {
      final file =
          File(_store.absPathFor(rootPath, '${WorkPlanStore.workPlanDirRel(planId)}/ai_calls.jsonl'));
      await file.parent.create(recursive: true);
      final line = jsonEncode({
        'at': DateTime.now().toIso8601String(),
        'stage': stage,
        if (wpIndex != null) 'wpIndex': wpIndex,
        'provider': AiSourceFactory.providerLabel(AiSourceFactory.effectiveProvider()),
        ...run.usage.toJson(),
        'durationMs': run.duration.inMilliseconds,
        'retries': run.retries,
      });
      await file.writeAsString('$line\n', mode: FileMode.append);
    } catch (e) {
      print('WorkPlanService: ai_calls.jsonl write failed: $e');
    }
  }

  String _summaryWithCheck(String changeSummary, List<String> warnings, _StageRun run) {
    final sb = StringBuffer(changeSummary.trim());
    if (warnings.isNotEmpty) {
      if (sb.isNotEmpty) sb.writeln('\n');
      sb
        ..writeln('### Plan check — ${warnings.length} warning(s)')
        ..writeln(warnings.map((w) => '- $w').join('\n'));
    }
    if (sb.isNotEmpty) sb.writeln();
    sb.write('_AI call: ${run.label}_');
    return sb.toString();
  }

  /// File-ownership sanity for pending/failed packages (the API's
  /// `_logOwnershipWarnings`): paths outside writable scopes, extensions the
  /// policy will not write, files owned by more than one package. Warn,
  /// never gate — the applier stays the fail-closed layer.
  List<String> _planFileWarnings(WorkPlan plan, ProjectConfigSnapshot snapshot) {
    final warnings = <String>[];
    final owners = <String, List<int>>{};
    final root = snapshot.effectiveRootPath;
    final writeScopes = snapshot.activeWriteFolderAbsPaths;

    for (final wp in plan.workPackages.where((w) => !w.isDone)) {
      for (final f in wp.files) {
        final d = PersistantFileHelper.inspectStrictInsideScopes(f,
            projectRoot: root, scopeFolderPaths: writeScopes);
        if (!d.isAllowed) {
          warnings.add('WP ${wp.index} lists "$f": ${d.reason}');
          continue;
        }
        if (!snapshot.isWriteEligibleRelativePath(d.normalizedRelativePath)) {
          warnings.add('WP ${wp.index} lists "$f": extension/name is not writable in its scope.');
          continue;
        }
        owners.putIfAbsent(d.normalizedRelativePath, () => <int>[]).add(wp.index);
      }
      for (final h in wp.hubFiles) {
        final d = PersistantFileHelper.inspectStrictInsideScopes(h,
            projectRoot: root, scopeFolderPaths: writeScopes);
        if (!d.isAllowed) warnings.add('WP ${wp.index} hub file "$h": ${d.reason}');
      }
    }

    for (final e in owners.entries) {
      if (e.value.length > 1) {
        warnings.add('"${e.key}" is owned by WP ${e.value.join(' and ')} — expect churn; consider hubFiles.');
      }
    }

    return warnings;
  }

  /// A `running` WP without an alive job (app restart, crash) would block the
  /// plan forever — reconcile to `failed` so it can be re-run.
  Future<WorkPlan> _reconcileRunning(WorkPlan plan) async {
    if (!plan.hasRunningWp) return plan;

    var current = plan;
    for (final wp in plan.workPackages.where((w) => w.status == WorkPackageStatus.running)) {
      final alive = _manager.jobs.any((j) =>
          j.type == JobType.wpExecute &&
          j.workPlanId == plan.id &&
          j.workPackageIndex == wp.index &&
          j.isActive);
      if (alive) continue;
      current = current.markWp(
        wp.index,
        status: WorkPackageStatus.failed,
        historyKind: 'wp_execute',
        historySummary:
            'WP ${wp.index} was marked running but no job is alive (app restart?) — marked failed; re-run it.',
      );
    }

    if (identical(current, plan)) return plan;
    return _store.save(current);
  }

  Future<WorkPlan> _reload(WorkPlan plan) async {
    return (await _store.load(plan.projectRoot, plan.id)) ?? plan;
  }

  Future<(_BuildContext?, GenerationJob?)> _resolveContextOrFailJob(
    String rootPath, {
    required JobType type,
    required String prompt,
  }) async {
    try {
      return (await _buildContext(rootPath), null);
    } catch (e) {
      final job = _manager.startFailedJob(
        type: type,
        prompt: prompt,
        basePathSnapshot: rootPath,
        errorMessage: 'Config Preflight Failed:\n$e',
      );
      return (null, job);
    }
  }

  Future<_BuildContext> _buildContext(String rootPath) async {
    final snapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(rootPath);
    ScopePolicyContext.requireWritableScope(snapshot);

    final files = await ProjectSnapshotBuilder.buildStructuredCoreSnapshot(
      rootPath: rootPath,
      scopeFolderPaths: snapshot.activeFolderAbsPaths,
      snapshot: snapshot,
    );

    final sections = <String>[];

    final scopeSection = ScopePolicyContext.buildSection(snapshot);
    if (scopeSection.trim().isNotEmpty) sections.add(scopeSection);

    final assets = await ProjectSnapshotBuilder.buildAssetListSnapshot(rootPath: rootPath);
    if (assets.trim().isNotEmpty) sections.add('### AVAILABLE ASSET LIST ### \n\n $assets');

    return _BuildContext(snapshot: snapshot, files: files, sections: sections);
  }

  Future<bool> _preflight(
    bool enabled,
    Future<bool> Function(String)? cb, {
    required String phase,
    required String rootPath,
    required _BuildContext bc,
  }) async {
    if (!enabled) return true;
    if (cb == null) {
      throw const WorkPlanServiceException('Preflight is enabled but no dialog callback is available.');
    }

    final text = AutoWarnDebugBuilder.build(
      phaseLabel: phase,
      anchorRootPath: rootPath,
      snapshot: bc.snapshot,
      scopeFolderPaths: bc.snapshot.activeFolderAbsPaths,
      projectFiles: bc.files,
    );

    return cb(text);
  }

  Future<AiDataSource> _dataSource(String rootPath, _BuildContext bc) async {
    final addIns = await ProjectConfigProvider.getAdditionalAiInstructions(
      rootPath,
      scopeFolderPath: bc.primaryScope,
      snapshot: bc.snapshot,
    );
    return AiSourceFactory.create(projectRoot: rootPath, additionalInstructions: addIns);
  }

  /// Returns true when the job was removed from the manager before finishing.
  Future<bool> _awaitJob(GenerationJob job) async {
    while (!job.isTerminal) {
      if (!_manager.jobs.any((j) => j.id == job.id)) return true;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    return false;
  }

  Future<void> _persistMeta(String rootPath, Map<String, String> files) async {
    for (final e in files.entries) {
      final rel = MetaStore.stripPlanningMetaPrefix(e.key);
      if (rel.trim().isEmpty) continue;
      try {
        await MetaStore.writeMetaFile(rootPath, rel, e.value);
      } catch (err) {
        print('WorkPlanService: failed to persist meta "$rel": $err');
      }
    }
  }

  /// Commits written files per repository containing them.
  Future<(List<String>, List<String>)> _commitApplied({
    required String effectiveRoot,
    required WorkPlanApplyReport report,
    required String message,
  }) async {
    final git = const GitClient();
    final byRepo = <String, List<String>>{};
    final errors = <String>[];
    final repoByDir = <String, String?>{};

    for (final a in report.applied) {
      final abs = '$effectiveRoot/${a.relPath}';
      final dir = _parent(abs);

      String? repo;
      if (repoByDir.containsKey(dir)) {
        repo = repoByDir[dir];
      } else {
        repo = await GitRepoResolver.repoRootForPath(dir, git: git);
        repoByDir[dir] = repo;
      }

      if (repo == null) {
        errors.add('"${a.relPath}" is not inside a git repository; not committed.');
        continue;
      }

      final rel = abs.startsWith('$repo/') ? abs.substring(repo.length + 1) : abs;
      byRepo.putIfAbsent(repo, () => <String>[]).add(rel);
    }

    final commits = <String>[];

    for (final entry in byRepo.entries) {
      final repo = entry.key;
      try {
        final add = await git.run(['add', '--', ...entry.value], workingDirectory: repo);
        if (!add.isSuccess) {
          errors.add('git add failed in $repo: ${_gitErr(add)}');
          continue;
        }

        final commit = await git.run(['commit', '-m', message], workingDirectory: repo);
        if (commit.isSuccess) {
          commits.add('${_basename(repo)}: $message');
        } else if (_nothingToCommit(commit)) {
          errors.add('nothing to commit in $repo');
        } else {
          errors.add('git commit failed in $repo: ${_gitErr(commit)}');
        }
      } catch (e) {
        errors.add('git error in $repo: $e');
      }
    }

    return (commits, errors);
  }

  void _progress(String planId, AutoRunPhase phase, {int? wp, String message = ''}) {
    autoRunNotifier.value =
        AutoRunProgress(planId: planId, phase: phase, currentWpIndex: wp, message: message);
  }

  static bool _nothingToCommit(GitResult r) {
    final c = '${r.stdout}\n${r.stderr}'.toLowerCase();
    return c.contains('nothing to commit') ||
        c.contains('working tree clean') ||
        c.contains('no changes added');
  }

  static String _gitErr(GitResult r) {
    final e = r.stderr.trim();
    if (e.isNotEmpty) return e;
    final o = r.stdout.trim();
    return o.isEmpty ? 'exit code ${r.exitCode}' : o;
  }

  static String _parent(String path) {
    final n = path.replaceAll('\\', '/');
    final idx = n.lastIndexOf('/');
    return idx <= 0 ? n : n.substring(0, idx);
  }

  static String _basename(String path) {
    final n = path.replaceAll('\\', '/');
    final idx = n.lastIndexOf('/');
    return idx == -1 ? n : n.substring(idx + 1);
  }
}

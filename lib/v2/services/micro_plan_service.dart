import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/v2/blockers/blocker_runner.dart';
import 'package:ai_project_shaper/v2/blockers/dependency_reconciler.dart';
import 'package:ai_project_shaper/v2/context/context_selector.dart';
import 'package:ai_project_shaper/v2/context/surface_extractor.dart';
import 'package:ai_project_shaper/v2/gate/verify_command_runner.dart';
import 'package:ai_project_shaper/v2/log/micro_call_log.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:ai_project_shaper/v2/routing/stage_router.dart';
import 'package:ai_project_shaper/v2/routing/v2_config.dart';
import 'package:ai_project_shaper/v2/services/micro_results.dart';
import 'package:ai_project_shaper/v2/services/micro_review_service.dart';
import 'package:ai_project_shaper/v2/services/micro_run_context.dart';
import 'package:ai_project_shaper/v2/services/micro_wp_runner.dart';
import 'package:ai_project_shaper/v2/stages/v2_stages.dart';
import 'package:ai_project_shaper/v2/store/blocker_store.dart';
import 'package:ai_project_shaper/v2/store/micro_plan_store.dart';
import 'package:ai_project_shaper/v2/store/workspace_store.dart';
import 'package:flutter/foundation.dart';

export 'package:ai_project_shaper/v2/services/micro_results.dart';
export 'package:ai_project_shaper/v2/services/micro_review_service.dart';
export 'package:ai_project_shaper/v2/services/micro_run_context.dart';
export 'package:ai_project_shaper/v2/services/micro_wp_runner.dart';

/// Micro Shaper v2: the orchestration — spec craft → checkpoint → plan craft
/// with contracts (v2.1: declared dependencies → blocker tasks) → per-WP
/// execute/apply/gate/verify/fix/commit → final gates → map-reduce review.
/// Every AI stage is one job in the v1 job list (`v2 · …` title suffix); the
/// plan is a normal v1 [WorkPlan] plus the [MicroPlan] sidecar, so the v1
/// panel and result views can open everything.
///
/// v2.1: open blocker tasks (of the plan or without a plan) pause a run in
/// phase `blocked` before the next WP — exactly like the spec checkpoint;
/// [continueAfterCheckpoint] re-checks the manifests and resumes.
///
/// Guard errors throw [MicroPlanServiceException]; config/scope failures
/// become failed jobs like v1.
class MicroPlanService {
  MicroPlanService._();

  static final MicroPlanService instance = MicroPlanService._();

  WorkPlanStore get _store => WorkPlanStore.instance;
  MicroPlanStore get _microStore => MicroPlanStore.instance;
  AiCodeJobManager get _manager => AiCodeJobManager.instance;

  /// Progress of the current run for the Micro Shaper page. Null = no run.
  final ValueNotifier<MicroRunProgress?> progressNotifier = ValueNotifier<MicroRunProgress?>(null);

  bool _cancelRequested = false;

  bool get isRunning => progressNotifier.value?.isActive ?? false;

  /// Requests cancellation; honoured between WPs and between fix rounds.
  void cancel() {
    _cancelRequested = true;
  }

  // ---------------------------------------------------------------------
  // Stage: spec craft
  // ---------------------------------------------------------------------

  /// Crafts spec + ledger from [intent] (+ optional conversation) into a NEW
  /// v1 plan (no work packages yet) with a sidecar, makes it active. With
  /// [checkpoint] (default: `v2_config.checkpointAfterSpec`) the sidecar
  /// stays `specPending` until [acceptSpec]. A workspace anchor contributes
  /// its project list as a `### WORKSPACE ###` block of the intent.
  Future<GenerationJob> craftSpec({
    required String rootPath,
    required String intent,
    String? conversationId,
    List<ContextImage> contextImages = const <ContextImage>[],
    bool? checkpoint,
    String? myNote,
  }) async {
    final text = intent.trim();
    if (text.isEmpty) {
      throw const MicroPlanServiceException('Enter what you want to build before crafting a spec.');
    }

    final resolved = await _resolveContextOrFailJob(rootPath,
        type: JobType.planCraft, prompt: text, titleSuffix: 'v2 · spec');
    if (resolved.$2 != null) return resolved.$2!;
    final ctx = resolved.$1!;

    final config = await V2ConfigStore.load();
    final table = await StageRouter.instance.load();
    final useCheckpoint = checkpoint ?? config.checkpointAfterSpec;

    final convId = (conversationId ?? '').trim();
    String? historyJson;
    if (convId.isNotEmpty) {
      final raw = await ConversationManager.instance.buildHistoryJsonForIds([convId], rootPath);
      final t = raw.trim();
      if (t.isNotEmpty && t != '[]') historyJson = t;
    }

    final ws = await _workspaceFor(rootPath);
    final planId = WorkPlan.newId();
    final caller = MicroStageCaller(rootPath: rootPath, planId: planId);
    final input = SpecCraftPart.buildInput(
      intent: _withWorkspaceBlock(text, ws),
      hasConversation: historyJson != null,
      myNote: myNote,
    );

    return _manager.startJob(
      type: JobType.planCraft,
      prompt: text,
      titleSuffix: 'v2 · spec',
      basePathSnapshot: rootPath,
      configSnapshot: ctx.snapshot,
      workPlanId: planId,
      generator: (_) async {
        final selection = ContextSelector.select(
          snapshot: ctx.files,
          map: ctx.map,
          mode: table.targetFor(V2Stage.specCraft).contextMode,
          budgetTokens: config.contextBudgetTokens,
        );

        final run = await caller.call(
          V2Stage.specCraft,
          const SpecCraftPart(),
          input: input,
          selection: selection,
          ctx: ctx,
          contextImages: contextImages,
          conversationHistoryJson: historyJson,
        );

        final draft = SpecCraftPart.parse(run.result.json);
        if (draft.requirements.isEmpty && draft.systemSpec.trim().isEmpty) {
          throw const MicroPlanServiceException(
            'The spec-craft call returned neither a system spec nor requirements. Sharpen the intent and try again.',
          );
        }

        var plan = WorkPlan.fromDraft(
          draft.toPlanDraft(),
          projectRoot: rootPath,
          configName: ctx.snapshot.configName,
          scopeRelPaths: ctx.snapshot.activeFolderRelPaths,
          sourceConversationId: convId.isEmpty ? null : convId,
          prompt: text,
          id: planId,
        );

        var micro = MicroPlan.forPlan(plan, moneyMoment: draft.moneyMoment)
            .withSpecAndRequirements(draft.systemSpec, draft.requirements)
            .withRoutingSnapshot(table.toSnapshot())
            .logStage(run.entry);
        if (!useCheckpoint) micro = micro.acceptSpec();

        plan = plan.addHistory(
          'v2_spec',
          summary: 'v2 spec crafted: ${draft.requirements.length} requirement(s) (${draft.mustCount} must), '
              '${draft.assumptions.length} assumption(s), ${draft.assetManifest.length} planned asset(s) · '
              'checkpoint ${useCheckpoint ? 'pending' : 'skipped'}'
              '${ws == null ? '' : ' · workspace ${ws.name} (${ws.projects.length} project(s))'} · ${run.label}',
        );

        await _store.save(plan);
        await _microStore.save(micro);
        await _store.setActive(rootPath, plan.id);
        await _writeSpecLatest(rootPath, planId, draft);

        return SpecCraftResult(
          planId: planId,
          plan: plan,
          draft: draft,
          micro: micro,
          callLabel: run.label,
          commitMessage:
              run.result.commitMessage.isEmpty ? 'v2 spec for "${plan.name}"' : run.result.commitMessage,
          rawJson: run.result.rawResponseJson,
        );
      },
    );
  }

  /// The human checkpoint: optional edits of spec/ledger, then the sidecar
  /// is frozen as the truth every later stage works against.
  Future<(WorkPlan, MicroPlan)> acceptSpec(
    WorkPlan plan, {
    String? editedSpec,
    List<Requirement>? editedRequirements,
  }) async {
    var current = await _reloadPlan(plan);
    var micro = await loadOrCreateMicro(current);

    if (editedSpec != null || editedRequirements != null) {
      micro = micro.withSpecAndRequirements(
          editedSpec ?? micro.systemSpec, editedRequirements ?? micro.requirements);
    }
    micro = micro.acceptSpec();

    current = current.addHistory(
      'v2_spec_accepted',
      summary: 'Spec + ledger accepted at the checkpoint (${micro.requirements.length} requirement(s), '
          '${micro.mustCount} must)${editedSpec != null || editedRequirements != null ? ' — edited by hand' : ''}.',
    );

    micro = await _microStore.save(micro);
    current = await _store.save(current);
    if (progressNotifier.value?.isPaused ?? false) {
      _setProgress(current.id, MicroRunPhase.idle, message: 'Spec accepted');
    }
    return (current, micro);
  }

  // ---------------------------------------------------------------------
  // Stage: plan craft
  // ---------------------------------------------------------------------

  /// Crafts the work packages + contracts from the accepted spec into the
  /// existing plan (`plan.workPackages` replaced, contracts on the sidecar).
  /// v2.1: the contracts' declared dependencies are diffed against the
  /// read-only manifests; missing packages become one blocker task per
  /// project in the workspace's `blockers.json` (origin `plan`).
  Future<GenerationJob> craftPlan(WorkPlan plan, {String? hint}) async {
    final current = await _reloadPlan(plan);
    final micro = await loadOrCreateMicro(current);

    if (!micro.specAccepted) {
      throw const MicroPlanServiceException(
          'The spec is not accepted yet — accept it at the checkpoint before crafting the plan.');
    }
    if (current.hasRunningWp) {
      throw const MicroPlanServiceException('A work package is running. Wait for it before re-planning.');
    }

    final root = current.projectRoot;
    final promptLabel = 'v2 plan for "${current.name}"';

    final resolved = await _resolveContextOrFailJob(root,
        type: JobType.planCraft, prompt: promptLabel, titleSuffix: 'v2 · plan', workPlanId: current.id);
    if (resolved.$2 != null) return resolved.$2!;
    final ctx = resolved.$1!;

    final config = await V2ConfigStore.load();
    final table = await StageRouter.instance.load();
    final projects = await _projectsFor(root, current.id, ctx);
    final caller = MicroStageCaller(rootPath: root, planId: current.id);

    final input = MicroPlanCraftPart.buildInput(
      micro: micro,
      planName: current.name,
      goal: current.goal,
      assumptions: current.assumptions,
      visualStrategy: current.visualStrategy,
      assetManifest: current.assetManifest,
      projects: projects,
      myNote: hint,
    );

    return _manager.startJob(
      type: JobType.planCraft,
      prompt: promptLabel,
      titleSuffix: 'v2 · plan',
      basePathSnapshot: root,
      configSnapshot: ctx.snapshot,
      workPlanId: current.id,
      generator: (_) async {
        final selection = ContextSelector.select(
          snapshot: ctx.files,
          map: ctx.map,
          mode: table.targetFor(V2Stage.planCraft).contextMode,
          budgetTokens: config.contextBudgetTokens,
        );

        final run = await caller.call(
          V2Stage.planCraft,
          const MicroPlanCraftPart(),
          input: input,
          selection: selection,
          ctx: ctx,
        );

        final draft = MicroPlanCraftPart.parse(run.result.json);
        if (draft.isEmpty) {
          throw const MicroPlanServiceException(
            'The plan-craft call returned no work packages. Sharpen the spec or add a note, then craft again.',
          );
        }

        var latest = await _reloadPlan(current);
        latest = latest.copyWith(workPackages: draft.workPackages).withComputedStatus();
        for (final w in draft.workPackages) {
          if (w.manualTasks.isNotEmpty) latest = latest.addManualTasks(w.manualTasks, wpIndex: w.index);
        }

        var latestMicro = (await _microStore.load(root, current.id)) ?? micro;
        latestMicro = latestMicro.withContracts(draft.contracts).logStage(run.entry);

        // v2.1: declared dependencies vs the read-only manifests → blocker tasks.
        final ws = await _workspaceFor(root);
        var blockers = await DependencyReconciler.reconcilePlan(latestMicro, ctx.snapshot, ws);
        if (blockers.isNotEmpty) {
          final ids = blockers.map((t) => t.id).toSet();
          final stored = await BlockerStore.instance.add(root, blockers);
          blockers = stored.where((t) => ids.contains(t.id)).toList(growable: false);
        }
        final blockerNote = blockers.isEmpty ? '' : ' · ${blockers.length} dependency blocker(s) created';

        latest = latest.addHistory(
          'v2_plan',
          prompt: (hint ?? '').trim(),
          summary: draft.changeSummary.trim().isEmpty
              ? 'v2 plan crafted with ${draft.workPackages.length} work package(s) and ${draft.contracts.length} contract(s) · ${run.label}$blockerNote'
              : '${draft.changeSummary.trim()}\n\n_AI call: ${run.label}${blockerNote}_',
        );

        final warnings = <String>[
          ...latestMicro.coverageWarnings(),
          ..._fileOwnershipWarnings(latest, ctx.snapshot),
        ];
        if (warnings.isNotEmpty) {
          latest = latest.addHistory('plan_check', summary: warnings.map((w) => '- $w').join('\n'));
        }

        if (blockers.isNotEmpty) {
          latest = latest.addHistory(
            'v2_blockers',
            summary:
                '${blockers.length} dependency blocker(s) created — the run pauses before execution until they are done or skipped:\n'
                '${blockers.map(microBlockerLine).join('\n')}',
          );
        }

        latest = await _store.save(latest);
        latestMicro = await _microStore.save(latestMicro);

        return MicroPlanCraftResult(
          plan: latest,
          micro: latestMicro,
          changeSummary: draft.changeSummary,
          coverageWarnings: warnings,
          blockersCreated: blockers,
          callLabel: run.label,
          commitMessage:
              run.result.commitMessage.isEmpty ? 'v2 plan for "${latest.name}"' : run.result.commitMessage,
          rawJson: run.result.rawResponseJson,
        );
      },
    );
  }

  // ---------------------------------------------------------------------
  // Stage: one WP
  // ---------------------------------------------------------------------

  /// Runs the next pending WP through the v2 loop. [ctx]/[config] may be
  /// shared across WPs of one run (kept hot by the runner). Refuses while
  /// blocker tasks of the plan (or plan-less ones) are open (v2.1).
  Future<MicroWpRun> runNextWp(
    WorkPlan plan, {
    String? hint,
    MicroRunContext? ctx,
    V2Config? config,
  }) async {
    final current = await _reloadPlan(plan);
    if (current.hasRunningWp) {
      throw const MicroPlanServiceException('Another work package is running. Wait for it first.');
    }
    final next = current.nextPendingWp;
    if (next == null) {
      throw const MicroPlanServiceException('No pending work package left. Review or re-plan.');
    }

    final micro = await loadOrCreateMicro(current);
    final root = current.projectRoot;

    MicroRunContext runCtx;
    if (ctx != null) {
      runCtx = ctx;
    } else {
      final resolved = await _resolveContextOrFailJob(root,
          type: JobType.wpExecute,
          prompt: 'WP ${next.index} — ${next.title}',
          titleSuffix: 'v2 · WP ${next.index}',
          workPlanId: current.id,
          workPackageIndex: next.index);
      if (resolved.$2 != null) {
        return MicroWpRun(
          job: resolved.$2!,
          completion: Future.value(MicroWpRunOutcome(
            plan: current,
            micro: micro,
            wpIndex: next.index,
            succeeded: false,
            failureReason: 'Config preflight failed',
          )),
        );
      }
      runCtx = resolved.$1!;
    }

    final cfg = config ?? await V2ConfigStore.load();
    await StageRouter.instance.load();

    // v2.1: re-check the manifests behind done dependency tasks, then refuse
    // while anything is open (assumption a4: Next WP refuses while blocked).
    await DependencyReconciler.recheckDone(root, runCtx.snapshot);
    final open = await _openBlockers(root, current.id, cfg);
    if (open.isNotEmpty) {
      throw MicroPlanServiceException(
          '${open.length} blocker task(s) open — run or skip them first: ${_titlesOf(open)}');
    }

    return MicroWpRunner.run(
      plan: current,
      micro: micro,
      wp: next,
      ctx: runCtx,
      config: cfg,
      hint: hint,
      onProgress: (phase, attempt, message) {
        if (isRunning) _setProgress(current.id, phase, wp: next.index, attempt: attempt, message: message);
      },
      shouldAbort: () => _cancelRequested,
    );
  }

  // ---------------------------------------------------------------------
  // End to end
  // ---------------------------------------------------------------------

  /// The value-moment path: spec → (checkpoint) → plan → all WPs → final
  /// gates → review. Returns early with `pausedAtCheckpoint` when the spec
  /// awaits acceptance, with `pausedForBlockers` when blocker tasks are open;
  /// [continueAfterCheckpoint] resumes both. [unattended] skips the checkpoint.
  Future<MicroRunSummary> runAll({
    required String rootPath,
    required String intent,
    String? conversationId,
    List<ContextImage> contextImages = const <ContextImage>[],
    bool unattended = false,
    String reviewFocus = '',
    String? myNote,
  }) async {
    if (isRunning) throw const MicroPlanServiceException('A v2 run is already in progress.');

    _cancelRequested = false;
    final summary = MicroRunSummary();
    _setProgress('', MicroRunPhase.spec, message: 'Crafting spec + ledger');

    GenerationJob job;
    try {
      job = await craftSpec(
        rootPath: rootPath,
        intent: intent,
        conversationId: conversationId,
        contextImages: contextImages,
        checkpoint: unattended ? false : null,
        myNote: myNote,
      );
    } catch (e) {
      summary.failureReason = 'spec craft: $e';
      _setProgress('', MicroRunPhase.done, message: summary.resultLabel);
      return summary;
    }

    await _awaitJob(job);
    final res = job.result;
    if (job.status != JobStatus.success || res is! SpecCraftResult) {
      summary.failureReason =
          'spec craft failed: ${job.error ?? job.outcome?.reasonLabel ?? job.status.label}';
      _setProgress(job.workPlanId ?? '', MicroRunPhase.done, message: summary.resultLabel);
      return summary;
    }

    summary.planId = res.planId;
    summary.planName = res.plan.name;

    if (res.checkpointPending) {
      summary.pausedAtCheckpoint = true;
      _setProgress(res.planId, MicroRunPhase.checkpoint, message: 'Spec + ledger await your acceptance');
      return summary;
    }

    return _continue(res.plan, reviewFocus: reviewFocus, summary: summary);
  }

  /// Resumes a run paused at the checkpoint or on open blockers: re-checks
  /// the manifests behind done dependency tasks, refuses while blockers are
  /// still open, then plan craft → WPs → gates → review.
  Future<MicroRunSummary> continueAfterCheckpoint(WorkPlan plan, {String reviewFocus = ''}) async {
    if (isRunning) throw const MicroPlanServiceException('A v2 run is already in progress.');
    final current = await _reloadPlan(plan);
    final micro = await loadOrCreateMicro(current);
    if (!micro.specAccepted) {
      throw const MicroPlanServiceException('Accept the spec at the checkpoint first.');
    }

    final root = current.projectRoot;
    final progress = progressNotifier.value;
    final resumedAfterBlockers =
        progress != null && progress.phase == MicroRunPhase.blocked && progress.planId == current.id;

    MicroRunContext ctx;
    try {
      ctx = await MicroRunContext.build(root);
    } catch (e) {
      throw MicroPlanServiceException('Config preflight failed:\n$e');
    }

    final config = await V2ConfigStore.load();
    await DependencyReconciler.recheckDone(root, ctx.snapshot);
    final open = await _openBlockers(root, current.id, config);
    if (open.isNotEmpty) {
      throw MicroPlanServiceException(
          '${open.length} blocker task(s) open — run or skip them first: ${_titlesOf(open)}');
    }

    _cancelRequested = false;
    final summary = MicroRunSummary()
      ..planId = current.id
      ..planName = current.name;
    return _continue(
      current,
      reviewFocus: reviewFocus,
      summary: summary,
      ctx: ctx,
      resumedAfterBlockers: resumedAfterBlockers,
    );
  }

  Future<MicroRunSummary> _continue(
    WorkPlan plan, {
    required String reviewFocus,
    required MicroRunSummary summary,
    MicroRunContext? ctx,
    bool resumedAfterBlockers = false,
  }) async {
    var current = await _reloadPlan(plan);
    final root = current.projectRoot;
    summary.planId = current.id;
    summary.planName = current.name;

    try {
      final config = await V2ConfigStore.load();

      if (current.workPackages.isEmpty) {
        _setProgress(current.id, MicroRunPhase.planning, message: 'Crafting work packages + contracts');
        final job = await craftPlan(current);
        await _awaitJob(job);
        if (job.status != JobStatus.success) {
          summary.failureReason =
              'plan craft failed: ${job.error ?? job.outcome?.reasonLabel ?? job.status.label}';
          return summary;
        }
        current = await _reloadPlan(current);
        summary.planName = current.name;
      }

      if (_cancelRequested) {
        summary.cancelled = true;
        return summary;
      }

      final runCtx = ctx ?? await MicroRunContext.build(root);
      await StageRouter.instance.load();
      var micro = await loadOrCreateMicro(current);
      final writtenAll = <String>{};

      while (true) {
        if (_cancelRequested) {
          summary.cancelled = true;
          break;
        }
        current = await _reloadPlan(current);

        // v2.1: open blocker tasks — plan-level dependencies right after plan
        // craft, WP-level declarations of the WP just applied, bootstrap and
        // manual ones without a plan — pause the run before the next WP
        // (assumptions a4, a7). Safe ones run inline when the config allows.
        final open = await _openBlockers(root, current.id, config);
        if (open.isNotEmpty) {
          summary.pausedForBlockers = true;
          summary.openBlockers = open.length;
          summary.blockerTitles = open.map((t) => t.label).toList(growable: false);
          summary.notes
              .add('Run paused before the next WP: ${open.length} blocker task(s) open — ${_titlesOf(open)}');
          break;
        }

        final next = current.nextPendingWp;
        if (next == null) break;

        _setProgress(current.id, MicroRunPhase.executing,
            wp: next.index, message: 'WP ${next.index} — ${next.title}');
        final planId = current.id;

        final run = await MicroWpRunner.run(
          plan: current,
          micro: micro,
          wp: next,
          ctx: runCtx,
          config: config,
          onProgress: (phase, attempt, message) =>
              _setProgress(planId, phase, wp: next.index, attempt: attempt, message: message),
          shouldAbort: () => _cancelRequested,
        );

        final outcome = await run.completion;
        current = outcome.plan;
        micro = outcome.micro;

        summary.notes.addAll(outcome.notes.map((n) => 'WP ${next.index}: $n'));
        summary.commits.addAll(outcome.commits);

        if (!outcome.succeeded) {
          if (outcome.cancelled) {
            summary.cancelled = true;
          } else {
            summary.failedWpIndex = next.index;
            summary.failureReason = outcome.failureReason;
          }
          break;
        }

        summary.executedWps.add(next.index);
        summary.appliedWps.add(next.index);
        summary.attemptsByWp[next.index] = outcome.attempts;
        summary.verifyPassedByWp[next.index] = outcome.verifyPassed;
        summary.gatesGreenByWp[next.index] = outcome.gatesGreen;
        writtenAll.addAll(outcome.writtenPaths);
      }

      final runFinished = !summary.pausedForBlockers && !summary.cancelled && summary.failedWpIndex == null;

      // Final gates + review when WPs ran in this pass — or when the pass
      // resumes a run that paused on blockers after its last WP (the deferred
      // compile check of assumption a4 must still happen).
      final finalize = runFinished &&
          (summary.executedWps.isNotEmpty || (resumedAfterBlockers && micro.allWrittenPaths.isNotEmpty));

      if (finalize) {
        // Final gates for every project that received writes — in this run
        // AND in earlier stepped WPs / continuations (sidecar record).
        _setProgress(current.id, MicroRunPhase.gating, message: 'Final gates');
        final cumulativeWrites = <String>{...writtenAll, ...micro.allWrittenPaths};
        final targets = VerifyCommandRunner.gatesFor(
          writtenRelPaths: cumulativeWrites,
          snapshot: runCtx.snapshot,
          config: config,
        );
        final finalGates = await VerifyCommandRunner.runAll(targets, timeout: config.gateTimeout, attempt: 0);
        for (final g in finalGates) {
          micro = micro.recordGate(0, g);
        }
        micro = await _microStore.save(micro);
        summary.finalGates.addAll(finalGates);

        // Map-reduce review.
        _setProgress(current.id, MicroRunPhase.reviewing, message: 'Reviewing against spec + ledger');
        final reviewPlanId = current.id;
        final review = await MicroReviewService.instance.review(
          plan: current,
          micro: micro,
          ctx: runCtx,
          focus: reviewFocus,
          finalGates: finalGates,
          onProgress: (m) => _setProgress(reviewPlanId, MicroRunPhase.reviewing, message: m),
        );
        final ro = await review.completion;
        current = ro.plan;
        micro = ro.micro;

        final result = ro.result;
        if (result != null) {
          summary.reviewPassed = result.passed;
          summary.followUpsAppended = result.output.output.followUpWorkPackages.length;
          summary.seamConflicts.addAll(result.output.seamConflicts);
        } else {
          summary.failureReason = 'review did not complete: ${ro.failureReason ?? 'unknown'}';
          summary.notes.add('Review job did not succeed: ${ro.failureReason ?? 'unknown'}');
        }
      }

      summary.requirementCount = micro.requirements.length;
      summary.mustCount = micro.mustCount;
      summary.mustSatisfied = micro.requirements.where((q) => q.isMust && q.isSatisfied).length;
      summary.satisfiedCount = micro.satisfiedCount;
      summary.stats = MicroCallStats.from(await MicroCallLog.read(root, current.id));
    } catch (e) {
      summary.failureReason ??= '$e';
      summary.notes.add('Run aborted: $e');
    } finally {
      if (summary.pausedForBlockers) {
        _setProgress(current.id, MicroRunPhase.blocked,
            message:
                '${summary.openBlockers} blocker task(s) open — run them from the sheet, then Continue run');
      } else {
        _setProgress(current.id, MicroRunPhase.done, message: summary.resultLabel);
      }
      final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
      await _persistMeta(root, '${MicroPlanStore.microDirRel(current.id)}/run_$ts.md', summary.toMarkdown());
    }

    return summary;
  }

  // ---------------------------------------------------------------------
  // Calibration
  // ---------------------------------------------------------------------

  /// Verifies a stored `wp_NN_output.json` against its contract with the
  /// routed `wp_verify` model — the mutation test. Never touches the ledger;
  /// the verdict is persisted as `micro/wp_NN_verify_calibration_<ts>.json`.
  /// Runs through the same tool validation as a real round (criteria
  /// completeness, citations inside the attached files, id linking).
  Future<WpVerifyResult> verifyStoredOutput({
    required WorkPlan plan,
    required int wpIndex,
    WpContract? contract,
  }) async {
    final current = await _reloadPlan(plan);
    final root = current.projectRoot;

    final wp = current.wpByIndex(wpIndex);
    if (wp == null) {
      throw MicroPlanServiceException('Work package $wpIndex does not exist in "${current.name}".');
    }

    final output = await _store.readWpOutput(root, current.id, wpIndex);
    if (output == null) {
      throw MicroPlanServiceException(
          'No stored output for WP $wpIndex (wp_${wpIndex.toString().padLeft(2, '0')}_output.json).');
    }

    final micro = await loadOrCreateMicro(current);
    final effectiveContract = contract ?? micro.contractFor(wpIndex) ?? WpContract.fromLegacy(wp);

    final ctx = await MicroRunContext.build(root);
    final config = await V2ConfigStore.load();
    await StageRouter.instance.load();

    // The OUTPUT files replace same-path snapshot files — we verify the stored
    // output, not whatever is on disk right now.
    final outputPaths = <String>[];
    final outputFiles = <ProjectFile>[];
    for (final f in output.files) {
      final rel = v2NormRel(f.fileName);
      if (rel.isEmpty || outputPaths.contains(rel)) continue;
      outputPaths.add(rel);
      outputFiles.add(ProjectFile(filePath: rel, content: f.code));
    }
    final replaced = outputPaths.toSet();
    final files = <ProjectFile>[
      ...ctx.files.where((f) => !replaced.contains(v2NormRel(f.filePath))),
      ...outputFiles,
    ]..sort((a, b) => a.filePath.toLowerCase().compareTo(b.filePath.toLowerCase()));
    final map = SurfaceExtractor.buildMap(files, cache: ctx.surfaceCache);

    final selection =
        ContextSelector.forFiles(files, map, outputPaths, budgetTokens: config.contextBudgetTokens);
    final surfaceFiles = selection.hasSurface ? map.paths.difference(selection.fullPaths.toSet()).length : 0;

    final mustIds = <String>[];
    for (final id in effectiveContract.requirementIds) {
      final q = micro.requirementById(id);
      if (q != null && q.isMust) mustIds.add(q.id);
    }

    final input = WpVerifyPart.buildInput(
      wp: wp,
      contract: effectiveContract,
      micro: micro,
      deliveredFiles: outputPaths,
      executorSummary: output.summary,
      attempt: 1,
    );

    final caller = MicroStageCaller(rootPath: root, planId: current.id);

    final job = _manager.startJob(
      type: JobType.wpExecute,
      prompt: 'Verify stored output of WP $wpIndex — ${wp.title} (calibration)',
      titleSuffix: 'v2 · verify WP $wpIndex (calibration)',
      basePathSnapshot: root,
      configSnapshot: ctx.snapshot,
      workPlanId: current.id,
      workPackageIndex: wpIndex,
      generator: (_) async {
        final run = await caller.call(
          V2Stage.wpVerify,
          const WpVerifyPart(),
          input: input,
          selection: selection,
          ctx: ctx,
          wpIndex: wpIndex,
          surfaceFilesOverride: surfaceFiles,
        );
        final verify = WpVerifyPart.parse(
          run.result.json,
          attempt: 1,
          mustRequirementIds: mustIds,
          contractCriteria: effectiveContract.acceptanceCriteria,
          contractRequirementIds: effectiveContract.requirementIds,
          attachedFiles: selection.fullFiles,
        );
        return MicroVerifyCalibrationResult(
          planId: current.id,
          wpIndex: wpIndex,
          wpTitle: wp.title,
          verify: verify,
          deliveredFiles: outputPaths,
          callLabel: run.label,
          commitMessage: 'v2 verify calibration WP $wpIndex',
          rawJson: run.result.rawResponseJson,
        );
      },
    );

    await _awaitJob(job);
    final res = job.result;
    if (job.status == JobStatus.success && res is MicroVerifyCalibrationResult) return res.verify;
    throw MicroPlanServiceException(
      'Verify calibration failed: ${job.error ?? job.outcome?.reasonLabel ?? job.status.label}',
    );
  }

  // ---------------------------------------------------------------------
  // Sidecar helpers
  // ---------------------------------------------------------------------

  /// The plan's sidecar, or a fresh accepted one for a plan that never had
  /// one (a v1-crafted plan run through v2 for the A/B — nothing to accept).
  Future<MicroPlan> loadOrCreateMicro(WorkPlan plan) async {
    final existing = await _microStore.load(plan.projectRoot, plan.id);
    if (existing != null) return existing;
    return MicroPlan.forPlan(plan).acceptSpec();
  }

  // ---------------------------------------------------------------------
  // Blockers (v2.1)
  // ---------------------------------------------------------------------

  /// The workspace of [root] (anchor folder), null for non-workspace roots.
  Future<Workspace?> _workspaceFor(String root) => WorkspaceStore.instance.load(root);

  /// Open blocker tasks of [planId] plus the plan-less ones (bootstrap,
  /// blueprint, manual). With `autoRunSafeBlockers` the safe open ones are run
  /// first (assumption a3) and the list re-read.
  Future<List<BlockerTask>> _openBlockers(String root, String planId, V2Config config) async {
    var open = await BlockerStore.instance.open(root, planId: planId);
    if (open.isNotEmpty && config.autoRunSafeBlockers && open.any((t) => t.isAutoRunnable)) {
      await BlockerRunner.runAllSafe(root, open, config: config);
      open = await BlockerStore.instance.open(root, planId: planId);
    }
    return open;
  }

  static String _titlesOf(List<BlockerTask> tasks) => tasks
      .map((t) => t.projectName.trim().isEmpty ? t.title : '${t.projectName.trim()}: ${t.title}')
      .join('; ');

  /// [intent] plus a `### WORKSPACE ###` block (projects, kinds, roles, gates,
  /// core risk) when the anchor is a workspace — SpecCraftPart.buildInput has
  /// no slot for it, so it travels inside the intent text.
  static String _withWorkspaceBlock(String intent, Workspace? ws) {
    if (ws == null || ws.projects.isEmpty) return intent;
    return '${intent.trimRight()}\n\n'
        '### WORKSPACE (the projects this build lands in — folder = first path segment of every file, kind, role, gate) ###\n'
        '${ws.toContextMarkdown().trim()}\n'
        '### END WORKSPACE ###';
  }

  // ---------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------

  Future<WorkPlan> _reloadPlan(WorkPlan plan) async {
    return (await _store.load(plan.projectRoot, plan.id)) ?? plan;
  }

  Future<(MicroRunContext?, GenerationJob?)> _resolveContextOrFailJob(
    String rootPath, {
    required JobType type,
    required String prompt,
    required String titleSuffix,
    String? workPlanId,
    int? workPackageIndex,
  }) async {
    try {
      return (await MicroRunContext.build(rootPath), null);
    } catch (e) {
      final job = _manager.startJob(
        type: type,
        prompt: prompt,
        titleSuffix: titleSuffix,
        basePathSnapshot: rootPath,
        workPlanId: workPlanId,
        workPackageIndex: workPackageIndex,
        generator: (_) async => throw MicroPlanServiceException('Config Preflight Failed:\n$e'),
      );
      return (null, job);
    }
  }

  /// Returns true when the job was removed from the manager before finishing.
  Future<bool> _awaitJob(GenerationJob job) async {
    while (!job.isTerminal) {
      if (!_manager.jobs.any((j) => j.id == job.id)) return true;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    return false;
  }

  void _setProgress(String planId, MicroRunPhase phase, {int? wp, int? attempt, String message = ''}) {
    progressNotifier.value = MicroRunProgress(
      planId: planId,
      phase: phase,
      message: message,
      wpIndex: wp,
      attempt: attempt,
    );
  }

  Future<void> _persistMeta(String rootPath, String rel, String content) async {
    try {
      await MetaStore.writeMetaFile(rootPath, MetaStore.stripPlanningMetaPrefix(rel), content);
    } catch (e) {
      print('MicroPlanService: failed to persist meta "$rel": $e');
    }
  }

  static String _specLatestRel(String planId) => '${MicroPlanStore.microDirRel(planId)}/spec_latest.json';

  Future<void> _writeSpecLatest(String rootPath, String planId, SpecDraft draft) async {
    await _persistMeta(rootPath, _specLatestRel(planId), v2Pretty.convert(draft.toJson()));
  }

  /// The last spec draft as written by [craftSpec], null when none/unreadable.
  Future<SpecDraft?> readSpecLatest(String rootPath, String planId) async {
    try {
      final file = File(_store.absPathFor(rootPath, _specLatestRel(planId)));
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      return SpecDraft.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  /// Projects for the plan-craft input: the spec's list when it named any,
  /// else the owner-project prefixes of the writable scopes.
  Future<List<SpecProject>> _projectsFor(String rootPath, String planId, MicroRunContext ctx) async {
    final draft = await readSpecLatest(rootPath, planId);
    if (draft != null && draft.projects.isNotEmpty) return draft.projects;
    return ctx.ownerProjectPrefixes
        .where((p) => p.isNotEmpty)
        .map((p) => SpecProject(folder: p, role: ctx.projectRoleFor(p)))
        .toList(growable: false);
  }

  /// File-ownership sanity for pending packages (v1's plan check, ported):
  /// paths outside writable scopes, extensions the policy will not write,
  /// files owned by more than one package. Warn, never gate.
  static List<String> _fileOwnershipWarnings(WorkPlan plan, ProjectConfigSnapshot snapshot) {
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
        warnings.add(
            '"${e.key}" is owned by WP ${e.value.join(' and ')} — exclusive ownership violated; consider hubFiles.');
      }
    }

    return warnings;
  }
}

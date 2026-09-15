import 'dart:async';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/wp_execution_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_file_applier.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/v2/blockers/blocker_runner.dart';
import 'package:ai_project_shaper/v2/blockers/dependency_reconciler.dart';
import 'package:ai_project_shaper/v2/context/context_selector.dart';
import 'package:ai_project_shaper/v2/gate/verify_command_runner.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:ai_project_shaper/v2/routing/stage_router.dart';
import 'package:ai_project_shaper/v2/routing/v2_config.dart';
import 'package:ai_project_shaper/v2/services/micro_git.dart';
import 'package:ai_project_shaper/v2/services/micro_results.dart';
import 'package:ai_project_shaper/v2/services/micro_run_context.dart';
import 'package:ai_project_shaper/v2/stages/v2_stages.dart';
import 'package:ai_project_shaper/v2/store/blocker_store.dart';
import 'package:ai_project_shaper/v2/store/micro_plan_store.dart';
import 'package:ai_project_shaper/v2/store/workspace_store.dart';

/// Progress callback of the WP loop: phase, attempt (1-based), message.
typedef MicroWpProgress = void Function(MicroRunPhase phase, int attempt, String message);

/// What one WP run left behind: the plan and sidecar as saved, the last
/// round, attempts, written paths, gates, commits, notes and (v2.1) the
/// dependency blocker tasks the executor's declarations produced.
class MicroWpRunOutcome {
  final WorkPlan plan;
  final MicroPlan micro;
  final int wpIndex;
  final MicroWpRoundResult? lastRound;
  final int attempts;
  final List<String> writtenPaths;
  final List<GateResult> gates;
  final List<String> commits;
  final List<String> notes;

  /// Dependency blocker tasks created (or matched) during this WP run, as
  /// last stored — open ones make the service pause before the next WP.
  final List<BlockerTask> blockers;

  /// The job finished successfully (the WP is applied — with or without open
  /// findings). False = the job failed or was cancelled.
  final bool succeeded;
  final bool cancelled;
  final String? failureReason;

  const MicroWpRunOutcome({
    required this.plan,
    required this.micro,
    required this.wpIndex,
    this.lastRound,
    this.attempts = 0,
    this.writtenPaths = const <String>[],
    this.gates = const <GateResult>[],
    this.commits = const <String>[],
    this.notes = const <String>[],
    this.blockers = const <BlockerTask>[],
    required this.succeeded,
    this.cancelled = false,
    this.failureReason,
  });

  bool get gatesGreen => gates.every((g) => g.ok);

  bool get verifyPassed => lastRound?.verify?.passed ?? false;

  /// Blockers of this run that are still open or failed.
  List<BlockerTask> get openBlockers => blockers.where((t) => t.isOpen).toList(growable: false);

  MicroWpRunOutcome copyWith({WorkPlan? plan, MicroPlan? micro}) => MicroWpRunOutcome(
        plan: plan ?? this.plan,
        micro: micro ?? this.micro,
        wpIndex: wpIndex,
        lastRound: lastRound,
        attempts: attempts,
        writtenPaths: writtenPaths,
        gates: gates,
        commits: commits,
        notes: notes,
        blockers: blockers,
        succeeded: succeeded,
        cancelled: cancelled,
        failureReason: failureReason,
      );
}

/// The job (for the list) plus the future that resolves once the WP is
/// applied/failed and plan + sidecar are saved — like v1's WpExecutionHandle.
class MicroWpRun {
  final GenerationJob job;
  final Future<MicroWpRunOutcome> completion;

  const MicroWpRun({required this.job, required this.completion});
}

class _Ref<T> {
  T? value;
}

/// Micro Shaper v2: the per-WP loop as ONE job — select → execute →
/// reconcile declared dependencies (v2.1: `newDependencies` → blocker tasks,
/// safe ones auto-run when the config allows) → persist output → apply →
/// record writes → refresh snapshot → gate → verify → fix (≤ cap, never while
/// a dependency blocker of this WP is open — assumption a4) → ledger →
/// commit → mark applied. Generated code reaches disk only through
/// [WorkPlanFileApplier]. The runner never pauses; the service pauses before
/// the next WP when blockers are open.
class MicroWpRunner {
  MicroWpRunner._();

  /// Starts the loop for [wp]. [ctx] is mutated (written files re-read,
  /// surface map rebuilt) so consecutive WPs of one run see each other's
  /// results. [shouldAbort] is checked between rounds (never mid-round).
  static Future<MicroWpRun> run({
    required WorkPlan plan,
    required MicroPlan micro,
    required WorkPackage wp,
    required MicroRunContext ctx,
    required V2Config config,
    String? hint,
    MicroWpProgress? onProgress,
    bool Function()? shouldAbort,
  }) async {
    final store = WorkPlanStore.instance;
    final microStore = MicroPlanStore.instance;
    final root = plan.projectRoot;
    final planId = plan.id;
    final index = wp.index;

    var startPlan = plan.markWp(
      index,
      status: WorkPackageStatus.running,
      historyKind: 'wp_execute',
      historySummary: 'v2 · WP $index "${wp.title}" started.',
    );
    var startMicro = micro.markInProgress(index);
    startPlan = await store.save(startPlan);
    startMicro = await microStore.save(startMicro);

    final contract = startMicro.contractFor(index) ?? WpContract.fromLegacy(wp);
    final caller = MicroStageCaller(rootPath: root, planId: planId);
    final outcomeRef = _Ref<MicroWpRunOutcome>();
    GenerationJob? job;

    job = AiCodeJobManager.instance.startJob(
      type: JobType.wpExecute,
      prompt: 'WP $index — ${wp.title}',
      titleSuffix: 'v2 · WP $index',
      basePathSnapshot: root,
      configSnapshot: ctx.snapshot,
      workPlanId: planId,
      workPackageIndex: index,
      generator: (_) async {
        await StageRouter.instance.load();
        final router = StageRouter.instance;
        final applier = WorkPlanFileApplier(ctx.snapshot);
        final blockerStore = BlockerStore.instance;
        final ws = await WorkspaceStore.instance.load(root);

        var wpPlan = startPlan;
        var wpMicro = startMicro;
        final writtenAll = <String>{};
        final notes = <String>[];
        final commits = <String>[];
        final blockersById = <String, BlockerTask>{};
        final blockedPackages = <String>[];
        var deferredForBlockers = false;
        var attempt = 1;
        String? gateTail;
        WpVerifyResult? verify;
        List<GateResult> gates = const <GateResult>[];
        var gatesOk = true;
        MicroWpOutput? out;
        WpExecutionResult? execResult;
        MicroWpRoundResult? round;

        while (true) {
          final cancelled = job?.isCancelled ?? false;
          if (attempt == 1 && cancelled) {
            throw const MicroPlanServiceException('WP run cancelled before the first call.');
          }
          if (attempt > 1 && (cancelled || (shouldAbort?.call() ?? false))) {
            notes.add('Fix loop stopped after round ${attempt - 1}: cancellation requested.');
            break;
          }

          // (1) select + (2) execute
          onProgress?.call(
            attempt == 1 ? MicroRunPhase.executing : MicroRunPhase.fixing,
            attempt,
            attempt == 1
                ? 'WP $index — ${wp.title}: executing'
                : 'WP $index — ${wp.title}: fix round $attempt',
          );

          final execTarget = router.targetFor(V2Stage.wpExecute);
          final selection = ContextSelector.select(
            snapshot: ctx.files,
            map: ctx.map,
            mode: execTarget.contextMode,
            wp: wp,
            contract: contract,
            extraFullPaths: writtenAll.toList()..sort(),
            budgetTokens: config.contextBudgetTokens,
          );

          final input = MicroWpExecutePart.buildInput(
            plan: wpPlan,
            micro: wpMicro,
            wp: wp,
            contract: contract,
            selection: selection,
            gateErrors: gateTail,
            verifyFindings: verify,
            hint: hint,
            attempt: attempt,
            blockedPackages: List<String>.from(blockedPackages),
          );

          final run = await caller.call(
            V2Stage.wpExecute,
            const MicroWpExecutePart(),
            input: input,
            selection: selection,
            ctx: ctx,
            wpIndex: index,
          );
          wpMicro = wpMicro.logStage(run.entry);
          out = MicroWpExecutePart.parse(run.result.json);

          // (2b) v2.1: packages the executor imported without a declaration →
          // one add/install blocker per project (assumption a4). Safe ones run
          // inline when the config allows; the rest stay open for the sheet.
          var created = <BlockerTask>[];
          final roundBlocked = <String>[];
          if (out.newDependencies.isNotEmpty) {
            onProgress?.call(MicroRunPhase.executing, attempt,
                'WP $index: reconciling ${out.newDependencies.length} newly declared package(s)');
            final proposed = await DependencyReconciler.reconcileWp(
                index, out.newDependencies, planId, ctx.snapshot, ws);
            if (proposed.isNotEmpty) {
              created = _storedEquivalents(proposed, await blockerStore.add(root, proposed));
              if (config.autoRunSafeBlockers && created.any((t) => t.isOpen && t.isAutoRunnable)) {
                onProgress?.call(
                    MicroRunPhase.executing, attempt, 'WP $index: auto-running safe dependency blocker(s)');
                await BlockerRunner.runAllSafe(root, created, config: config);
                created = _storedEquivalents(created, await blockerStore.load(root));
              }
              for (final t in created) {
                blockersById[t.id] = t;
                if (!t.isOpen) continue;
                for (final p in _blockedPackagesOf(t, out.newDependencies, ctx.snapshot)) {
                  if (!roundBlocked.contains(p)) roundBlocked.add(p);
                  if (!blockedPackages.contains(p)) blockedPackages.add(p);
                }
              }
              notes.add(
                  'blockers: ${created.map((t) => '${t.title} [${t.status.label}]').join('; ')}');
            }
          }

          // (3) persist output as the v1 result so wp_NN_output.json exists
          execResult = WpExecutionResult(
            planId: planId,
            wpIndex: index,
            wpTitle: wp.title,
            output: out.output,
            commitMessage:
                run.result.commitMessage.isEmpty ? 'WP $index: ${wp.title}' : run.result.commitMessage,
            rawJson: run.result.rawResponseJson,
          );
          await execResult.saveToDisk(basePath: root);

          // (4) apply — path-mistake candidates inside WP-owned folders are accepted as new
          onProgress?.call(
              MicroRunPhase.applying, attempt, 'WP $index: applying ${out.output.files.length} file(s)');
          var inspections = await applier.inspectAll(out.output.files);
          final accept = <String>{};
          for (final ins in inspections) {
            if (ins.kind != FileApplyKind.possiblePathMistake) continue;
            if (_insideOwnedPath(ins.normalizedRelPath, wp, contract)) accept.add(ins.file.fileName);
          }
          if (accept.isNotEmpty) {
            inspections = await applier.inspectAll(out.output.files, acceptAsNew: accept);
          }

          final report = await applier.apply(inspections);
          execResult.inspections = inspections;
          execResult.applyReport = report;
          try {
            await MetaStore.writeMetaFile(
              root,
              WorkPlanStore.wpSummaryFileRel(planId, index),
              execResult.summaryMarkdown(),
            );
          } catch (e) {
            print('MicroWpRunner: summary write failed: $e');
          }

          for (final s in report.skipped) {
            notes.add('Round $attempt: skipped `${s.requestedPath}` — ${s.reason}');
          }
          if (out.output.files.isEmpty) {
            notes.add('Round $attempt: the executor returned no files.');
          }

          // (5) record the actual writes on the sidecar FIRST — a provider
          // failure in gate/verify must not lose what is on disk — then
          // refresh the snapshot for the written paths
          final written = report.applied.map((a) => v2NormRel(a.relPath)).toList();
          writtenAll.addAll(written);
          wpMicro = wpMicro.recordWritten(index, written);
          wpMicro = await microStore.save(wpMicro);
          await ctx.refreshPaths(written);

          // (6) gates for every owner project that received writes
          onProgress?.call(MicroRunPhase.gating, attempt, 'WP $index: running gates');
          final targets = VerifyCommandRunner.gatesFor(
            writtenRelPaths: writtenAll,
            snapshot: ctx.snapshot,
            config: config,
          );
          gates = await VerifyCommandRunner.runAll(targets, timeout: config.gateTimeout, attempt: attempt);
          for (final g in gates) {
            wpMicro = wpMicro.recordGate(index, g);
          }
          gatesOk = gates.every((g) => g.ok);

          // (7) fresh verify against the contract — validated by the tool
          onProgress?.call(MicroRunPhase.verifying, attempt, 'WP $index: verifying against the contract');
          final delivered = writtenAll.toList()..sort();
          final verifyTarget = router.targetFor(V2Stage.wpVerify);
          final verifySelection = verifyTarget.contextMode == ContextMode.full
              ? ContextSelector.select(
                  snapshot: ctx.files,
                  map: ctx.map,
                  mode: ContextMode.full,
                  budgetTokens: config.contextBudgetTokens,
                )
              : ContextSelector.forFiles(ctx.files, ctx.map, delivered,
                  budgetTokens: config.contextBudgetTokens);

          final verifyInput = WpVerifyPart.buildInput(
            wp: wp,
            contract: contract,
            micro: wpMicro,
            deliveredFiles: delivered,
            gateResults: gates,
            executorSummary: out.output.summary,
            attempt: attempt,
          );

          final verifyRun = await caller.call(
            V2Stage.wpVerify,
            const WpVerifyPart(),
            input: verifyInput,
            selection: verifySelection,
            ctx: ctx,
            wpIndex: index,
          );
          wpMicro = wpMicro.logStage(verifyRun.entry);
          verify = WpVerifyPart.parse(
            verifyRun.result.json,
            attempt: attempt,
            mustRequirementIds: _mustIds(wpMicro, contract),
            contractCriteria: contract.acceptanceCriteria,
            contractRequirementIds: contract.requirementIds,
            attachedFiles: verifySelection.fullFiles,
          );
          await microStore.saveVerify(root, planId, index, verify);
          wpMicro = wpMicro.recordVerify(index, verify);
          await microStore.save(wpMicro);

          round = MicroWpRoundResult(
            planId: planId,
            wpIndex: index,
            wpTitle: wp.title,
            attempt: attempt,
            output: out,
            gates: gates,
            verify: verify,
            applyReport: report,
            notes: List<String>.from(notes),
            blockersCreated: created,
            commitMessage: execResult.commitMessage,
          );
          await round.saveToDisk(basePath: root);

          // (8) done, deferred (blockers open), fix, or cap
          if (gatesOk && verify.passed) break;
          if (roundBlocked.isNotEmpty) {
            // A gate that is red because a command was not run yet is not the
            // executor's fault (assumption a4): no fix rounds, the final gates
            // cover this WP once the human ran the blockers.
            deferredForBlockers = true;
            notes.add(
              'gate/verify findings deferred — ${roundBlocked.length} dependency blocker(s) open (${roundBlocked.join(', ')}); run them, the final gates cover this WP',
            );
            break;
          }
          if (attempt >= config.fixLoopCap + 1) {
            notes.add(
              'Fix loop cap (${config.fixLoopCap}) reached after $attempt round(s) — WP marked applied with open findings; they travel into the review and the ledger.',
            );
            break;
          }

          final red = gates.where((g) => !g.ok).toList(growable: false);
          gateTail = red.isEmpty ? null : red.map((g) => '${g.label}\n${g.tail}').join('\n\n');
          attempt++;
        }

        // After the loop: ledger, amendments, mark applied, commit, save.
        final finalOut = out!;
        final finalVerify = verify!;
        final finalExec = execResult!;
        final rounds = round?.attempt ?? attempt;
        final blockers = blockersById.values.toList(growable: false);

        wpMicro =
            wpMicro.applyVerifyToLedger(index, finalVerify).addAmendments(index, finalOut.specAmendments);

        final gateLabel = gates.isEmpty ? 'none' : (gatesOk ? 'green' : 'RED');
        final blockerLabel = blockers.isEmpty
            ? ''
            : ' · ${blockers.length} dependency blocker(s)${deferredForBlockers ? ' (findings deferred until they ran)' : ''}';
        final oneLiner = 'v2 · $rounds round(s) · gates $gateLabel · ${finalVerify.label}$blockerLabel';
        final summary = '${finalOut.output.summary.trim()}\n\n_${oneLiner}_'.trim();

        if (writtenAll.isNotEmpty) {
          final (c, e) = await MicroGit.commitPaths(
            effectiveRoot: applier.effectiveRoot,
            relPaths: writtenAll.toList()..sort(),
            message: 'WP $index: ${wp.title} (v2, $rounds round(s))',
          );
          commits.addAll(c);
          notes.addAll(e.map((x) => 'commit: $x'));
        }

        final history = StringBuffer(
          'WP $index applied via v2: ${writtenAll.length} file(s) written, $oneLiner.',
        );
        if (commits.isNotEmpty) history.write(' Commits: ${commits.join('; ')}.');

        wpPlan = wpPlan.markWp(
          index,
          status: WorkPackageStatus.applied,
          resultJobId: job?.id,
          outputFile: finalExec.outputFileRel,
          appliedAt: DateTime.now(),
          executionSummary: summary,
          parkedManualTasks: finalOut.output.manualTasks,
          historyKind: 'wp_apply',
          historySummary: history.toString(),
        );

        wpPlan = await store.save(wpPlan);
        wpMicro = await microStore.save(wpMicro);
        await ctx.saveSurfaceCache();

        outcomeRef.value = MicroWpRunOutcome(
          plan: wpPlan,
          micro: wpMicro,
          wpIndex: index,
          lastRound: round,
          attempts: rounds,
          writtenPaths: writtenAll.toList()..sort(),
          gates: gates,
          commits: commits,
          notes: notes,
          blockers: blockers,
          succeeded: true,
        );

        return round!;
      },
    );

    return MicroWpRun(
      job: job,
      completion: _track(
        job,
        outcomeRef,
        root: root,
        planId: planId,
        wpIndex: index,
        fallbackPlan: startPlan,
        fallbackMicro: startMicro,
      ),
    );
  }

  /// Waits for the job; on success returns the runner's outcome, otherwise
  /// reconciles a WP still marked `running` (failed job → failed, cancelled →
  /// pending) and returns a failed outcome.
  static Future<MicroWpRunOutcome> _track(
    GenerationJob job,
    _Ref<MicroWpRunOutcome> ref, {
    required String root,
    required String planId,
    required int wpIndex,
    required WorkPlan fallbackPlan,
    required MicroPlan fallbackMicro,
  }) async {
    final manager = AiCodeJobManager.instance;
    var removed = false;
    while (!job.isTerminal) {
      if (!manager.jobs.any((j) => j.id == job.id)) {
        removed = true;
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }

    var plan = (await WorkPlanStore.instance.load(root, planId)) ?? fallbackPlan;
    final micro = (await MicroPlanStore.instance.load(root, planId)) ?? fallbackMicro;

    final done = ref.value;
    if (job.status == JobStatus.success && done != null) {
      return done.copyWith(plan: plan, micro: micro);
    }

    final cancelled = removed || job.status == JobStatus.cancelled;
    final reason = job.error ?? job.outcome?.reasonLabel ?? (cancelled ? 'cancelled' : 'job failed');

    final wp = plan.wpByIndex(wpIndex);
    if (wp != null && wp.status == WorkPackageStatus.running) {
      plan = plan.markWp(
        wpIndex,
        status: cancelled ? WorkPackageStatus.pending : WorkPackageStatus.failed,
        resultJobId: job.id,
        historyKind: 'wp_execute',
        historySummary: cancelled
            ? 'v2 · WP $wpIndex cancelled — back to pending (files of finished rounds stay on disk).'
            : 'v2 · WP $wpIndex failed: $reason',
      );
      plan = await WorkPlanStore.instance.save(plan);
    }

    final res = job.result;
    return MicroWpRunOutcome(
      plan: plan,
      micro: micro,
      wpIndex: wpIndex,
      lastRound: done?.lastRound ?? (res is MicroWpRoundResult ? res : null),
      attempts: done?.attempts ?? 0,
      writtenPaths: done?.writtenPaths ?? micro.writtenPathsFor(wpIndex),
      gates: done?.gates ?? const <GateResult>[],
      commits: done?.commits ?? const <String>[],
      notes: done?.notes ?? const <String>[],
      blockers: done?.blockers ?? const <BlockerTask>[],
      succeeded: false,
      cancelled: cancelled,
      failureReason: reason,
    );
  }

  /// Must-requirement ids among the contract's ids (per the ledger).
  static List<String> _mustIds(MicroPlan micro, WpContract contract) {
    final out = <String>[];
    for (final id in contract.requirementIds) {
      final q = micro.requirementById(id);
      if (q != null && q.isMust) out.add(q.id);
    }
    return out;
  }

  /// The stored equivalents of [proposed]: by id, else the open command task
  /// with the same cwd + command the store kept instead of a duplicate, else
  /// the proposal itself.
  static List<BlockerTask> _storedEquivalents(List<BlockerTask> proposed, List<BlockerTask> stored) {
    final byId = <String, BlockerTask>{for (final t in stored) t.id: t};
    final out = <BlockerTask>[];
    for (final p in proposed) {
      final hit = byId[p.id];
      if (hit != null) {
        out.add(hit);
        continue;
      }
      BlockerTask? dup;
      for (final t in stored) {
        if (t.kind == BlockerKind.command && t.isOpen && t.dedupeKey == p.dedupeKey) {
          dup = t;
          break;
        }
      }
      out.add(dup ?? p);
    }
    return out;
  }

  /// The package names an open dependency task keeps blocked: the packages of
  /// its add/install command, or (manual task without a recipe) the declared
  /// packages of its project.
  static List<String> _blockedPackagesOf(
    BlockerTask t,
    List<WpDependency> declared,
    ProjectConfigSnapshot snapshot,
  ) {
    if (t.hasCommand) return DependencyReconciler.packagesInCommand(t.command);
    final root = _normalizePath(t.projectRoot);
    final out = <String>[];
    for (final d in declared) {
      if (_normalizePath(DependencyReconciler.projectRootFor(d.project, snapshot)) != root) continue;
      final p = d.package.trim();
      if (p.isNotEmpty && !out.contains(p)) out.add(p);
    }
    return out;
  }

  /// True when [rel] is a WP-owned path or lives in the folder of one
  /// (files, hub files, contract context files).
  static bool _insideOwnedPath(String rel, WorkPackage wp, WpContract contract) {
    final r = v2NormRel(rel);
    if (r.isEmpty) return false;
    final owned = <String>[...wp.files, ...wp.hubFiles, ...contract.contextFiles].map(v2NormRel);
    final rDir = _dirname(r);
    for (final o in owned) {
      if (o.isEmpty) continue;
      if (r == o) return true;
      final dir = _dirname(o);
      if (dir.isEmpty) continue;
      if (rDir == dir || r.startsWith('$dir/')) return true;
    }
    return false;
  }

  static String _dirname(String p) {
    final idx = p.lastIndexOf('/');
    return idx == -1 ? '' : p.substring(0, idx);
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }
}

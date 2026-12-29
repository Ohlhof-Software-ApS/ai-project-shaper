import 'dart:async';

import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/v2/context/context_selector.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:ai_project_shaper/v2/routing/stage_router.dart';
import 'package:ai_project_shaper/v2/routing/v2_config.dart';
import 'package:ai_project_shaper/v2/services/micro_results.dart';
import 'package:ai_project_shaper/v2/services/micro_run_context.dart';
import 'package:ai_project_shaper/v2/stages/v2_stages.dart';
import 'package:ai_project_shaper/v2/store/micro_plan_store.dart';

/// What the review job left behind: plan (follow-ups appended) and sidecar
/// (ledger refined, contracts for follow-ups) as saved, plus the result.
class MicroReviewOutcome {
  final WorkPlan plan;
  final MicroPlan micro;
  final MicroReviewResult? result;
  final String? failureReason;

  const MicroReviewOutcome({required this.plan, required this.micro, this.result, this.failureReason});

  bool get succeeded => result != null;
}

/// The review job plus the future that resolves once plan + sidecar are saved.
class MicroReviewRun {
  final GenerationJob job;
  final Future<MicroReviewOutcome> completion;

  const MicroReviewRun({required this.job, required this.completion});
}

class _Ref<T> {
  T? value;
}

/// Micro Shaper v2: the map-reduce review as ONE job — one mapper call per
/// owner project (that project's files in full, everything else as surface
/// map), then the seam-checking reducer without code. Follow-ups are
/// appended as pending (never auto-executed this round); mapper verdicts
/// refine the ledger; the tool forces NOT PASSED on a red final gate, an
/// unsatisfied must-requirement, a mapper blocker or an open seam conflict —
/// whatever the reducer said.
class MicroReviewService {
  MicroReviewService._();

  static final MicroReviewService instance = MicroReviewService._();

  Future<MicroReviewRun> review({
    required WorkPlan plan,
    required MicroPlan micro,
    required MicroRunContext ctx,
    String focus = '',
    List<GateResult> finalGates = const <GateResult>[],
    void Function(String message)? onProgress,
  }) async {
    await StageRouter.instance.load();
    final config = await V2ConfigStore.load();
    final root = plan.projectRoot;
    final planId = plan.id;
    final caller = MicroStageCaller(rootPath: root, planId: planId);
    final ref = _Ref<MicroReviewOutcome>();
    final promptLabel = focus.trim().isEmpty ? 'v2 review of "${plan.name}"' : focus.trim();

    final job = AiCodeJobManager.instance.startJob(
      type: JobType.planReview,
      prompt: promptLabel,
      titleSuffix: 'v2 · review',
      basePathSnapshot: root,
      configSnapshot: ctx.snapshot,
      workPlanId: planId,
      generator: (_) async {
        var current = plan;
        var currentMicro = micro;
        final router = StageRouter.instance;

        // map: one call per owner project
        final mappers = <ReviewMapOutput>[];
        for (final prefix in ctx.ownerProjectPrefixes) {
          onProgress?.call('Review map — ${prefix.isEmpty ? 'whole snapshot' : prefix}');
          final selection = ContextSelector.forProject(
            ctx.files,
            ctx.map,
            prefix,
            budgetTokens: config.contextBudgetTokens,
          );
          final input = ReviewMapPart.buildInput(
            plan: current,
            micro: currentMicro,
            projectFolder: prefix,
            projectRole: ctx.projectRoleFor(prefix),
            focus: focus,
          );
          final run = await caller.call(
            V2Stage.reviewMap,
            const ReviewMapPart(),
            input: input,
            selection: selection,
            ctx: ctx,
          );
          currentMicro = currentMicro.logStage(run.entry);
          mappers.add(ReviewMapPart.parse(run.result.json, projectFolder: prefix));
        }

        // reduce: no code
        onProgress?.call('Review reduce — seams, ledger coverage, verdict');
        final reduceSelection = ContextSelector.select(
          snapshot: ctx.files,
          map: ctx.map,
          mode: router.targetFor(V2Stage.reviewReduce).contextMode,
          budgetTokens: config.contextBudgetTokens,
        );
        final reduceInput = ReviewReducePart.buildInput(
          plan: current,
          micro: currentMicro,
          mapOutputs: mappers,
          finalGates: finalGates,
          focus: focus,
        );
        final reduceRun = await caller.call(
          V2Stage.reviewReduce,
          const ReviewReducePart(),
          input: reduceInput,
          selection: reduceSelection,
          ctx: ctx,
        );
        currentMicro = currentMicro.logStage(reduceRun.entry);

        // ledger refinement from the mappers' verdicts, then the tool's own
        // verdict on top of the reducer's flag
        currentMicro = refineLedger(currentMicro, mappers);

        var output = ReviewReducePart.parse(reduceRun.result.json);
        output = enforceFinalGates(output, finalGates);
        output = enforceMustEvidence(output, currentMicro, mappers);

        // follow-ups (pending, never auto-executed) + their contracts
        final beforeMax = _maxIndex(current.workPackages);
        final followUps = output.output.followUpWorkPackages;
        current = current.appendFollowUps(
          followUps,
          prompt: focus,
          summary: 'v2 review ${output.passed ? 'passed' : 'not passed'} · ${mappers.length} mapper(s) · '
              '${output.seamConflicts.length} seam conflict(s) · ${reduceRun.label}',
        );

        if (output.output.manualTasksToVerify.isNotEmpty) {
          current = current.addManualTasks(
            output.output.manualTasksToVerify.map((t) => 'Verify: $t').toList(growable: false),
          );
        }

        if (followUps.isNotEmpty && output.followUpContracts.isNotEmpty) {
          final contracts = Map<int, WpContract>.from(currentMicro.contracts);
          for (var i = 0; i < followUps.length && i < output.followUpContracts.length; i++) {
            final idx = beforeMax + 1 + i;
            contracts[idx] = output.followUpContracts[i].copyWith(wpIndex: idx);
          }
          currentMicro = currentMicro.withContracts(contracts);
        }

        current = await WorkPlanStore.instance.save(current);
        currentMicro = await MicroPlanStore.instance.save(currentMicro);

        final result = MicroReviewResult(
          planId: planId,
          planName: current.name,
          focus: focus,
          output: output,
          mappers: mappers,
          finalGates: finalGates,
          callLabel: reduceRun.label,
          commitMessage: reduceRun.result.commitMessage.isEmpty
              ? 'v2 review of "${current.name}"'
              : reduceRun.result.commitMessage,
          rawJson: reduceRun.result.rawResponseJson,
        );

        ref.value = MicroReviewOutcome(plan: current, micro: currentMicro, result: result);
        return result;
      },
    );

    return MicroReviewRun(job: job, completion: _track(job, ref, root, planId, plan, micro));
  }

  /// A red final gate means not passed, whatever the reducer said.
  static ReviewReduceOutput enforceFinalGates(ReviewReduceOutput output, List<GateResult> finalGates) {
    final red = finalGates.where((g) => !g.ok).toList(growable: false);
    if (red.isEmpty || !output.passed) return output;
    return _forceNotPassed(
      output,
      'the final gate is RED (${red.map((g) => g.label).join('; ')})',
    );
  }

  /// The tool's evidence check on top of the reducer: NOT PASSED when a
  /// must-requirement is not satisfied on the (refined) ledger, a mapper
  /// reported a blocker, or the reducer itself listed an open seam conflict.
  /// A claim without a citation never became "satisfied" in the first place
  /// (see [refineLedger] and the verify parser), so "not satisfied" here means
  /// "no cited evidence anywhere".
  static ReviewReduceOutput enforceMustEvidence(
    ReviewReduceOutput output,
    MicroPlan micro,
    List<ReviewMapOutput> mappers,
  ) {
    if (!output.passed) return output;
    final reasons = <String>[];

    final openMust = micro.requirements.where((q) => q.isMust && !q.isSatisfied).map((q) => q.id).toList();
    if (openMust.isNotEmpty) {
      reasons.add('must-requirement(s) without cited satisfaction on the ledger: ${openMust.join(', ')}');
    }

    for (final m in mappers) {
      for (final f in m.findings) {
        if (f.severity != ReviewSeverity.blocker) continue;
        reasons.add('mapper blocker${m.projectFolder.isEmpty ? '' : ' (${m.projectFolder})'}: ${f.text}');
      }
    }

    if (output.seamConflicts.isNotEmpty) {
      reasons.add('${output.seamConflicts.length} open seam conflict(s) listed by the reducer');
    }

    if (reasons.isEmpty) return output;
    return _forceNotPassed(output, reasons.map((r) => '- $r').join('\n'));
  }

  static ReviewReduceOutput _forceNotPassed(ReviewReduceOutput output, String reason) {
    final o = output.output;
    final verdict = StringBuffer(o.verdict.trim())
      ..writeln()
      ..writeln()
      ..writeln('_Tool note: the review is marked NOT PASSED regardless of the verdict above —_')
      ..writeln(reason);

    return ReviewReduceOutput(
      output: PlanReviewOutput(
        verdict: verdict.toString(),
        passed: false,
        followUpWorkPackages: o.followUpWorkPackages,
        manualTasksToVerify: o.manualTasksToVerify,
      ),
      seamConflicts: output.seamConflicts,
      followUpContracts: output.followUpContracts,
    );
  }

  /// Mapper verdicts → ledger: `satisfied` with a citation wins (never
  /// regresses), `missing` only for requirements not satisfied anywhere.
  static MicroPlan refineLedger(MicroPlan micro, List<ReviewMapOutput> mappers) {
    final satisfied = <String, List<String>>{};
    final missing = <String>{};

    for (final m in mappers) {
      for (final v in m.requirementVerdicts) {
        final id = v.id.trim().toUpperCase();
        if (id.isEmpty) continue;
        if (v.status == VerdictStatus.satisfied && v.citation.trim().isNotEmpty) {
          final list = satisfied.putIfAbsent(id, () => <String>[]);
          if (!list.contains(v.citation.trim())) list.add(v.citation.trim());
        } else if (v.status == VerdictStatus.missing) {
          missing.add(id);
        }
      }
    }

    if (satisfied.isEmpty && missing.isEmpty) return micro;

    final reqs = micro.requirements.map((q) {
      final id = q.id.trim().toUpperCase();
      final cites = satisfied[id];
      if (cites != null) {
        final merged = <String>[...q.citations];
        for (final c in cites) {
          if (!merged.contains(c)) merged.add(c);
        }
        return q.copyWith(status: RequirementStatus.satisfied, citations: merged);
      }
      if (missing.contains(id) && !q.isSatisfied) {
        return q.copyWith(status: RequirementStatus.missing);
      }
      return q;
    }).toList(growable: false);

    return micro.copyWith(requirements: reqs);
  }

  static Future<MicroReviewOutcome> _track(
    GenerationJob job,
    _Ref<MicroReviewOutcome> ref,
    String root,
    String planId,
    WorkPlan fallbackPlan,
    MicroPlan fallbackMicro,
  ) async {
    final manager = AiCodeJobManager.instance;
    var removed = false;
    while (!job.isTerminal) {
      if (!manager.jobs.any((j) => j.id == job.id)) {
        removed = true;
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }

    final done = ref.value;
    if (job.status == JobStatus.success && done != null) return done;

    final plan = (await WorkPlanStore.instance.load(root, planId)) ?? fallbackPlan;
    final micro = (await MicroPlanStore.instance.load(root, planId)) ?? fallbackMicro;
    final reason = job.error ?? job.outcome?.reasonLabel ?? (removed ? 'cancelled' : job.status.label);
    return MicroReviewOutcome(plan: plan, micro: micro, failureReason: reason);
  }

  static int _maxIndex(List<WorkPackage> wps) {
    var max = 0;
    for (final w in wps) {
      if (w.index > max) max = w.index;
    }
    return max;
  }
}

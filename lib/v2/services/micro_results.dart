import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_file_applier.dart';
import 'package:ai_project_shaper/v2/log/micro_call_log.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/v2_json.dart';
import 'package:ai_project_shaper/v2/stages/v2_stages.dart';
import 'package:ai_project_shaper/v2/store/micro_plan_store.dart';

/// Micro Shaper v2: the job results of the v2 stages. Meta-only persistence
/// under `workplan_<id>/micro/…` so the v1 job list and result viewer show
/// something readable; the plan/sidecar themselves are written by the stores.

String _microDir(String planId) => '$kPlanningMetaDir/${MicroPlanStore.microDirRel(planId)}';

/// File-name timestamp (same format as the v1 `review_<ts>.json`). Named
/// `_nowTs` so it never clashes with the `_ts` fields of the result classes.
String _nowTs() => PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());

String _cell(String s) => s.replaceAll('|', '\\|').replaceAll('\n', ' ').trim();

/// One markdown line of a blocker task: project · title [status] — command
/// (or the reason for manual tasks).
String microBlockerLine(BlockerTask t) {
  final sb = StringBuffer('- ');
  if (t.projectName.trim().isNotEmpty) sb.write('${t.projectName.trim()} · ');
  sb.write('${t.title} [${t.status.label}]');
  if (t.command.trim().isNotEmpty) {
    sb.write(' — `${t.command.trim()}`');
  } else if (t.kind == BlockerKind.manual && t.reason.trim().isNotEmpty) {
    sb.write(' — ${t.reason.trim().replaceAll('\n', ' ')}');
  }
  return sb.toString();
}

/// Markdown table of one verify result (criterion · status · citation · note)
/// plus the id lists — shared by the round and calibration results.
String microVerifyMarkdown(WpVerifyResult v) {
  final sb = StringBuffer()
    ..writeln('Result: **${v.passed ? 'PASSED' : 'NOT PASSED'}** · ${v.label}')
    ..writeln();

  if (v.criteria.isEmpty) {
    sb.writeln('(no criteria judged)');
  } else {
    sb
      ..writeln('| Criterion | Status | Citation | Note |')
      ..writeln('|---|---|---|---|');
    for (final c in v.criteria) {
      sb.writeln('| ${_cell(c.criterion)} | ${c.status.name} | ${_cell(c.citation)} | ${_cell(c.note)} |');
    }
  }

  sb
    ..writeln()
    ..writeln(
        '- Satisfied requirement ids: ${v.satisfiedRequirementIds.isEmpty ? '(none)' : v.satisfiedRequirementIds.join(', ')}')
    ..writeln(
        '- Missing requirement ids: ${v.missingRequirementIds.isEmpty ? '(none)' : v.missingRequirementIds.join(', ')}');

  if (v.seamDeviations.isNotEmpty) {
    sb.writeln('- Seam deviations:');
    for (final s in v.seamDeviations) {
      sb.writeln('  - $s');
    }
  }
  if (v.fixInstructions.trim().isNotEmpty) {
    sb
      ..writeln()
      ..writeln('Fix instructions:')
      ..writeln(v.fixInstructions.trim());
  }
  if (v.rawSummary.trim().isNotEmpty) {
    sb
      ..writeln()
      ..writeln('Verifier summary: ${v.rawSummary.trim()}');
  }
  return sb.toString();
}

String _gatesMarkdown(List<GateResult> gates, {int tailLines = 40}) {
  if (gates.isEmpty) return '(no gate configured for the written projects)\n';
  final sb = StringBuffer();
  for (final g in gates) {
    sb.writeln('- ${g.projectRoot.isEmpty ? '' : '${g.projectRoot}: '}${g.label}');
    final tail = g.tail.trim();
    if (tail.isEmpty) continue;
    final lines = tail.split('\n');
    final start = lines.length > tailLines ? lines.length - tailLines : 0;
    sb
      ..writeln('```')
      ..writeln(lines.sublist(start).join('\n'))
      ..writeln('```');
  }
  return sb.toString();
}

// ---------------------------------------------------------------------------
// spec_craft
// ---------------------------------------------------------------------------

/// Result of the v2 spec-craft stage: the big picture, persisted as
/// `micro/spec_<ts>.md` (spec + ledger) and `micro/spec_<ts>.json`.
class SpecCraftResult extends PersistableResult {
  final String planId;
  final WorkPlan plan;
  final SpecDraft draft;
  final MicroPlan micro;
  final String callLabel;
  final String _ts;

  SpecCraftResult({
    required this.planId,
    required this.plan,
    required this.draft,
    required this.micro,
    this.callLabel = '',
    required super.commitMessage,
    super.rawJson,
  }) : _ts = _nowTs();

  /// The run pauses here until the human accepts spec + ledger.
  bool get checkpointPending => !micro.specAccepted;

  @override
  Map<String, String> filesToPersist() => {
        '${_microDir(planId)}/spec_$_ts.md': toMarkdown(),
        '${_microDir(planId)}/spec_$_ts.json': v2Pretty.convert(draft.toJson()),
      };

  @override
  Map<String, String> filesToPersistWithRaw() {
    final map = Map<String, String>.from(filesToPersist());
    if (rawJson != null && rawJson!.trim().isNotEmpty) {
      map['${_microDir(planId)}/spec_${_ts}_raw.json'] = rawJson!;
    }
    return map;
  }

  String toMarkdown() {
    final sb = StringBuffer()
      ..writeln('# Spec — ${plan.name}')
      ..writeln()
      ..writeln('- Plan id: $planId')
      ..writeln(
          '- Checkpoint: ${checkpointPending ? 'PENDING — accept or edit spec/ledger before planning' : 'accepted'}')
      ..writeln('- Requirements: ${draft.requirements.length} (${draft.mustCount} must)')
      ..writeln('- Value moment: ${draft.valueMoment.trim().isEmpty ? '(none)' : draft.valueMoment.trim()}')
      ..writeln('- Money moment: ${draft.moneyMoment.trim().isEmpty ? '(none)' : draft.moneyMoment.trim()}')
      ..writeln('- Core risk: ${draft.coreRisk.trim().isEmpty ? '(none)' : draft.coreRisk.trim()}');
    if (callLabel.isNotEmpty) sb.writeln('- AI call: $callLabel');

    sb
      ..writeln()
      ..writeln('## Goal')
      ..writeln(draft.goal.trim().isEmpty ? '(none)' : draft.goal.trim())
      ..writeln()
      ..write(micro.toContextMarkdown(includeAmendments: false));

    final projects = draft.projectsBlock();
    if (projects.isNotEmpty) {
      sb
        ..writeln()
        ..write(projects);
    }

    sb
      ..writeln()
      ..writeln('## Assumptions (${draft.assumptions.length})');
    if (draft.assumptions.isEmpty) {
      sb.writeln('(none)');
    } else {
      for (final a in draft.assumptions) {
        sb.writeln(a.toPromptLine());
      }
    }

    sb
      ..writeln()
      ..writeln('## Visual strategy')
      ..writeln(draft.visualStrategy.trim().isEmpty ? '(none)' : draft.visualStrategy.trim())
      ..writeln()
      ..writeln('## Asset manifest (${draft.assetManifest.length})');
    if (draft.assetManifest.isEmpty) {
      sb.writeln('(none)');
    } else {
      for (final a in draft.assetManifest) {
        sb.writeln(a.toPromptLine());
      }
    }

    return sb.toString();
  }
}

// ---------------------------------------------------------------------------
// plan_craft
// ---------------------------------------------------------------------------

/// Result of the v2 plan-craft stage: the v1 plan with WPs plus the sidecar
/// with contracts; persisted as `micro/plan_<ts>.md`. [blockersCreated] are
/// the dependency blocker tasks the reconciler emitted for the declared
/// contract dependencies (v2.1) — the run pauses on them before execution.
class MicroPlanCraftResult extends PersistableResult {
  final WorkPlan plan;
  final MicroPlan micro;
  final String changeSummary;
  final List<String> coverageWarnings;
  final List<BlockerTask> blockersCreated;
  final String callLabel;
  final String _ts;

  MicroPlanCraftResult({
    required this.plan,
    required this.micro,
    this.changeSummary = '',
    this.coverageWarnings = const <String>[],
    this.blockersCreated = const <BlockerTask>[],
    this.callLabel = '',
    required super.commitMessage,
    super.rawJson,
  }) : _ts = _nowTs();

  @override
  Map<String, String> filesToPersist() => {
        '${_microDir(plan.id)}/plan_$_ts.md': toMarkdown(),
      };

  @override
  Map<String, String> filesToPersistWithRaw() {
    final map = Map<String, String>.from(filesToPersist());
    if (rawJson != null && rawJson!.trim().isNotEmpty) {
      map['${_microDir(plan.id)}/plan_${_ts}_raw.json'] = rawJson!;
    }
    return map;
  }

  String toMarkdown() {
    final sb = StringBuffer();

    if (changeSummary.trim().isNotEmpty) {
      sb
        ..writeln('# Change summary (v2 plan craft)')
        ..writeln()
        ..writeln(changeSummary.trim())
        ..writeln();
    }

    if (coverageWarnings.isNotEmpty) {
      sb
        ..writeln('### Plan check — ${coverageWarnings.length} warning(s)')
        ..writeln(coverageWarnings.map((w) => '- $w').join('\n'))
        ..writeln();
    }

    if (blockersCreated.isNotEmpty) {
      sb
        ..writeln(
            '### Blockers created — ${blockersCreated.length} dependency task(s) (run or skip them from the blocker sheet, then Continue run)')
        ..writeln(blockersCreated.map(microBlockerLine).join('\n'))
        ..writeln();
    }

    if (callLabel.isNotEmpty) {
      sb
        ..writeln('_AI call: ${callLabel}_')
        ..writeln();
    }

    sb
      ..writeln('---')
      ..writeln()
      ..write(plan.toContextMarkdown(includeDetails: true, includeHistory: true))
      ..writeln()
      ..writeln('## Contracts (${micro.contracts.length})');

    final keys = micro.contracts.keys.toList()..sort();
    if (keys.isEmpty) {
      sb.writeln('(none)');
    } else {
      for (final k in keys) {
        sb.writeln(micro.contracts[k]!.toPromptBlock());
      }
    }

    return sb.toString();
  }
}

// ---------------------------------------------------------------------------
// wp round (execute → apply → gate → verify)
// ---------------------------------------------------------------------------

/// One round of the per-WP loop. The executor output itself lands in
/// `wp_NN_output.json` via the v1 [WpExecutionResult]; this result persists
/// the round report `micro/wp_NN_round_k.md` (+ `.json` with requirement ids
/// and amendments). [blockersCreated] are the dependency blocker tasks the
/// executor's `newDependencies` produced in this round (v2.1).
class MicroWpRoundResult extends PersistableResult {
  final String planId;
  final int wpIndex;
  final String wpTitle;
  final int attempt;
  final MicroWpOutput output;
  final List<GateResult> gates;
  final WpVerifyResult? verify;
  final WorkPlanApplyReport? applyReport;
  final List<String> notes;
  final List<BlockerTask> blockersCreated;

  MicroWpRoundResult({
    required this.planId,
    required this.wpIndex,
    required this.wpTitle,
    required this.attempt,
    required this.output,
    this.gates = const <GateResult>[],
    this.verify,
    this.applyReport,
    this.notes = const <String>[],
    this.blockersCreated = const <BlockerTask>[],
    required super.commitMessage,
    super.rawJson,
  });

  /// The first red gate, else the first gate, null when none ran.
  GateResult? get gate {
    if (gates.isEmpty) return null;
    for (final g in gates) {
      if (!g.ok) return g;
    }
    return gates.first;
  }

  bool get gatesGreen => gates.every((g) => g.ok);

  bool get verifyPassed => verify?.passed ?? false;

  /// Gates green AND verifier passed — the round that ends the loop.
  bool get passed => gatesGreen && verifyPassed;

  /// Dependency blockers of this round that are still open or failed.
  List<BlockerTask> get openBlockers => blockersCreated.where((t) => t.isOpen).toList(growable: false);

  String get _base => 'wp_${wpIndex.toString().padLeft(2, '0')}_round_$attempt';

  @override
  Map<String, String> filesToPersist() => {
        '${_microDir(planId)}/$_base.md': toMarkdown(),
        '${_microDir(planId)}/$_base.json': v2Pretty.convert(output.toJson()),
      };

  @override
  Map<String, String> filesToPersistWithRaw() {
    final map = Map<String, String>.from(filesToPersist());
    if (rawJson != null && rawJson!.trim().isNotEmpty) {
      map['${_microDir(planId)}/${_base}_raw.json'] = rawJson!;
    }
    return map;
  }

  String toMarkdown() {
    final sb = StringBuffer()
      ..writeln('# WP $wpIndex — $wpTitle · round $attempt')
      ..writeln()
      ..writeln('- Gates: ${gates.isEmpty ? 'none' : gatesGreen ? 'green' : 'RED'}')
      ..writeln('- Verify: ${verify == null ? 'not run' : verify!.label}')
      ..writeln('- Round result: ${passed ? 'DONE' : 'open findings'}');
    if (blockersCreated.isNotEmpty) {
      sb.writeln('- Blockers created: ${blockersCreated.length} (${openBlockers.length} open)');
    }
    sb
      ..writeln()
      ..writeln('## Files (${output.output.files.length})');

    if (output.output.files.isEmpty) {
      sb.writeln('(no files returned)');
    } else {
      for (final f in output.output.files) {
        sb.writeln('- `${f.fileName}` (${f.lineCount} lines)');
      }
    }

    final report = applyReport;
    if (report != null) {
      sb
        ..writeln()
        ..write(report.toMarkdown());
    }

    sb
      ..writeln()
      ..writeln('## Executor summary')
      ..writeln(output.output.summary.trim().isEmpty ? '(none)' : output.output.summary.trim())
      ..writeln()
      ..writeln(
          '- Requirements addressed (claim): ${output.requirementsAddressed.isEmpty ? '(none)' : output.requirementsAddressed.join(', ')}');

    if (output.specAmendments.isNotEmpty) {
      sb.writeln('- Spec amendments:');
      for (final a in output.specAmendments) {
        sb.writeln('  - $a');
      }
    }

    if (output.newDependencies.isNotEmpty) {
      sb.writeln('- New dependencies declared:');
      for (final d in output.newDependencies) {
        sb.writeln('  ${d.toPromptLine()}');
      }
    }

    if (blockersCreated.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Blockers created');
      for (final t in blockersCreated) {
        sb.writeln(microBlockerLine(t));
      }
    }

    if (output.output.manualTasks.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Parked manual tasks');
      for (final t in output.output.manualTasks) {
        sb.writeln('- [ ] $t');
      }
    }

    sb
      ..writeln()
      ..writeln('## Gates')
      ..write(_gatesMarkdown(gates));

    final v = verify;
    if (v != null) {
      sb
        ..writeln()
        ..writeln('## Verify')
        ..write(microVerifyMarkdown(v));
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

// ---------------------------------------------------------------------------
// verify calibration
// ---------------------------------------------------------------------------

/// Result of 'Verify stored output…' (the mutation calibration): one verify
/// call against a stored `wp_NN_output.json`, persisted as
/// `micro/wp_NN_verify_calibration_<ts>.json` + `.md`. Never touches the
/// ledger.
class MicroVerifyCalibrationResult extends PersistableResult {
  final String planId;
  final int wpIndex;
  final String wpTitle;
  final WpVerifyResult verify;
  final List<String> deliveredFiles;
  final String callLabel;
  final String _ts;

  MicroVerifyCalibrationResult({
    required this.planId,
    required this.wpIndex,
    required this.wpTitle,
    required this.verify,
    this.deliveredFiles = const <String>[],
    this.callLabel = '',
    required super.commitMessage,
    super.rawJson,
  }) : _ts = _nowTs();

  String get _base => 'wp_${wpIndex.toString().padLeft(2, '0')}_verify_calibration_$_ts';

  @override
  Map<String, String> filesToPersist() => {
        '${_microDir(planId)}/$_base.json': v2Pretty.convert(verify.toJson()),
        '${_microDir(planId)}/$_base.md': toMarkdown(),
      };

  @override
  Map<String, String> filesToPersistWithRaw() {
    final map = Map<String, String>.from(filesToPersist());
    if (rawJson != null && rawJson!.trim().isNotEmpty) {
      map['${_microDir(planId)}/${_base}_raw.json'] = rawJson!;
    }
    return map;
  }

  String toMarkdown() {
    final sb = StringBuffer()
      ..writeln('# Verify calibration — WP $wpIndex · $wpTitle')
      ..writeln()
      ..writeln('_The ledger was NOT touched. Compare the verdict with the mutation you made._');
    if (callLabel.isNotEmpty) sb.writeln('- AI call: $callLabel');
    sb
      ..writeln()
      ..writeln('## Files verified (${deliveredFiles.length})');
    if (deliveredFiles.isEmpty) {
      sb.writeln('(none)');
    } else {
      for (final f in deliveredFiles) {
        sb.writeln('- `$f`');
      }
    }
    sb
      ..writeln()
      ..writeln('## Verdict')
      ..write(microVerifyMarkdown(verify));
    return sb.toString();
  }
}

// ---------------------------------------------------------------------------
// review map-reduce
// ---------------------------------------------------------------------------

/// Result of the v2 map-reduce review; persisted as `micro/review_<ts>.md`
/// + `.json` (reducer output + mapper outputs).
class MicroReviewResult extends PersistableResult {
  final String planId;
  final String planName;
  final String focus;
  final ReviewReduceOutput output;
  final List<ReviewMapOutput> mappers;
  final List<GateResult> finalGates;
  final String callLabel;
  final String _ts;

  MicroReviewResult({
    required this.planId,
    required this.planName,
    required this.focus,
    required this.output,
    required this.mappers,
    this.finalGates = const <GateResult>[],
    this.callLabel = '',
    required super.commitMessage,
    super.rawJson,
  }) : _ts = _nowTs();

  bool get passed => output.passed;

  bool get hasFollowUps => output.output.followUpWorkPackages.isNotEmpty;

  @override
  Map<String, String> filesToPersist() => {
        '${_microDir(planId)}/review_$_ts.md': toMarkdown(),
        '${_microDir(planId)}/review_$_ts.json': v2Pretty.convert({
          ...output.toJson(),
          'mappers': mappers.map((m) => m.toJson()).toList(growable: false),
          'finalGates': finalGates.map((g) => g.toJson()).toList(growable: false),
        }),
      };

  @override
  Map<String, String> filesToPersistWithRaw() {
    final map = Map<String, String>.from(filesToPersist());
    if (rawJson != null && rawJson!.trim().isNotEmpty) {
      map['${_microDir(planId)}/review_${_ts}_raw.json'] = rawJson!;
    }
    return map;
  }

  String toMarkdown() {
    final o = output.output;
    final sb = StringBuffer()
      ..writeln('# v2 Review — $planName')
      ..writeln()
      ..writeln('- Result: ${passed ? 'PASSED' : 'NOT PASSED'}')
      ..writeln('- Focus: ${focus.trim().isEmpty ? '(default)' : focus.trim().replaceAll('\n', ' ')}')
      ..writeln('- Mappers: ${mappers.length} project(s)')
      ..writeln('- Seam conflicts: ${output.seamConflicts.length}')
      ..writeln('- Follow-ups: ${o.followUpWorkPackages.length}');
    if (callLabel.isNotEmpty) sb.writeln('- Reducer call: $callLabel');

    sb
      ..writeln()
      ..writeln('## Verdict')
      ..writeln(o.verdict.trim().isEmpty ? '(empty verdict)' : o.verdict.trim());

    if (output.seamConflicts.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Seam conflicts');
      for (final s in output.seamConflicts) {
        sb.writeln('- $s');
      }
    }

    sb
      ..writeln()
      ..writeln('## Final gates')
      ..write(_gatesMarkdown(finalGates, tailLines: 20));

    if (o.followUpWorkPackages.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Proposed follow-up work packages (${o.followUpWorkPackages.length})');
      for (var i = 0; i < o.followUpWorkPackages.length; i++) {
        sb.write(o.followUpWorkPackages[i].toPromptBlock(includeDetails: true, includeStatus: false));
        if (i < output.followUpContracts.length) sb.write(output.followUpContracts[i].toPromptBlock());
      }
    }

    if (o.manualTasksToVerify.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Manual tasks to verify');
      for (final t in o.manualTasksToVerify) {
        sb.writeln('- [ ] $t');
      }
    }

    sb
      ..writeln()
      ..writeln('## Mapper outputs');
    if (mappers.isEmpty) {
      sb.writeln('(none)');
    } else {
      for (final m in mappers) {
        sb
          ..write(m.toMarkdown())
          ..writeln();
      }
    }

    return sb.toString();
  }
}

// ---------------------------------------------------------------------------
// run summary
// ---------------------------------------------------------------------------

/// The outcome of one `runAll` / `continueAfterCheckpoint` pass — what the
/// page shows when the run ends and what `micro/run_<ts>.md` records.
class MicroRunSummary {
  String planId = '';
  String planName = '';
  bool pausedAtCheckpoint = false;
  bool cancelled = false;
  int? failedWpIndex;
  String? failureReason;

  /// v2.1: the run paused before the next WP because blocker tasks are open
  /// (plan-level dependencies, WP-level declarations, bootstrap/manual).
  bool pausedForBlockers = false;
  int openBlockers = 0;
  List<String> blockerTitles = <String>[];

  final List<int> executedWps = <int>[];
  final List<int> appliedWps = <int>[];
  final Map<int, int> attemptsByWp = <int, int>{};
  final Map<int, bool> verifyPassedByWp = <int, bool>{};
  final Map<int, bool> gatesGreenByWp = <int, bool>{};
  final List<GateResult> finalGates = <GateResult>[];
  final List<String> commits = <String>[];
  final List<String> notes = <String>[];
  final List<String> seamConflicts = <String>[];

  bool? reviewPassed;
  int followUpsAppended = 0;

  int requirementCount = 0;
  int mustCount = 0;
  int mustSatisfied = 0;
  int satisfiedCount = 0;

  MicroCallStats stats = MicroCallStats.empty;

  /// Ran to the end without cancellation, failure or a pause (checkpoint or
  /// open blockers).
  bool get succeeded =>
      !cancelled &&
      failedWpIndex == null &&
      !pausedAtCheckpoint &&
      !pausedForBlockers &&
      failureReason == null;

  bool get finalGatesGreen => finalGates.every((g) => g.ok);

  String get resultLabel {
    if (pausedAtCheckpoint) return 'PAUSED AT CHECKPOINT — accept the spec to continue';
    if (pausedForBlockers) {
      return 'PAUSED — $openBlockers blocker task(s) open (run or skip them, then Continue run)';
    }
    if (cancelled) return 'CANCELLED';
    if (failedWpIndex != null) return 'FAILED at WP $failedWpIndex: ${failureReason ?? '(no reason)'}';
    if (failureReason != null) return 'FAILED: $failureReason';
    if (reviewPassed == false) return 'COMPLETED — review NOT PASSED';
    return 'COMPLETED';
  }

  String toMarkdown() {
    final sb = StringBuffer()
      ..writeln('# Micro Shaper v2 run — ${planName.isEmpty ? planId : planName}')
      ..writeln()
      ..writeln('- Plan id: ${planId.isEmpty ? '(none)' : planId}')
      ..writeln('- Result: $resultLabel')
      ..writeln('- Executed: ${executedWps.isEmpty ? '(none)' : executedWps.map((i) => 'WP $i').join(', ')}')
      ..writeln('- Applied: ${appliedWps.isEmpty ? '(none)' : appliedWps.map((i) => 'WP $i').join(', ')}');

    if (attemptsByWp.isNotEmpty) {
      final keys = attemptsByWp.keys.toList()..sort();
      sb.writeln('- Rounds: ${keys.map((k) => 'WP $k ×${attemptsByWp[k]}'
          '${gatesGreenByWp[k] == false ? ' (gate RED)' : ''}'
          '${verifyPassedByWp[k] == false ? ' (verify open)' : ''}').join(', ')}');
    }

    sb.writeln(
        '- Final gates: ${finalGates.isEmpty ? '(none run)' : finalGates.map((g) => g.label).join('; ')}');

    if (pausedForBlockers || blockerTitles.isNotEmpty) {
      sb.writeln('- Blockers: $openBlockers open — the run continues after they are done or skipped');
    }

    if (requirementCount > 0) {
      sb.writeln(
          '- Ledger: $mustSatisfied/$mustCount must-requirements satisfied · $satisfiedCount/$requirementCount total');
    }

    if (reviewPassed != null) {
      sb.writeln(
          '- Review: ${reviewPassed! ? 'PASSED' : 'NOT PASSED'} · $followUpsAppended follow-up(s) appended · ${seamConflicts.length} seam conflict(s)');
    }

    sb.writeln('- Commits: ${commits.isEmpty ? '(none)' : commits.length}');

    if (blockerTitles.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Blockers');
      for (final t in blockerTitles) {
        sb.writeln('- [ ] $t');
      }
    }

    if (seamConflicts.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Seam conflicts');
      for (final s in seamConflicts) {
        sb.writeln('- $s');
      }
    }

    if (commits.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Commits');
      for (final c in commits) {
        sb.writeln('- $c');
      }
    }

    if (notes.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## Notes');
      for (final n in notes) {
        sb.writeln('- $n');
      }
    }

    sb
      ..writeln()
      ..writeln('## AI calls, time & cost')
      ..writeln(stats.calls == 0 ? 'No calls logged.' : stats.toMarkdown());

    return sb.toString();
  }
}

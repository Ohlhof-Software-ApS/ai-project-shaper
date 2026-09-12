import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:flutter_test/flutter_test.dart';

MicroPlan _plan() {
  return MicroPlan.fresh(
    workPlanId: 'plan1',
    projectRoot: '/ws/project_a',
    valueMoment: 'Homepage renders',
    moneyMoment: 'Skizze CTA converts',
  ).withSpecAndRequirements('# Spec\nModules: web.', const [
    Requirement(id: 'r1', text: 'Hero renders'),
    Requirement(id: 'R2', text: 'CTA posts to API'),
    Requirement(id: 'R3', text: 'Footer has imprint'),
    Requirement(id: 'R4', text: 'Dark mode', priority: RequirementPriority.should),
  ]).withContracts(const {
    1: WpContract(wpIndex: 1, requirementIds: ['R1', 'R2'], provides: ['Hero component'], acceptanceCriteria: ['R1: hero visible']),
    2: WpContract(wpIndex: 2, requirementIds: ['R2', 'R9'], consumes: ['Hero component']),
  });
}

WpVerifyResult _verify({
  required int attempt,
  required bool passed,
  List<String> satisfied = const [],
  List<String> missing = const [],
  List<CriterionVerdict> criteria = const [],
}) =>
    WpVerifyResult(
      at: DateTime(2026, 9, 20, 10, attempt),
      attempt: attempt,
      passed: passed,
      criteria: criteria,
      satisfiedRequirementIds: satisfied,
      missingRequirementIds: missing,
      fixInstructions: passed ? '' : 'fix it',
      rawSummary: 'summary $attempt',
    );

void main() {
  group('spec & requirements', () {
    test('ids are normalised, checkpoint accepts', () {
      final p = _plan();
      expect(p.checkpoint, MicroCheckpoint.specPending);
      expect(p.requirements.map((q) => q.id), ['R1', 'R2', 'R3', 'R4']);
      expect(p.mustCount, 3);
      expect(p.openMustCount, 3);
      expect(p.acceptSpec().specAccepted, isTrue);
    });

    test('coverageWarnings: unreferenced must + unknown contract id', () {
      final w = _plan().coverageWarnings();
      expect(w.length, 2);
      expect(w[0], contains('R3'));
      expect(w[1], contains('R9'));
      expect(w.any((x) => x.contains('R4')), isFalse);
    });

    test('toContextMarkdown carries spec, ledger lines and amendments', () {
      final md = _plan().addAmendments(1, ['API base url lives in env']).toContextMarkdown();
      expect(md, contains('### SYSTEM SPEC ###'));
      expect(md, contains('Value moment: Homepage renders'));
      expect(md, contains('- R1 [must][open] Hero renders'));
      expect(md, contains('### SPEC AMENDMENTS'));
      expect(md, contains('- WP 1 ('));
      expect(_plan().toContextMarkdown(), isNot(contains('SPEC AMENDMENTS')));
    });
  });

  group('ledger', () {
    test('applyVerifyToLedger marks satisfied with citations, missing otherwise, never regresses', () {
      var p = _plan().markInProgress(1);
      expect(p.requirementById('R1')!.status, RequirementStatus.inProgress);
      expect(p.requirementById('R2')!.wpIndexes, [1]);

      final v1 = _verify(
        attempt: 1,
        passed: false,
        satisfied: ['r1'],
        missing: ['R2'],
        criteria: const [
          CriterionVerdict(criterion: 'R1: hero visible', status: CriterionStatus.pass, citation: 'src/Hero.tsx:12'),
          CriterionVerdict(criterion: 'R2: CTA posts', status: CriterionStatus.fail, note: 'handler missing'),
        ],
      );
      p = p.recordVerify(1, v1).applyVerifyToLedger(1, v1);

      expect(p.requirementById('R1')!.status, RequirementStatus.satisfied);
      expect(p.requirementById('R1')!.citations, ['src/Hero.tsx:12']);
      expect(p.requirementById('R2')!.status, RequirementStatus.missing);
      expect(p.openMustCount, 2);
      expect(p.satisfiedCount, 1);

      final v2 = _verify(attempt: 1, passed: true, satisfied: ['R2']);
      p = p.recordVerify(2, v2).applyVerifyToLedger(2, v2);
      expect(p.requirementById('R2')!.status, RequirementStatus.satisfied);
      expect(p.requirementById('R2')!.wpIndexes, [1, 2]);

      final v3 = _verify(attempt: 1, passed: false, missing: ['R1', 'R2']);
      p = p.recordVerify(3, v3).applyVerifyToLedger(3, v3);
      expect(p.requirementById('R1')!.status, RequirementStatus.satisfied);
      expect(p.requirementById('R2')!.status, RequirementStatus.satisfied);
      expect(p.requirementById('R1')!.wpIndexes, [1, 3]);
      expect(p.latestVerify(3)!.attempt, 1);
      expect(p.latestVerify(9), isNull);
    });

    test('ledgerMatrix cells', () {
      var p = _plan();
      var rows = p.ledgerMatrix();
      expect(rows.length, 4);
      expect(rows[0].cells, {1: LedgerCell.planned, 2: LedgerCell.none});
      expect(rows[2].cells, {1: LedgerCell.none, 2: LedgerCell.none});

      p = p.markInProgress(1);
      expect(p.ledgerMatrix()[0].cells[1], LedgerCell.inProgress);

      final v = _verify(attempt: 1, passed: false, satisfied: ['R1'], missing: ['R2']);
      p = p.recordVerify(1, v).applyVerifyToLedger(1, v);
      rows = p.ledgerMatrix();
      expect(rows[0].cells[1], LedgerCell.satisfied);
      expect(rows[1].cells[1], LedgerCell.missing);
      expect(rows[1].cells[2], LedgerCell.planned);
    });
  });

  group('json roundtrip', () {
    test('toJson → fromJson preserves the sidecar', () {
      var p = _plan().acceptSpec().markInProgress(1);
      final v = _verify(
        attempt: 2,
        passed: true,
        satisfied: ['R1', 'R2'],
        criteria: const [CriterionVerdict(criterion: 'R1 ok', status: CriterionStatus.pass, citation: 'a.dart:1')],
      );
      p = p
          .recordVerify(1, v)
          .applyVerifyToLedger(1, v)
          .recordGate(1, GateResult(at: DateTime(2026, 9, 20), attempt: 1, projectRoot: '/ws/web', command: 'npm run build', exitCode: 0, tail: 'ok'))
          .addAmendments(1, ['learned X'])
          .logStage(StageLogEntry(at: DateTime(2026, 9, 20), stage: 'wp_execute', wpIndex: 1, provider: 'gemini', model: 'gemini-3.8-flash', contextMode: 'selected', fullFiles: 4, surfaceFiles: 40, inputTokens: 1000, outputTokens: 200, durationMs: 5000))
          .withRoutingSnapshot({'wp_execute': 'gemini/gemini-3.8-flash'});

      final json = jsonDecode(p.toPrettyJson()) as Map<String, dynamic>;
      final back = MicroPlan.fromJson(json);

      expect(back.workPlanId, 'plan1');
      expect(back.projectRoot, '/ws/project_a');
      expect(back.checkpoint, MicroCheckpoint.specAccepted);
      expect(back.systemSpec, p.systemSpec);
      expect(back.valueMoment, 'Homepage renders');
      expect(back.moneyMoment, 'Skizze CTA converts');
      expect(back.requirements.length, 4);
      expect(back.requirementById('R1')!.status, RequirementStatus.satisfied);
      expect(back.requirementById('R1')!.citations, ['a.dart:1']);
      expect(back.requirementById('R4')!.priority, RequirementPriority.should);
      expect(back.contracts.keys.toList()..sort(), [1, 2]);
      expect(back.contracts[1]!.provides, ['Hero component']);
      expect(back.contracts[2]!.wpIndex, 2);
      expect(back.verifyResults[1]!.single.attempt, 2);
      expect(back.verifyResults[1]!.single.criteria.single.citation, 'a.dart:1');
      expect(back.latestGate(1)!.ok, isTrue);
      expect(back.latestGate(1)!.command, 'npm run build');
      expect(back.specAmendments.single.text, 'learned X');
      expect(back.stageLog.single.model, 'gemini-3.8-flash');
      expect(back.stageLog.single.wpIndex, 1);
      expect(back.routingSnapshot['wp_execute'], 'gemini/gemini-3.8-flash');
    });

    test('fromJson tolerates missing fields and list-shaped contracts', () {
      final p = MicroPlan.fromJson({
        'workPlanId': 'x',
        'requirements': [
          {'text': 'no id', 'priority': 'SHOULD'},
        ],
        'contracts': [
          {'index': 4, 'requirementIds': ['r1']},
        ],
      });
      expect(p.requirements.single.id, 'R1');
      expect(p.requirements.single.priority, RequirementPriority.should);
      expect(p.contracts[4]!.requirementIds, ['R1']);
      expect(p.checkpoint, MicroCheckpoint.specPending);
    });
  });

  group('WpContract', () {
    test('fromLegacy: deliverable + bullet/numbered lines, hub files as context', () {
      const wp = WorkPackage(
        index: 3,
        title: 'legacy',
        deliverable: 'compiles and shows X',
        hubFiles: ['lib/main.dart'],
        details: 'Intro text.\n- add a service\n* wire the button\n1. write a test\n2) another\nplain line',
      );
      final c = WpContract.fromLegacy(wp);
      expect(c.wpIndex, 3);
      expect(c.acceptanceCriteria, ['compiles and shows X', 'add a service', 'wire the button', 'write a test', 'another']);
      expect(c.contextFiles, ['lib/main.dart']);
      expect(c.provides, isEmpty);
      expect(c.consumes, isEmpty);
      final block = c.toPromptBlock();
      expect(block, startsWith('### CONTRACT OF WP 3 ###'));
      expect(block, contains('- add a service'));
      expect(block, contains('Context files: lib/main.dart'));
    });
  });
}

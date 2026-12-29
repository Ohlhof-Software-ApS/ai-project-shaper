import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/v2/context/context_selector.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:ai_project_shaper/v2/stages/v2_stages.dart';
import 'package:flutter_test/flutter_test.dart';

WorkPlan _plan() {
  final plan = WorkPlan.fromDraft(
    const PlanDraft(
      name: 'Homepage v2',
      goal: 'Build the challenger homepage.',
      valueMoment: 'The homepage renders with a working booking card',
      coreRisk: 'Does the spec capture the money moment?',
      assumptions: [PlanAssumption(id: 'a1', text: 'Stack is Vite+React', recommendation: 'yes')],
      workPackages: [
        WorkPackage(index: 1, title: 'API types', deliverable: 'src/api/types.ts compiles', files: ['src/api/types.ts']),
        WorkPackage(
            index: 2,
            title: 'Booking card',
            deliverable: 'BookingCard renders slots',
            files: ['src/components/BookingCard.tsx'],
            details: 'Render one chip per slot.'),
        WorkPackage(index: 3, title: 'Wire up', deliverable: 'App shows the card', files: ['src/App.tsx']),
      ],
      assetManifest: [PlannedAsset(path: 'public/images/hero.png', purpose: 'hero image', aspectRatio: '16:9')],
    ),
    projectRoot: '/ws/homepage_v2',
    configName: 'default',
    scopeRelPaths: const ['src'],
    prompt: 'build it',
  );
  return plan.markWp(1, status: WorkPackageStatus.applied, appliedAt: DateTime(2026, 9, 20));
}

MicroPlan _micro(WorkPlan plan) => MicroPlan.forPlan(plan, moneyMoment: 'The booking CTA converts')
    .withSpecAndRequirements('## Projects & modules\nhomepage_v2: Vite app.', const [
      Requirement(id: 'R1', text: 'BookingCard renders the slots returned by GET /slots'),
      Requirement(id: 'R2', text: 'Dark mode', priority: RequirementPriority.should),
    ])
    .withContracts(const {
      2: WpContract(
        wpIndex: 2,
        requirementIds: ['R1'],
        provides: ['export function BookingCard(props: { slots: Slot[] }) in src/components/BookingCard.tsx'],
        consumes: ['Slot from WP 1, src/api/types.ts'],
        acceptanceCriteria: ['BookingCard renders one chip per slot', 'BookingCard shows the callback form on 503'],
      ),
      3: WpContract(wpIndex: 3, provides: ['App renders BookingCard'], consumes: ['BookingCard from WP 2']),
    });

ContextSelection _selection() => ContextSelection(
      mode: ContextMode.selected,
      fullFiles: const [],
      surfaceSection: '',
      budgetTokens: 1000,
      estimatedTokens: 0,
      dropped: const [],
      explanation: 'Context preflight — mode: selected · WP 2 · budget 1000 tokens',
    );

void main() {
  group('SpecCraftPart', () {
    test('parse minimal: missing arrays, fallback ids', () {
      final d = SpecCraftPart.parse({
        'name': 'Homepage',
        'requirements': [
          {'text': 'Hero renders'}
        ],
      });
      expect(d.name, 'Homepage');
      expect(d.requirements.single.id, 'R1');
      expect(d.requirements.single.priority, RequirementPriority.must);
      expect(d.assumptions, isEmpty);
      expect(d.assetManifest, isEmpty);
      expect(d.projects, isEmpty);
      expect(d.hasVisualLayer, isFalse);
      expect(d.systemSpec, '');
    });

    test('parse rich: ids normalised, empties dropped, assets deduped, projects, toPlanDraft', () {
      final d = SpecCraftPart.parse({
        'name': 'Challenger homepage',
        'valueMoment': 'Page renders',
        'moneyMoment': 'CTA converts',
        'coreRisk': 'Money moment missed',
        'goal': '## What\nBuild.\n## Not in this round\n- x',
        'systemSpec': '## Projects & modules\nweb: Vite',
        'requirements': [
          {'id': 'r1', 'text': 'Hero renders', 'priority': 'must', 'source': 'intent'},
          {'id': 'R2', 'text': 'Dark mode', 'priority': 'SHOULD', 'source': 'derived'},
          {'id': 'R3', 'text': ''},
        ],
        'assumptions': [
          {'id': 'a1', 'text': 'Core risk', 'recommendation': 'checkpoint on'},
          {'text': 'no id'},
          {'text': ''},
        ],
        'visualStrategy': 'editorial photo',
        'assetManifest': [
          {'path': 'public/images/hero.png', 'aspectRatio': '16:9', 'purpose': 'hero', 'source': 'generate', 'prompt': 'p'},
          {'path': 'public/images/hero.png', 'purpose': 'dup'},
          {'path': '../evil.png'},
        ],
        'projects': [
          {'folder': 'homepage_v2', 'kind': 'vite-react-ts', 'role': 'web'},
          {'folder': ''},
          {'folder': 'homepage_v2/', 'role': 'dup'},
        ],
      });

      expect(d.requirements.map((q) => q.id), ['R1', 'R2']);
      expect(d.requirements[1].priority, RequirementPriority.should);
      expect(d.requirements[1].source, 'derived');
      expect(d.mustCount, 1);
      expect(d.assumptions.map((a) => a.id), ['a1', 'a2']);
      expect(d.assetManifest.length, 1);
      expect(d.projects.single.folder, 'homepage_v2');
      expect(d.hasVisualLayer, isTrue);
      expect(d.projectsBlock(), contains('- homepage_v2 (vite-react-ts): web'));

      final pd = d.toPlanDraft(workPackages: const [WorkPackage(index: 1, title: 'x')], changeSummary: 'cs');
      expect(pd.name, 'Challenger homepage');
      expect(pd.goal, contains('Not in this round'));
      expect(pd.assumptions.length, 2);
      expect(pd.assetManifest.single.path, 'public/images/hero.png');
      expect(pd.workPackages.single.title, 'x');
      expect(pd.changeSummary, 'cs');
    });

    test('buildInput carries intent, conversation note and my note', () {
      final input = SpecCraftPart.buildInput(intent: 'Build a homepage', hasConversation: true, myNote: 'No images');
      expect(input, contains('Build a homepage'));
      expect(input, contains('conversation history'));
      expect(input, contains('MY NOTE FOR THE SPEC'));
      expect(input, contains('No images'));
      expect(SpecCraftPart.buildInput(intent: 'x', hasConversation: false), isNot(contains('MY NOTE')));
    });
  });

  group('MicroPlanCraftPart', () {
    test('parse minimal: index fallback, contracts aligned, pending status', () {
      final d = MicroPlanCraftPart.parse({
        'workPackages': [
          {'title': 'A', 'status': 'applied'},
          {'title': 'B', 'requirementIds': 'r1'},
        ],
      });
      expect(d.workPackages.map((w) => w.index), [1, 2]);
      expect(d.contracts.keys.toList(), [1, 2]);
      expect(d.contracts[2]!.requirementIds, ['R1']);
      expect(d.workPackages.every((w) => w.status == WorkPackageStatus.pending), isTrue);
      expect(d.workPackages.every((w) => w.source == WorkPackageSource.plan), isTrue);
      expect(d.changeSummary, '');
    });

    test('parse rich: duplicate indexes renumbered in list order, contracts follow', () {
      final d = MicroPlanCraftPart.parse({
        'workPackages': [
          {
            'index': 2,
            'title': 'Types',
            'files': ['src/api/types.ts'],
            'provides': ['type Slot in src/api/types.ts'],
            'acceptanceCriteria': 'Slot has startTime and endTime',
          },
          {
            'index': 2,
            'title': 'Card',
            'consumes': ['Slot from WP 1'],
            'contextFiles': ['./src/api/types.ts', ''],
            'requirementIds': ['r1', 'R2'],
          },
          {'title': '', 'details': 'ghost'},
        ],
        'changeSummary': '- two packages',
      });
      expect(d.workPackages.map((w) => w.index), [1, 2]);
      expect(d.workPackages.map((w) => w.title), ['Types', 'Card']);
      expect(d.contracts[1]!.wpIndex, 1);
      expect(d.contracts[1]!.provides, ['type Slot in src/api/types.ts']);
      expect(d.contracts[1]!.acceptanceCriteria, ['Slot has startTime and endTime']);
      expect(d.contracts[2]!.consumes, ['Slot from WP 1']);
      expect(d.contracts[2]!.contextFiles, ['src/api/types.ts']);
      expect(d.contracts[2]!.requirementIds, ['R1', 'R2']);
      expect(d.changeSummary, '- two packages');
    });

    test('parse sorts valid unsorted indexes and keeps them', () {
      final d = MicroPlanCraftPart.parse({
        'workPackages': [
          {'index': 3, 'title': 'three'},
          {'index': 1, 'title': 'one'},
        ],
      });
      expect(d.workPackages.map((w) => w.index), [1, 3]);
      expect(d.contracts.keys.toList(), [1, 3]);
      expect(MicroPlanCraftPart.parse({}).isEmpty, isTrue);
    });

    test('buildInput carries header, spec, ledger, projects, assets, note', () {
      final plan = _plan();
      final micro = _micro(plan);
      final input = MicroPlanCraftPart.buildInput(
        micro: micro,
        planName: plan.name,
        goal: plan.goal,
        assumptions: plan.assumptions,
        visualStrategy: 'editorial',
        assetManifest: plan.assetManifest,
        projects: const [SpecProject(folder: 'homepage_v2', kind: 'vite', role: 'web')],
        myNote: 'keep it small',
      );
      expect(input, contains('Plan: Homepage v2'));
      expect(input, contains('### SYSTEM SPEC ###'));
      expect(input, contains('Money moment: The booking CTA converts'));
      expect(input, contains('- R1 [must][open]'));
      expect(input, contains('- homepage_v2 (vite): web'));
      expect(input, contains('- a1 [open] Stack is Vite+React'));
      expect(input, contains('public/images/hero.png'));
      expect(input, contains('MY NOTE FOR THE PLAN'));
      expect(input, contains('keep it small'));
    });
  });

  group('MicroWpExecutePart', () {
    test('parse minimal and rich', () {
      final min = MicroWpExecutePart.parse({});
      expect(min.output.files, isEmpty);
      expect(min.requirementsAddressed, isEmpty);
      expect(min.specAmendments, isEmpty);
      expect(min.hasFiles, isFalse);

      final rich = MicroWpExecutePart.parse({
        'files': [
          {'fileName': 'src/a.ts', 'code': 'a\nb'},
          {'fileName': '', 'code': 'ghost'},
        ],
        'manualTasks': 'npm install',
        'summary': 'done',
        'requirementsAddressed': 'r1',
        'specAmendments': ['Added type SlotsResponse in src/api/types.ts'],
      });
      expect(rich.output.files.single.fileName, 'src/a.ts');
      expect(rich.output.files.single.lineCount, 2);
      expect(rich.output.manualTasks, ['npm install']);
      expect(rich.requirementsAddressed, ['R1']);
      expect(rich.specAmendments.single, contains('SlotsResponse'));
      expect(rich.toJson()['requirementsAddressed'], ['R1']);
    });

    test('buildInput attempt 1: contract block, plan context, no fix sections', () {
      final plan = _plan();
      final micro = _micro(plan);
      final wp = plan.wpByIndex(2)!;
      final input = MicroWpExecutePart.buildInput(
        plan: plan,
        micro: micro,
        wp: wp,
        contract: micro.contractFor(2)!,
        selection: _selection(),
      );

      expect(input, contains('### CONTRACT OF WP 2 ###'));
      expect(input, contains('BookingCard renders one chip per slot'));
      expect(input, contains('Money moment: The booking CTA converts'));
      expect(input, contains('Already applied'));
      expect(input, contains('- WP 1 API types'));
      expect(input, contains('Coming later'));
      expect(input, contains('- WP 3 Wire up — provides: App renders BookingCard'));
      expect(input, contains('### SYSTEM SPEC ###'));
      expect(input, contains('### PLANNED ASSETS'));
      expect(input, contains('public/images/hero.png'));
      expect(input, contains('### THE WORK PACKAGE TO EXECUTE NOW ###'));
      expect(input, contains('Render one chip per slot.'));
      expect(input, contains('### CONTEXT YOU HAVE ###'));
      expect(input, contains('Context preflight — mode: selected · WP 2'));
      expect(input, isNot(contains('FIX ROUND')));
      expect(input, isNot(contains('VERIFY FINDINGS')));
      expect(input, isNot(contains('MY NOTE')));
    });

    test('buildInput attempt 2: gate output, verify findings and my note', () {
      final plan = _plan();
      final micro = _micro(plan);
      final wp = plan.wpByIndex(2)!;
      final verify = WpVerifyResult(
        at: DateTime(2026, 9, 20),
        attempt: 1,
        passed: false,
        criteria: const [
          CriterionVerdict(criterion: 'BookingCard renders one chip per slot', status: CriterionStatus.pass, citation: 'src/components/BookingCard.tsx:20'),
          CriterionVerdict(criterion: 'BookingCard shows the callback form on 503', status: CriterionStatus.fail, note: 'no handler for 503'),
        ],
        satisfiedRequirementIds: const [],
        missingRequirementIds: const ['R1'],
        seamDeviations: const ['BookingCard takes slots: string[] instead of Slot[] (src/components/BookingCard.tsx:8)'],
        fixInstructions: 'Add the 503 branch in BookingCard.tsx',
      );

      final input = MicroWpExecutePart.buildInput(
        plan: plan,
        micro: micro,
        wp: wp,
        contract: micro.contractFor(2)!,
        selection: _selection(),
        gateErrors: 'error TS2304: Cannot find name Slot',
        verifyFindings: verify,
        hint: 'keep the chip names',
        attempt: 2,
      );

      expect(input, contains('### FIX ROUND 2 — GATE OUTPUT ###'));
      expect(input, contains('error TS2304'));
      expect(input, contains('### VERIFY FINDINGS (fix these, keep everything else) ###'));
      expect(input, contains('[fail] BookingCard shows the callback form on 503 — no handler for 503'));
      expect(input, isNot(contains('[pass] BookingCard renders one chip per slot')));
      expect(input, contains('Missing requirement ids: R1'));
      expect(input, contains('Seam deviations:'));
      expect(input, contains('Add the 503 branch in BookingCard.tsx'));
      expect(input, contains('MY NOTE FOR THIS WORK PACKAGE'));
      expect(input, contains('keep the chip names'));
    });
  });

  group('WpVerifyPart.parse', () {
    test('passed as 1 / true / "1" with a cited criterion, rejects 0, missing and no criteria', () {
      const cited = [
        {'criterion': 'A', 'status': 'pass', 'citation': 'src/a.ts:1'}
      ];
      expect(WpVerifyPart.parse({'passed': 1, 'criteria': cited}, attempt: 1).passed, isTrue);
      expect(WpVerifyPart.parse({'passed': true, 'criteria': cited}, attempt: 1).passed, isTrue);
      expect(WpVerifyPart.parse({'passed': '1', 'criteria': cited}, attempt: 1).passed, isTrue);
      expect(WpVerifyPart.parse({'passed': 0, 'criteria': cited}, attempt: 1).passed, isFalse);
      expect(WpVerifyPart.parse({}, attempt: 3).passed, isFalse);
      expect(WpVerifyPart.parse({}, attempt: 3).attempt, 3);
      expect(WpVerifyPart.parse({}, attempt: 3).criteria, isEmpty);
      expect(WpVerifyPart.parse({'passed': 1}, attempt: 1).passed, isFalse,
          reason: 'no judged criterion — the verifier never passes on the flag alone');
    });

    test('rich: pass without citation downgraded, fail forces not passed, string ids tolerated', () {
      final r = WpVerifyPart.parse({
        'criteria': [
          {'criterion': 'A', 'status': 'pass', 'citation': 'src/a.ts:12', 'note': 'ok'},
          {'criterion': 'B', 'status': 'PASS', 'citation': ''},
          {'criterion': 'C', 'status': 'fail', 'note': 'no handler'},
          {'criterion': '', 'status': 'pass', 'citation': 'x:1'},
        ],
        'satisfiedRequirementIds': 'r1',
        'missingRequirementIds': ['r2', 'R1'],
        'seamDeviations': 'endTime is a number',
        'passed': 1,
        'fixInstructions': 'Add the handler',
        'summary': 'mixed',
      }, attempt: 2);

      expect(r.attempt, 2);
      expect(r.passed, isFalse);
      expect(r.criteria.length, 3);
      expect(r.criteria[0].passed, isTrue);
      expect(r.criteria[1].status, CriterionStatus.unclear);
      expect(r.criteria[1].note, contains('without citation'));
      expect(r.criteria[2].status, CriterionStatus.fail);
      expect(r.satisfiedRequirementIds, ['R1']);
      expect(r.missingRequirementIds, ['R2']);
      expect(r.seamDeviations, ['endTime is a number']);
      expect(r.fixInstructions, 'Add the handler');
      expect(r.rawSummary, 'mixed');
      expect(r.passCount, 1);
      expect(r.failCount, 1);
    });

    test('a missing must-requirement forces not passed, a missing should does not', () {
      final json = {
        'passed': 1,
        'criteria': [
          {'criterion': 'A', 'status': 'pass', 'citation': 'src/a.ts:1'}
        ],
        'missingRequirementIds': ['R5'],
      };
      expect(WpVerifyPart.parse(json, attempt: 1).passed, isTrue);
      expect(WpVerifyPart.parse(json, attempt: 1, mustRequirementIds: const ['r5']).passed, isFalse);
      expect(WpVerifyPart.parse(json, attempt: 1, mustRequirementIds: const ['R9']).passed, isTrue);
    });

    test('buildInput carries contract, ledger lines, spec, files, gate and summary', () {
      final plan = _plan();
      final micro = _micro(plan).addAmendments(1, ['Slot has an ISO endTime']);
      final input = WpVerifyPart.buildInput(
        wp: plan.wpByIndex(2)!,
        contract: micro.contractFor(2)!.copyWith(requirementIds: const ['R1', 'R9']),
        micro: micro,
        deliveredFiles: const ['src/components/BookingCard.tsx'],
        gateResults: [
          GateResult(at: DateTime(2026, 9, 20), attempt: 1, projectRoot: '/ws/homepage_v2', command: 'npm run build', exitCode: 1, tail: 'error TS2304'),
        ],
        executorSummary: 'Implemented the card.',
        attempt: 1,
      );
      expect(input, contains('### VERIFY WP 2 — Booking card (attempt 1) ###'));
      expect(input, contains('### CONTRACT OF WP 2 ###'));
      expect(input, contains('- R1 [must] BookingCard renders the slots'));
      expect(input, contains('- R9 (unknown to the ledger'));
      expect(input, contains('### SYSTEM SPEC (relevant sections are enough) ###'));
      expect(input, contains('Slot has an ISO endTime'));
      expect(input, contains('- src/components/BookingCard.tsx'));
      expect(input, contains('`npm run build` → exit 1 (RED)'));
      expect(input, contains('error TS2304'));
      expect(input, contains('Implemented the card.'));
    });
  });

  group('ReviewMapPart', () {
    test('parse minimal and rich, toMarkdown', () {
      final min = ReviewMapPart.parse({});
      expect(min.findings, isEmpty);
      expect(min.requirementVerdicts, isEmpty);
      expect(min.assumptionsAboutOtherModules, isEmpty);

      final rich = ReviewMapPart.parse({
        'findings': [
          {'severity': 'BLOCKER', 'text': 'no 503 handling', 'path': './src/api/booking.ts'},
          {'severity': 'weird', 'text': 'typo'},
          {'severity': 'major', 'text': ''},
        ],
        'requirementVerdicts': [
          {'id': 'r1', 'status': 'Satisfied', 'citation': 'src/a.ts:3'},
          {'id': 'R2', 'status': 'nope'},
          {'id': ''},
        ],
        'assumptionsAboutOtherModules': 'I assume the API returns endTime as an ISO string',
        'summary': 'ok-ish',
      }, projectFolder: 'homepage_v2');

      expect(rich.projectFolder, 'homepage_v2');
      expect(rich.findings.length, 2);
      expect(rich.findings[0].severity, ReviewSeverity.blocker);
      expect(rich.findings[0].path, 'src/api/booking.ts');
      expect(rich.findings[1].severity, ReviewSeverity.minor);
      expect(rich.blockerCount, 1);
      expect(rich.requirementVerdicts.length, 2);
      expect(rich.requirementVerdicts[0].id, 'R1');
      expect(rich.requirementVerdicts[0].status, VerdictStatus.satisfied);
      expect(rich.requirementVerdicts[1].status, VerdictStatus.unclear);
      expect(rich.assumptionsAboutOtherModules.single, contains('ISO string'));

      final md = rich.toMarkdown();
      expect(md, contains('## Project: homepage_v2'));
      expect(md, contains('- [blocker] no 503 handling (src/api/booking.ts)'));
      expect(md, contains('- R1: satisfied (src/a.ts:3)'));
      expect(md, contains('I assume the API returns endTime'));
    });

    test('buildInput names the project and carries spec, ledger and plan overview', () {
      final plan = _plan();
      final input = ReviewMapPart.buildInput(
        plan: plan,
        micro: _micro(plan),
        projectFolder: 'homepage_v2',
        projectRole: 'web',
        focus: '',
      );
      expect(input, contains('### REVIEW MAP — project homepage_v2 (web) ###'));
      expect(input, contains(ReviewMapPart.defaultFocus));
      expect(input, contains('### REQUIREMENTS LEDGER'));
      expect(input, contains('# Work plan: Homepage v2'));
    });
  });

  group('ReviewReducePart', () {
    test('parse: passed as true, follow-ups with contracts aligned, seam conflicts string', () {
      final r = ReviewReducePart.parse({
        'verdict': 'fine',
        'passed': true,
        'seamConflicts': 'API returns endTime as number, web expects string',
        'followUpWorkPackages': [
          {'title': '[major] fix seam', 'requirementIds': ['r3'], 'files': 'src/x.ts'},
          {'title': '', 'details': 'ghost'},
          {'title': '[blocker] handler', 'details': 'add it'},
        ],
        'manualTasksToVerify': ['env set?'],
      });
      expect(r.passed, isTrue);
      expect(r.output.verdict, 'fine');
      expect(r.output.followUpWorkPackages.length, 2);
      expect(r.output.followUpWorkPackages[0].source, WorkPackageSource.review);
      expect(r.output.followUpWorkPackages[0].files, ['src/x.ts']);
      expect(r.followUpContracts.length, 2);
      expect(r.followUpContracts[0].requirementIds, ['R3']);
      expect(r.followUpContracts[1].requirementIds, isEmpty);
      expect(r.seamConflicts.single, contains('endTime'));
      expect(r.output.manualTasksToVerify, ['env set?']);

      expect(ReviewReducePart.parse({}).passed, isFalse);
      expect(ReviewReducePart.parse({'passed': 0}).followUpContracts, isEmpty);
    });

    test('buildInput carries gates, mapper blocks, ledger and plan overview', () {
      final plan = _plan();
      final input = ReviewReducePart.buildInput(
        plan: plan,
        micro: _micro(plan),
        mapOutputs: [
          ReviewMapPart.parse({'summary': 'web ok', 'assumptionsAboutOtherModules': ['I assume the API exists']}, projectFolder: 'homepage_v2'),
        ],
        finalGates: [
          GateResult(at: DateTime(2026, 9, 20), attempt: 1, projectRoot: '/ws/homepage_v2', command: 'npm run build', exitCode: 0),
        ],
      );
      expect(input, contains('### REVIEW REDUCE — Homepage v2 ###'));
      expect(input, contains('`npm run build` → exit 0 (green)'));
      expect(input, contains('## Project: homepage_v2'));
      expect(input, contains('I assume the API exists'));
      expect(input, contains('### REQUIREMENTS LEDGER'));
      expect(input, contains(ReviewReducePart.defaultFocus));
    });
  });

  group('V2Stage', () {
    test('keys, labels and lookup', () {
      expect(V2Stage.wpExecute.key, 'wp_execute');
      expect(V2Stage.reviewReduce.key, 'review_reduce');
      expect(v2StageOf('review_map'), V2Stage.reviewMap);
      expect(v2StageOf('specCraft'), V2Stage.specCraft);
      expect(v2StageOf('PLAN_CRAFT'), V2Stage.planCraft);
      expect(v2StageOf('nope'), isNull);
      for (final s in V2Stage.values) {
        expect(s.label, isNotEmpty);
        expect(v2StageOf(s.key), s);
      }
    });
  });
}

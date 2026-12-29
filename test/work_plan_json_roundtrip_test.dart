import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:flutter_test/flutter_test.dart';

const _wp1 = WorkPackage(
  index: 1,
  title: 'WP one',
  goal: 'first',
  deliverable: 'compiles',
  files: ['lib/a.dart'],
  details: 'do a',
  manualTasks: ['run pub get'],
);

const _wp2 = WorkPackage(
  index: 2,
  title: 'WP two',
  goal: 'second',
  deliverable: 'screen shows X',
  files: ['lib/b.dart'],
  hubFiles: ['lib/main.dart'],
  details: 'do b',
  manualTasks: ['run pub get', 'add env'],
);

PlanDraft _draft({
  List<WorkPackage>? wps,
  List<PlanAssumption>? assumptions,
  String changeSummary = '',
  String name = 'Test plan',
}) {
  return PlanDraft(
    name: name,
    goal: 'Build the thing',
    valueMoment: 'Click X and see Y',
    coreRisk: 'Does Z fit?',
    assumptions: assumptions ?? const [PlanAssumption(id: 'a1', text: 'A1', recommendation: 'yes')],
    workPackages: wps ?? const [_wp1, _wp2],
    changeSummary: changeSummary,
  );
}

WorkPlan _plan({List<WorkPackage>? wps, List<PlanAssumption>? assumptions}) {
  return WorkPlan.fromDraft(
    _draft(wps: wps, assumptions: assumptions),
    projectRoot: '/ws/project_a',
    configName: 'default',
    scopeRelPaths: const ['lib', 'test/'],
    sourceConversationId: 'conv1',
    prompt: 'build it',
  );
}

ProjectConfigFolderPolicy _policy(String rel, {bool readOnly = false}) {
  return ProjectConfigFolderPolicy(
    configName: 'default',
    configFilePath: '/ws/project_a/.ai_shaper.json',
    projectRootPath: '/ws/project_a',
    ownerProjectRootPath: '/ws/project_a',
    folderRelPath: rel,
    folderAbsPath: '/ws/project_a/$rel',
    isReadOnly: readOnly,
    effectiveAllowedFileExtensions: const {'.dart'},
    effectiveAdditionalAiInstructions: '',
    additionalAiInstructionsSourcePath: '',
    allowedFileExtensionsSourcePath: '',
  );
}

ProjectConfigSnapshot _snapshot(
    {String configName = 'default', List<String> scopes = const ['lib', 'test']}) {
  return ProjectConfigSnapshot(
    configName: configName,
    configFilePath: '/ws/project_a/.ai_shaper.json',
    projectRootPath: '/ws/project_a',
    effectiveRootPath: '/ws/project_a',
    folderPolicies: scopes.map((s) => _policy(s)).toList(growable: false),
  );
}

void main() {
  group('WorkPlan.fromDraft', () {
    test('normalizes scopes, collects and dedupes manual tasks, seeds history', () {
      final plan = _plan();

      expect(plan.scopeRelPaths, ['lib', 'test']);
      expect(plan.sourceConversationId, 'conv1');
      expect(plan.status, WorkPlanStatus.planned);
      expect(plan.workPackages.length, 2);

      expect(plan.manualTasks.length, 2);
      expect(plan.manualTasks[0].text, 'run pub get');
      expect(plan.manualTasks[0].wpIndex, 1);
      expect(plan.manualTasks[1].text, 'add env');
      expect(plan.manualTasks[1].wpIndex, 2);

      expect(plan.history.length, 1);
      expect(plan.history.single.kind, 'craft');
      expect(plan.history.single.prompt, 'build it');
    });

    test('renumbers duplicate / non-positive indexes in list order', () {
      final plan = _plan(wps: const [
        WorkPackage(index: 0, title: 'zero'),
        WorkPackage(index: 0, title: 'zero again'),
      ]);
      expect(plan.workPackages.map((w) => w.index), [1, 2]);
      expect(plan.workPackages.map((w) => w.title), ['zero', 'zero again']);
    });

    test('keeps valid but unsorted indexes and sorts them', () {
      final plan = _plan(wps: const [
        WorkPackage(index: 3, title: 'three'),
        WorkPackage(index: 1, title: 'one'),
      ]);
      expect(plan.workPackages.map((w) => w.index), [1, 3]);
    });

    test('falls back to a generated name when the draft has none', () {
      final plan = WorkPlan.fromDraft(
        _draft(name: ''),
        projectRoot: '/ws/p',
        configName: 'default',
        scopeRelPaths: const ['lib'],
        prompt: 'x',
      );
      expect(plan.name, startsWith('Work plan '));
    });
  });

  group('JSON roundtrip', () {
    test('toJson -> fromJson preserves the artifact', () {
      final plan = _plan()
          .markWp(1,
              status: WorkPackageStatus.generated,
              resultJobId: 'job1',
              outputFile: 'workplan_x/wp_01_output.json')
          .updateAssumption('a1', status: AssumptionStatus.adjusted, userNote: 'but smaller');

      final json = jsonDecode(plan.toPrettyJson()) as Map<String, dynamic>;
      final back = WorkPlan.fromJson(json);

      expect(back.id, plan.id);
      expect(back.name, plan.name);
      expect(back.goal, plan.goal);
      expect(back.valueMoment, plan.valueMoment);
      expect(back.coreRisk, plan.coreRisk);
      expect(back.projectRoot, plan.projectRoot);
      expect(back.configName, plan.configName);
      expect(back.scopeRelPaths, plan.scopeRelPaths);
      expect(back.status, plan.status);

      expect(back.workPackages.length, 2);
      expect(back.workPackages[0].status, WorkPackageStatus.generated);
      expect(back.workPackages[0].resultJobId, 'job1');
      expect(back.workPackages[0].outputFile, 'workplan_x/wp_01_output.json');
      expect(back.workPackages[1].hubFiles, ['lib/main.dart']);

      expect(back.assumptions.single.status, AssumptionStatus.adjusted);
      expect(back.assumptions.single.userNote, 'but smaller');

      expect(back.manualTasks.length, plan.manualTasks.length);
      expect(back.history.length, plan.history.length);
    });

    test('fromJson sorts work packages by index and tolerates missing fields', () {
      final back = WorkPlan.fromJson({
        'id': 'p1',
        'name': 'n',
        'projectRoot': '/ws/p',
        'workPackages': [
          {'index': 2, 'title': 'two'},
          {'index': 1, 'title': 'one', 'status': 'applied'},
        ],
      });

      expect(back.workPackages.map((w) => w.index), [1, 2]);
      expect(back.workPackages.first.status, WorkPackageStatus.applied);
      expect(back.assumptions, isEmpty);
      expect(back.manualTasks, isEmpty);
      expect(back.status, WorkPlanStatus.planned);
    });

    test('toAiJson carries no tool bookkeeping', () {
      final ai = _plan().markWp(1, status: WorkPackageStatus.applied, resultJobId: 'j').toAiJson();
      expect(ai.containsKey('history'), isFalse);
      expect(ai.containsKey('id'), isFalse);
      final wp = (ai['workPackages'] as List).first as Map;
      expect(wp.containsKey('resultJobId'), isFalse);
      expect(wp['status'], 'applied');
    });
  });

  group('status transitions', () {
    test('markWp generated parks manual tasks and flips plan to executing', () {
      final plan = _plan().markWp(
        1,
        status: WorkPackageStatus.generated,
        resultJobId: 'job1',
        parkedManualTasks: const ['ssh: add secret', 'run pub get'],
        historyKind: 'wp_execute',
        historySummary: 'generated',
      );

      expect(plan.status, WorkPlanStatus.executing);
      expect(plan.generatedNotApplied?.index, 1);
      expect(plan.nextPendingWp?.index, 2);
      expect(plan.hasRunningWp, isFalse);

      final parked = plan.manualTasks.where((m) => m.text == 'ssh: add secret').single;
      expect(parked.wpIndex, 1);
      expect(plan.manualTasks.length, 3); // 'run pub get' deduped
      expect(plan.history.last.kind, 'wp_execute');
    });

    test('all applied/skipped => done', () {
      final plan = _plan()
          .markWp(1, status: WorkPackageStatus.applied, appliedAt: DateTime.now())
          .markWp(2, status: WorkPackageStatus.skipped);

      expect(plan.status, WorkPlanStatus.done);
      expect(plan.allWorkPackagesDone, isTrue);
      expect(plan.nextPendingWp, isNull);
      expect(plan.progressLabel, '2/2 WPs done');
    });

    test('confirmAllOpenAssumptions closes them and logs history', () {
      final plan = _plan(assumptions: const [
        PlanAssumption(id: 'a1', text: 'A1'),
        PlanAssumption(id: 'a2', text: 'A2', status: AssumptionStatus.adjusted, userNote: 'x'),
      ]).confirmAllOpenAssumptions();

      expect(plan.openAssumptionCount, 0);
      expect(plan.assumptions[0].status, AssumptionStatus.confirmed);
      expect(plan.assumptions[1].status, AssumptionStatus.adjusted);
      expect(plan.history.last.kind, 'assumptions');
    });

    test('setManualTaskDone toggles by position and ignores out-of-range', () {
      final plan = _plan().setManualTaskDone(0, true).setManualTaskDone(99, true);
      expect(plan.manualTasks[0].done, isTrue);
      expect(plan.manualTasks[1].done, isFalse);
      expect(plan.openManualTaskCount, 1);
    });
  });

  group('applyRevision', () {
    test('protects applied WPs, rewrites pending, appends new with fresh indexes', () {
      final plan = _plan()
          .markWp(1, status: WorkPackageStatus.applied, appliedAt: DateTime.now())
          .updateAssumption('a1', status: AssumptionStatus.confirmed);

      final draft = _draft(
        wps: const [
          WorkPackage(index: 1, title: 'WP one CHANGED'),
          WorkPackage(index: 2, title: 'WP two v2', manualTasks: ['deploy']),
          WorkPackage(index: 3, title: 'WP three', manualTasks: ['add env']),
          WorkPackage(index: 0, title: 'WP zero'),
        ],
        assumptions: const [
          PlanAssumption(id: 'a1', text: 'A1 reworded'),
          PlanAssumption(id: 'a2', text: 'A2'),
          PlanAssumption(id: 'a2', text: 'A2 duplicate id'),
        ],
        changeSummary: '- merged things',
      );

      final revised = plan.applyRevision(draft, prompt: 'yes except a2');

      expect(revised.workPackages.map((w) => w.index), [1, 2, 3, 4]);
      expect(revised.workPackages[0].title, 'WP one'); // protected: ours wins
      expect(revised.workPackages[0].status, WorkPackageStatus.applied);
      expect(revised.workPackages[1].title, 'WP two v2');
      expect(revised.workPackages[1].status, WorkPackageStatus.pending);
      expect(revised.workPackages[1].source, WorkPackageSource.plan); // existed before
      expect(revised.workPackages[2].title, 'WP three');
      expect(revised.workPackages[2].source, WorkPackageSource.revise);
      expect(revised.workPackages[3].title, 'WP zero');
      expect(revised.workPackages[3].index, 4);

      // Assumptions never regress to open; duplicate ids are made unique.
      expect(revised.assumptions.map((a) => a.id), ['a1', 'a2', 'a2_']);
      expect(revised.assumptions[0].status, AssumptionStatus.confirmed);
      expect(revised.assumptions[0].text, 'A1 reworded');
      expect(revised.assumptions[1].status, AssumptionStatus.open);

      // Manual tasks are unioned, never dropped.
      final texts = revised.manualTasks.map((m) => m.text).toList();
      expect(texts, containsAll(['run pub get', 'add env', 'deploy']));
      expect(texts.length, 3);

      expect(revised.history.last.kind, 'revise');
      expect(revised.history.last.summary, '- merged things');
      expect(revised.history.last.prompt, 'yes except a2');
      expect(revised.status, WorkPlanStatus.executing);
    });

    test('generated (not applied) WPs are protected too', () {
      final plan = _plan().markWp(2, status: WorkPackageStatus.generated, resultJobId: 'j');
      final revised = plan.applyRevision(
        _draft(wps: const [WorkPackage(index: 2, title: 'overwrite attempt')]),
        prompt: '',
      );

      expect(revised.wpByIndex(2)?.title, 'WP two');
      expect(revised.wpByIndex(2)?.status, WorkPackageStatus.generated);
      // pending WP1 was not re-sent by the draft => dropped
      expect(revised.wpByIndex(1), isNull);
    });

    test('empty draft fields keep the existing plan text', () {
      final plan = _plan();
      final draft = PlanDraft(
        name: '',
        goal: '',
        valueMoment: '',
        coreRisk: '',
        assumptions: plan.assumptions,
        workPackages: plan.workPackages,
      );
      final revised = plan.applyRevision(draft, prompt: '');
      expect(revised.name, plan.name);
      expect(revised.goal, plan.goal);
      expect(revised.valueMoment, plan.valueMoment);
      expect(revised.coreRisk, plan.coreRisk);
    });
  });

  group('appendFollowUps', () {
    test('appends pending review packages after the highest index', () {
      final plan = _plan();
      final revised = plan.appendFollowUps(
        const [
          WorkPackage(index: 1, title: 'fix A', manualTasks: ['verify env']),
          WorkPackage(index: 0, title: 'fix B'),
        ],
        prompt: 'focus',
        summary: 'Review not passed.',
      );

      expect(revised.workPackages.map((w) => w.index), [1, 2, 3, 4]);
      expect(revised.workPackages[2].title, 'fix A');
      expect(revised.workPackages[2].source, WorkPackageSource.review);
      expect(revised.workPackages[2].status, WorkPackageStatus.pending);
      expect(revised.workPackages[3].title, 'fix B');
      expect(revised.manualTasks.where((m) => m.text == 'verify env').single.wpIndex, 3);
      expect(revised.history.last.kind, 'followups');
      expect(revised.history.last.summary, contains('WP 3 fix A'));
    });

    test('no follow-ups => only a review history entry', () {
      final plan = _plan();
      final revised = plan.appendFollowUps(const [], prompt: 'f', summary: 'Review passed.');
      expect(revised.workPackages.length, 2);
      expect(revised.history.last.kind, 'review');
    });
  });

  group('configDriftHint', () {
    test('null when config and scopes match', () {
      expect(_plan().configDriftHint(_snapshot()), isNull);
    });

    test('reports config name change', () {
      final hint = _plan().configDriftHint(_snapshot(configName: 'fullstack'));
      expect(hint, contains('config "default"'));
      expect(hint, contains('fullstack'));
    });

    test('reports scope set change', () {
      final hint = _plan().configDriftHint(_snapshot(scopes: const ['lib']));
      expect(hint, contains('scopes'));
    });
  });

  group('stage value objects', () {
    test('PlanReviewOutput.passed accepts 1/true/"1" and rejects 0', () {
      expect(PlanReviewOutput.fromJson({'passed': 1}).passed, isTrue);
      expect(PlanReviewOutput.fromJson({'passed': true}).passed, isTrue);
      expect(PlanReviewOutput.fromJson({'passed': '1'}).passed, isTrue);
      expect(PlanReviewOutput.fromJson({'passed': 0}).passed, isFalse);
      expect(PlanReviewOutput.fromJson({}).passed, isFalse);
    });

    test('PlanReviewOutput drops follow-ups without title and marks source review', () {
      final out = PlanReviewOutput.fromJson({
        'verdict': 'ok',
        'passed': 1,
        'followUpWorkPackages': [
          {'title': 'real', 'details': 'x'},
          {'title': '', 'details': 'ghost'},
        ],
        'manualTasksToVerify': ['env set?'],
      });
      expect(out.followUpWorkPackages.length, 1);
      expect(out.followUpWorkPackages.single.source, WorkPackageSource.review);
      expect(out.manualTasksToVerify, ['env set?']);
    });

    test('WpExecutionOutput tolerates alternative keys and drops nameless files', () {
      final out = WpExecutionOutput.fromJson({
        'files': [
          {'fileName': 'lib/a.dart', 'code': 'a\nb'},
          {'path': 'lib/b.dart', 'content': 'c'},
          {'fileName': '', 'code': 'ghost'},
        ],
        'manualTasks': 'single string task',
        'summary': 'done',
      });

      expect(out.files.map((f) => f.fileName), ['lib/a.dart', 'lib/b.dart']);
      expect(out.files.first.lineCount, 2);
      expect(out.manualTasks, ['single string task']);
      expect(out.summary, 'done');
    });

    test('PlanDraft.fromJson forces pending status and applies source', () {
      final draft = PlanDraft.fromJson({
        'name': 'n',
        'workPackages': [
          {'index': 1, 'title': 't', 'status': 'applied'},
        ],
        'assumptions': [
          {'text': 'no id'},
        ],
      }, source: WorkPackageSource.revise);

      expect(draft.workPackages.single.status, WorkPackageStatus.pending);
      expect(draft.workPackages.single.source, WorkPackageSource.revise);
      expect(draft.assumptions.single.id, 'a1');
    });
  });
}

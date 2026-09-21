import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/v2/blockers/blocker_runner.dart';
import 'package:ai_project_shaper/v2/blockers/dependency_reconciler.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/micro_plan.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:ai_project_shaper/v2/routing/v2_config.dart';
import 'package:ai_project_shaper/v2/stages/v2_stages.dart';
import 'package:ai_project_shaper/v2/store/blocker_store.dart';
import 'package:flutter_test/flutter_test.dart';

ProjectConfigFolderPolicy _policy(String rel, String owner, String root, {bool readOnly = false}) {
  return ProjectConfigFolderPolicy(
    configName: 'ws',
    configFilePath: '$root/anchor/.ai_shaper.json',
    projectRootPath: '$root/anchor',
    ownerProjectRootPath: owner,
    folderRelPath: rel,
    folderAbsPath: '$root/$rel',
    isReadOnly: readOnly,
    effectiveAllowedFileExtensions: const {'.dart', '.ts', '.tsx'},
    effectiveAdditionalAiInstructions: '',
    additionalAiInstructionsSourcePath: '',
    allowedFileExtensionsSourcePath: '',
  );
}

/// Workspace mode: anchor `<root>/anchor`, projects api / web / other as siblings.
ProjectConfigSnapshot _workspaceSnapshot(String root) => ProjectConfigSnapshot(
      configName: 'ws',
      configFilePath: '$root/anchor/.ai_shaper.json',
      projectRootPath: '$root/anchor',
      effectiveRootPath: root,
      folderPolicies: [
        _policy('api/lib', '$root/api', root),
        _policy('web/src', '$root/web', root),
        _policy('other/src', '$root/other', root),
      ],
    );

/// Single-project mode: effective root == project root.
ProjectConfigSnapshot _singleSnapshot(String root) => ProjectConfigSnapshot(
      configName: 'default',
      configFilePath: '$root/api/.ai_shaper.json',
      projectRootPath: '$root/api',
      effectiveRootPath: '$root/api',
      folderPolicies: [
        ProjectConfigFolderPolicy(
          configName: 'default',
          configFilePath: '$root/api/.ai_shaper.json',
          projectRootPath: '$root/api',
          ownerProjectRootPath: '$root/api',
          folderRelPath: 'lib',
          folderAbsPath: '$root/api/lib',
          isReadOnly: false,
          effectiveAllowedFileExtensions: const {'.dart'},
          effectiveAdditionalAiInstructions: '',
          additionalAiInstructionsSourcePath: '',
          allowedFileExtensionsSourcePath: '',
        ),
      ],
    );

Workspace _workspace(String root) => Workspace.create(
      name: 'anchor',
      workspaceRoot: root,
      projects: const [
        WorkspaceProject(folder: 'api', kind: ProjectKind.dartShelfApi),
        WorkspaceProject(folder: 'web', kind: ProjectKind.viteReactTs),
        WorkspaceProject(folder: 'other', kind: ProjectKind.other),
      ],
    );

WpDependency _dep(String project, String package, {bool dev = false, String reason = ''}) => WpDependency(
      project: project,
      package: package,
      scope: dev ? DependencyScope.dev : DependencyScope.main,
      reason: reason,
    );

String _norm(String path) {
  var p = path.replaceAll('\\', '/').trim();
  while (p.endsWith('/') && p.length > 1) {
    p = p.substring(0, p.length - 1);
  }
  return p;
}

void main() {
  late Directory tmp;
  late String root;
  late ProjectConfigSnapshot snapshot;
  late Workspace ws;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('shaper_deps_');
    root = _norm(tmp.path);
    await Directory('$root/api/lib').create(recursive: true);
    await Directory('$root/web/src').create(recursive: true);
    await Directory('$root/other/src').create(recursive: true);
    await File('$root/api/pubspec.yaml').writeAsString('''
name: api
environment:
  sdk: ^3.5.0

dependencies:
  shelf: ^1.4.0
''');
    await File('$root/web/package.json').writeAsString('{"dependencies": {"react": "^19.0.0"}}\n');
    snapshot = _workspaceSnapshot(root);
    ws = _workspace(root);
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  group('DependencyReconciler.projectRootFor', () {
    test('workspace mode resolves the first path segment, empty → first writable owner', () {
      expect(snapshot.isWorkspaceMode, isTrue);
      expect(DependencyReconciler.projectRootFor('api', snapshot), '$root/api');
      expect(DependencyReconciler.projectRootFor('api/lib/x.dart', snapshot), '$root/api');
      expect(DependencyReconciler.projectRootFor('web', snapshot), '$root/web');
      expect(DependencyReconciler.projectRootFor('', snapshot), '$root/api');
    });

    test('single-project mode always yields the project root', () {
      final single = _singleSnapshot(root);
      expect(single.isWorkspaceMode, isFalse);
      expect(DependencyReconciler.projectRootFor('', single), '$root/api');
      expect(DependencyReconciler.projectRootFor('api', single), '$root/api');
      expect(DependencyReconciler.projectRootFor('whatever', single), '$root/api');
    });
  });

  group('DependencyReconciler.forDependencies', () {
    test('one task per project root, installed packages dropped, manual for unknown kind', () async {
      final tasks = await DependencyReconciler.forDependencies(
        deps: [
          _dep('api', 'postgres'),
          _dep('api', 'uuid'),
          _dep('api', 'test', dev: true),
          _dep('api', 'shelf'),
          _dep('web', 'react-router'),
          _dep('web', 'vitest', dev: true),
          _dep('web', 'react'),
          _dep('other', 'whatever'),
        ],
        origin: BlockerOrigin.plan,
        planId: 'p1',
        snapshot: snapshot,
        ws: ws,
        title: 'T',
      );

      expect(tasks.length, 3);
      expect(tasks.map((t) => t.projectRoot), ['$root/api', '$root/other', '$root/web']);

      final api = tasks[0];
      expect(api.kind, BlockerKind.command);
      expect(api.command, 'dart pub add postgres uuid dev:test');
      expect(api.cwd, '$root/api');
      expect(api.projectName, 'api');
      expect(api.origin, BlockerOrigin.plan);
      expect(api.planId, 'p1');
      expect(api.wpIndex, isNull);
      expect(api.title, 'T');
      expect(api.status, BlockerStatus.open);
      expect(api.reason, 'declared dependencies not in the manifest');

      final other = tasks[1];
      expect(other.kind, BlockerKind.manual);
      expect(other.command, '');
      expect(other.projectName, 'other');
      expect(other.title, contains('T'));
      expect(other.title, contains('other'));
      expect(other.title, contains('manual'));
      expect(other.reason, contains('whatever'));
      expect(other.reason, contains('other'));

      final web = tasks[2];
      expect(web.kind, BlockerKind.command);
      expect(web.command, 'npm install react-router && npm install -D vitest');
      expect(web.cwd, '$root/web');
      expect(web.projectName, 'web');
    });

    test('duplicate declaration (dev then main) yields one entry with scope main', () async {
      final tasks = await DependencyReconciler.forDependencies(
        deps: [_dep('api', 'uuid', dev: true), _dep('api', 'uuid')],
        origin: BlockerOrigin.plan,
        planId: 'p1',
        snapshot: snapshot,
        ws: ws,
        title: 'T',
      );
      expect(tasks.length, 1);
      expect(tasks.single.command, 'dart pub add uuid');

      final reverse = await DependencyReconciler.forDependencies(
        deps: [_dep('api', 'uuid'), _dep('api', 'uuid', dev: true)],
        origin: BlockerOrigin.plan,
        planId: 'p1',
        snapshot: snapshot,
        ws: ws,
        title: 'T',
      );
      expect(reverse.single.command, 'dart pub add uuid');
    });

    test('all installed → no tasks', () async {
      final tasks = await DependencyReconciler.forDependencies(
        deps: [_dep('api', 'shelf'), _dep('web', 'react')],
        origin: BlockerOrigin.plan,
        planId: 'p1',
        snapshot: snapshot,
        ws: ws,
        title: 'T',
      );
      expect(tasks, isEmpty);
    });

    test('kindFor prefers the workspace row, falls back to the manifest', () async {
      expect(await DependencyReconciler.kindFor('$root/api', ws), ProjectKind.dartShelfApi);
      expect(await DependencyReconciler.kindFor('$root/web', ws), ProjectKind.viteReactTs);
      expect(await DependencyReconciler.kindFor('$root/other', ws), ProjectKind.other);
      expect(await DependencyReconciler.kindFor('$root/api', null), ProjectKind.dartShelfApi);
      expect(await DependencyReconciler.kindFor('$root/web', null), ProjectKind.viteReactTs);
    });
  });

  group('DependencyReconciler.reconcilePlan / reconcileWp', () {
    test('plan level merges contract dependencies and tags the reasons per WP', () async {
      final micro = MicroPlan.fresh(workPlanId: 'p1', projectRoot: '$root/anchor').withContracts({
        1: WpContract(wpIndex: 1, dependencies: [_dep('api', 'postgres', reason: 'a')]),
        2: WpContract(wpIndex: 2, dependencies: [_dep('api', 'postgres', reason: 'b'), _dep('web', 'zod')]),
      });

      final tasks = await DependencyReconciler.reconcilePlan(micro, snapshot, ws);
      expect(tasks.length, 2);

      final api = tasks[0];
      expect(api.projectName, 'api');
      expect(api.command, 'dart pub add postgres');
      expect(api.reason, contains('needed by WP 1: a'));
      expect(api.reason, contains('needed by WP 2: b'));
      expect(api.title, DependencyReconciler.kPlanTitle);
      expect(api.origin, BlockerOrigin.plan);
      expect(api.planId, 'p1');
      expect(api.wpIndex, isNull);

      final web = tasks[1];
      expect(web.projectName, 'web');
      expect(web.command, 'npm install zod');
      expect(web.reason, contains('needed by WP 2'));
      expect(web.title, DependencyReconciler.kPlanTitle);
    });

    test('WP level: title, origin wp, wpIndex', () async {
      final tasks = await DependencyReconciler.reconcileWp(3, [_dep('api', 'uuid')], 'p1', snapshot, ws);
      expect(tasks.length, 1);
      final t = tasks.single;
      expect(t.title, 'Add packages for WP 3');
      expect(t.title, DependencyReconciler.wpTitle(3));
      expect(t.origin, BlockerOrigin.wp);
      expect(t.wpIndex, 3);
      expect(t.planId, 'p1');
      expect(t.command, 'dart pub add uuid');
      expect(t.reason, 'needed by WP 3');
    });
  });

  group('DependencyReconciler command parsing', () {
    test('packagesInCommand and stripVersion', () {
      expect(
        DependencyReconciler.packagesInCommand(
            'dart pub add postgres:^3.0 uuid dev:test && npm install -D vitest@1 @scope/pkg@2'),
        ['postgres', 'uuid', 'test', 'vitest', '@scope/pkg'],
      );
      expect(DependencyReconciler.packagesInCommand('npm i zod'), ['zod']);
      expect(DependencyReconciler.packagesInCommand('echo hi'), isEmpty);
      expect(DependencyReconciler.packagesInCommand(''), isEmpty);

      expect(DependencyReconciler.stripVersion('@scope/pkg@1'), '@scope/pkg');
      expect(DependencyReconciler.stripVersion('postgres:^3.0'), 'postgres');
      expect(DependencyReconciler.stripVersion('react@18'), 'react');
      expect(DependencyReconciler.stripVersion('  uuid '), 'uuid');
    });
  });

  group('DependencyReconciler.recheckDone', () {
    test('reopens done command tasks whose packages are still missing', () async {
      final anchor = '$root/shaper_blk_${DateTime.now().microsecondsSinceEpoch}';
      addTearDown(() async {
        final meta = Directory(MetaStore.metaRootFor(anchor));
        if (await meta.exists()) await meta.delete(recursive: true);
      });

      final shelf = BlockerTask.create(
        origin: BlockerOrigin.plan,
        kind: BlockerKind.command,
        title: DependencyReconciler.kPlanTitle,
        planId: 'p1',
        projectName: 'api',
        projectRoot: '$root/api',
        cwd: '$root/api',
        command: 'dart pub add shelf',
      ).markDone(0, 'ok');
      final postgres = BlockerTask.create(
        origin: BlockerOrigin.plan,
        kind: BlockerKind.command,
        title: DependencyReconciler.kPlanTitle,
        planId: 'p1',
        projectName: 'api',
        projectRoot: '$root/api',
        cwd: '$root/api',
        command: 'dart pub add postgres',
      ).markDone(0, 'ok');

      final stored = await BlockerStore.instance.add(anchor, [shelf, postgres]);
      expect(stored.length, 2);
      expect(stored.every((t) => t.status == BlockerStatus.done), isTrue);

      final reopened = await DependencyReconciler.recheckDone(anchor, snapshot);
      expect(reopened.length, 1);
      expect(reopened.single.id, postgres.id);
      expect(reopened.single.command, 'dart pub add postgres');
      expect(reopened.single.status, BlockerStatus.open);
      expect(reopened.single.isOpen, isTrue);
      expect(reopened.single.note, contains('postgres'));
      expect(reopened.single.note, contains('still missing'));

      final reloaded = await BlockerStore.instance.load(anchor);
      expect(reloaded.length, 2);
      expect(reloaded.firstWhere((t) => t.id == shelf.id).status, BlockerStatus.done);
      expect(reloaded.firstWhere((t) => t.id == postgres.id).status, BlockerStatus.open);

      final again = await DependencyReconciler.recheckDone(anchor, snapshot);
      expect(again, isEmpty);
    });
  });

  group('stage parsers: dependency fields', () {
    test('MicroPlanCraftPart.parse reads dependencies in map and string form', () {
      final draft = MicroPlanCraftPart.parse({
        'workPackages': [
          {
            'title': 'A',
            'dependencies': [
              {'project': 'api', 'package': 'postgres', 'scope': 'main', 'reason': 'r'},
              'uuid',
            ],
          },
        ],
      });
      final c = draft.contracts[1]!;
      expect(c.dependencies.length, 2);
      expect(c.dependencies[0].project, 'api');
      expect(c.dependencies[0].package, 'postgres');
      expect(c.dependencies[0].scope, DependencyScope.main);
      expect(c.dependencies[0].reason, 'r');
      expect(c.dependencies[1].project, '');
      expect(c.dependencies[1].package, 'uuid');
      expect(c.dependencies[1].scope, DependencyScope.main);
      expect(draft.allDependencies.map((d) => d.package), ['postgres', 'uuid']);
    });

    test('MicroWpExecutePart.parse reads newDependencies', () {
      final out = MicroWpExecutePart.parse({
        'files': <dynamic>[],
        'summary': 's',
        'newDependencies': [
          {'project': 'web', 'package': 'zod', 'scope': 'dev'},
        ],
      });
      expect(out.newDependencies.single.isDev, isTrue);
      expect(out.newDependencies.single.project, 'web');
      expect(out.newDependencies.single.package, 'zod');
      expect(out.hasNewDependencies, isTrue);
      expect(out.toJson()['newDependencies'], isA<List>());

      final empty = MicroWpExecutePart.parse({});
      expect(empty.newDependencies, isEmpty);
      expect(empty.hasNewDependencies, isFalse);
    });
  });

  group('BlockerRunner seeds', () {
    test('writes seed files under the cwd, replaces on the second run', () async {
      final cwd = Directory('$root/seedcwd');
      await cwd.create(recursive: true);
      final task = BlockerTask.create(
        origin: BlockerOrigin.bootstrap,
        kind: BlockerKind.seed,
        title: 'Seeds',
        cwd: cwd.path,
        seedFiles: const {'a/b.txt': 'x', 'c.txt': 'y'},
      );

      final first = await BlockerRunner.run(task, config: const V2Config());
      expect(first.status, BlockerStatus.done);
      expect(first.exitCode, 0);
      expect(await File('${cwd.path}/a/b.txt').readAsString(), 'x');
      expect(await File('${cwd.path}/c.txt').readAsString(), 'y');
      expect(first.log, contains('wrote a/b.txt'));
      expect(first.log, contains('wrote c.txt'));

      final second = await BlockerRunner.run(first, config: const V2Config());
      expect(second.status, BlockerStatus.done);
      expect(second.log, contains('replaced'));
    });

    test('refuses unsafe seed paths and writes nothing', () async {
      final cwd = Directory('$root/seedcwd2');
      await cwd.create(recursive: true);
      final task = BlockerTask.create(
        origin: BlockerOrigin.bootstrap,
        kind: BlockerKind.seed,
        title: 'Bad seeds',
        cwd: cwd.path,
        seedFiles: const {'../x': 'z', 'ok.txt': 'fine'},
      );

      final result = await BlockerRunner.run(task, config: const V2Config());
      expect(result.status, BlockerStatus.failed);
      expect(result.log, contains('refused'));
      expect(await File('$root/x').exists(), isFalse);
      expect(await File('${cwd.path}/ok.txt').exists(), isFalse);

      expect(BlockerRunner.seedPathProblem('/abs'), isNotNull);
      expect(BlockerRunner.seedPathProblem('../x'), isNotNull);
      expect(BlockerRunner.seedPathProblem('~/x'), isNotNull);
      expect(BlockerRunner.seedPathProblem(''), isNotNull);
      expect(BlockerRunner.seedPathProblem('ok/x'), isNull);
    });

    test('manual tasks are never run', () async {
      final manual = BlockerTask.create(origin: BlockerOrigin.manual, kind: BlockerKind.manual, title: 'DNS');
      await expectLater(BlockerRunner.run(manual, config: const V2Config()), throwsA(isA<StateError>()));
    });
  });

  group('BlockerRunner commands', () {
    BlockerTask cmd(String command, {String cwd = '.'}) => BlockerTask.create(
          origin: BlockerOrigin.manual,
          kind: BlockerKind.command,
          title: command,
          cwd: cwd,
          command: command,
        );

    test('echo ok → done, exit 0, log and onLog carry the output', () async {
      final chunks = <String>[];
      final r = await BlockerRunner.run(cmd('echo ok'), config: const V2Config(), onLog: chunks.add);
      expect(r.status, BlockerStatus.done);
      expect(r.exitCode, 0);
      expect(r.log, contains('ok'));
      expect(chunks, isNotEmpty);
      expect(chunks.join(), contains('ok'));
    });

    test('exit 2 → failed with exit code 2', () async {
      final r = await BlockerRunner.run(cmd('exit 2'), config: const V2Config());
      expect(r.status, BlockerStatus.failed);
      expect(r.exitCode, 2);
    });

    test('missing cwd → failed, exit -1, never throws', () async {
      final r = await BlockerRunner.run(cmd('echo x', cwd: '/definitely/not/here'), config: const V2Config());
      expect(r.status, BlockerStatus.failed);
      expect(r.exitCode, -1);
      expect(r.log, contains('cwd does not exist'));
    });

    test('timeout → failed with a timed-out note', () async {
      final r = await BlockerRunner.run(cmd('sleep 3'), config: const V2Config(blockerTimeoutSeconds: 1));
      expect(r.status, BlockerStatus.failed);
      expect(r.exitCode, -1);
      expect(r.log, contains('timed out'));
    });

    test('empty command → failed', () async {
      final r = await BlockerRunner.run(cmd('   '), config: const V2Config());
      expect(r.status, BlockerStatus.failed);
      expect(r.log, contains('empty command'));
    });
  });

  group('V2Config blocker fields', () {
    test('round trip keeps autoRunSafeBlockers, shellPathPrepend, blockerTimeoutSeconds', () {
      const cfg = V2Config(
        autoRunSafeBlockers: true,
        shellPathPrepend: ['/opt/x', '\$HOME/bin'],
        blockerTimeoutSeconds: 42,
      );
      final json = Map<String, dynamic>.from(jsonDecode(jsonEncode(cfg.toJson())) as Map);
      final back = V2Config.fromJson(json);
      expect(back.autoRunSafeBlockers, isTrue);
      expect(back.shellPathPrepend, ['/opt/x', '\$HOME/bin']);
      expect(back.blockerTimeoutSeconds, 42);
      expect(back.blockerTimeout, const Duration(seconds: 42));
    });

    test('defaults', () {
      final cfg = V2Config.fromJson({});
      expect(cfg.autoRunSafeBlockers, isFalse);
      expect(cfg.shellPathPrepend, V2Config.kDefaultShellPathPrepend);
      expect(cfg.blockerTimeoutSeconds, 900);
      expect(cfg.blockerTimeout, const Duration(seconds: 900));
      expect(V2Config.kDefaultShellPathPrepend, contains('/opt/homebrew/bin'));
      expect(const V2Config().copyWith(autoRunSafeBlockers: true).autoRunSafeBlockers, isTrue);
    });

    test('blockerEnvironment sets CI and npm_config_yes, keeps a PATH', () {
      final env = const V2Config().blockerEnvironment();
      expect(env['CI'], 'true');
      expect(env['npm_config_yes'], 'true');
      final pathKey = env.keys.firstWhere((k) => k.toUpperCase() == 'PATH');
      expect(env[pathKey], isNotEmpty);

      final sys = _norm(Directory.systemTemp.path);
      final withPrepend = V2Config(shellPathPrepend: [sys]).blockerEnvironment();
      expect(withPrepend[pathKey], startsWith(sys));
    });

    test('expandedShellPathPrepend drops missing dirs, keeps existing ones, expands \$HOME', () {
      final sys = _norm(Directory.systemTemp.path);
      final cfg = V2Config(shellPathPrepend: ['/definitely/not/here/xyz', sys, '$sys/']);
      expect(cfg.expandedShellPathPrepend(), [sys]);

      final home = _norm(Platform.environment['HOME'] ?? '');
      if (home.isNotEmpty) {
        final expanded = const V2Config(shellPathPrepend: ['\$HOME']).expandedShellPathPrepend();
        expect(expanded, [home]);
      }
      expect(const V2Config(shellPathPrepend: <String>[]).expandedShellPathPrepend(), isEmpty);
    });
  });
}

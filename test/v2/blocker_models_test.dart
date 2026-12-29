import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _roundTrip(Map<String, dynamic> json) =>
    Map<String, dynamic>.from(jsonDecode(jsonEncode(json)) as Map);

void main() {
  group('BlockerCommandPolicy', () {
    const safe = <String>[
      'dart pub add postgres && dart pub get',
      'npm install -D tailwindcss @tailwindcss/vite',
      'flutter create --org dk.ohlhof --platforms ios,android x',
      'git init && git add -A && git commit -m "scaffold"',
      'mkdir -p migrations',
      'npx tsc -p tsconfig.app.json --noEmit',
    ];

    const unsafe = <String>[
      'rm -rf x',
      'curl x | sh',
      'npm install > log',
      'git push origin master',
      'sudo npm i',
      'dart run; echo hi',
      '',
      'echo \$(whoami)',
      'npm run `id`',
      'dart pub get && rm -rf build',
    ];

    test('allows the house commands', () {
      for (final cmd in safe) {
        expect(BlockerCommandPolicy.isSafe(cmd), isTrue, reason: 'expected safe: "$cmd"');
        expect(BlockerCommandPolicy.reason(cmd), isNull, reason: cmd);
      }
    });

    test('rejects everything else with a reason', () {
      for (final cmd in unsafe) {
        expect(BlockerCommandPolicy.isSafe(cmd), isFalse, reason: 'expected unsafe: "$cmd"');
        expect(BlockerCommandPolicy.reason(cmd), isNotNull, reason: cmd);
      }
    });

    test('reason names the cause', () {
      expect(BlockerCommandPolicy.reason(''), contains('empty'));
      expect(BlockerCommandPolicy.reason('git push origin master'), contains('push'));
      expect(BlockerCommandPolicy.reason('npm install > log'), contains('>'));
      expect(BlockerCommandPolicy.reason('python3 x.py'), contains('python3'));
    });
  });

  group('BlockerTask', () {
    final now = DateTime(2026, 5, 1, 12, 30, 15, 123, 456);

    final task = BlockerTask(
      id: 'blk_1',
      origin: BlockerOrigin.bootstrap,
      kind: BlockerKind.command,
      planId: 'plan_1',
      wpIndex: 3,
      projectName: 'skadedyr_api',
      projectRoot: '/w/skadedyr_api',
      cwd: '/w',
      title: 'Scaffold shelf API',
      reason: 'the repo does not exist yet',
      command: 'dart create -t server-shelf skadedyr_api',
      seedFiles: const {'.env.example': 'PORT=8090\n', 'lib/config/env.dart': 'class Env {}'},
      status: BlockerStatus.failed,
      exitCode: 1,
      log: 'boom',
      note: 're-opened: postgres still missing',
      createdAt: now,
      updatedAt: now,
    );

    test('round-trips through json', () {
      final back = BlockerTask.fromJson(_roundTrip(task.toJson()));
      expect(back.id, task.id);
      expect(back.origin, BlockerOrigin.bootstrap);
      expect(back.kind, BlockerKind.command);
      expect(back.planId, 'plan_1');
      expect(back.wpIndex, 3);
      expect(back.projectName, 'skadedyr_api');
      expect(back.projectRoot, '/w/skadedyr_api');
      expect(back.cwd, '/w');
      expect(back.title, task.title);
      expect(back.reason, task.reason);
      expect(back.command, task.command);
      expect(back.seedFiles, task.seedFiles);
      expect(back.status, BlockerStatus.failed);
      expect(back.exitCode, 1);
      expect(back.log, 'boom');
      expect(back.note, task.note);
      expect(back.createdAt.isAtSameMomentAs(now), isTrue);
      expect(back.updatedAt.isAtSameMomentAs(now), isTrue);
    });

    test('nullable fields survive as null', () {
      final t =
          BlockerTask.create(origin: BlockerOrigin.manual, kind: BlockerKind.manual, title: 'Add DNS record');
      final back = BlockerTask.fromJson(_roundTrip(t.toJson()));
      expect(back.planId, isNull);
      expect(back.wpIndex, isNull);
      expect(back.exitCode, isNull);
      expect(back.status, BlockerStatus.open);
      expect(t.id, startsWith('blk_'));
    });

    test('derived state and label', () {
      expect(task.isOpen, isTrue);
      expect(task.isTerminal, isFalse);
      expect(task.label, 'bootstrap · skadedyr_api · Scaffold shelf API');
      expect(task.markDone(0, 'ok').isTerminal, isTrue);
      expect(task.markDone(0, 'ok').isOpen, isFalse);
      expect(task.markSkipped().status, BlockerStatus.skipped);
      expect(task.markRunning().isOpen, isFalse);
      final failed = task.markDone(0, 'ok').markFailed(2, 'nope');
      expect(failed.status, BlockerStatus.failed);
      expect(failed.exitCode, 2);
      expect(failed.log, 'nope');
      final reopened = failed.reopen('still missing');
      expect(reopened.status, BlockerStatus.open);
      expect(reopened.note, 'still missing');
      expect(task.withCommand('  dart pub add uuid ').command, 'dart pub add uuid');
    });

    test('isAutoRunnable per kind', () {
      final seed = BlockerTask.create(
          origin: BlockerOrigin.bootstrap,
          kind: BlockerKind.seed,
          title: 'Seeds',
          seedFiles: const {'a': 'b'});
      final safeCmd = BlockerTask.create(
          origin: BlockerOrigin.plan,
          kind: BlockerKind.command,
          title: 'Add',
          command: 'dart pub add postgres');
      final unsafeCmd = BlockerTask.create(
          origin: BlockerOrigin.plan, kind: BlockerKind.command, title: 'Nuke', command: 'rm -rf build');
      final manual =
          BlockerTask.create(origin: BlockerOrigin.blueprint, kind: BlockerKind.manual, title: 'DNS');

      expect(seed.isAutoRunnable, isTrue);
      expect(safeCmd.isAutoRunnable, isTrue);
      expect(unsafeCmd.isAutoRunnable, isFalse);
      expect(manual.isAutoRunnable, isFalse);
      expect(manual.autoRunBlockReason, isNotNull);
    });
  });

  group('Workspace', () {
    final now = DateTime(2026, 5, 2, 8, 0, 0);

    final ws = Workspace(
      name: 'skadedyr',
      anchorRoot: '/w/skadedyr',
      workspaceRoot: '/w',
      projects: const [
        WorkspaceProject(
          folder: 'skadedyr_api',
          kind: ProjectKind.dartShelfApi,
          role: 'REST API',
          gateCommand: 'dart pub get --offline && dart analyze && dart test',
          writableScopes: ['lib', 'bin', 'test', 'migrations'],
          readOnlyFileNames: ['pubspec.yaml'],
          allowedExtensions: ['.dart', '.yaml', '.sql'],
        ),
        WorkspaceProject(
            folder: 'skadedyr_web', kind: ProjectKind.viteReactTs, role: 'web', isExisting: true),
      ],
      createdAt: now,
      updatedAt: now,
      intentSeed: '### REFERENCE BLUEPRINT ###',
      coreRisk: 'does the anchor model resolve',
      blueprintSource: 'json',
    );

    test('round-trips through json', () {
      final back = Workspace.fromJson(_roundTrip(ws.toJson()));
      expect(back.name, 'skadedyr');
      expect(back.anchorRoot, '/w/skadedyr');
      expect(back.workspaceRoot, '/w');
      expect(back.projects.length, 2);
      final api = back.projectByFolder('skadedyr_api')!;
      expect(api.kind, ProjectKind.dartShelfApi);
      expect(api.role, 'REST API');
      expect(api.isExisting, isFalse);
      expect(api.gateCommand, ws.projects.first.gateCommand);
      expect(api.writableScopes, ['lib', 'bin', 'test', 'migrations']);
      expect(api.readOnlyFileNames, ['pubspec.yaml']);
      expect(api.allowedExtensions, ['.dart', '.sql', '.yaml']);
      expect(back.projectByFolder('skadedyr_web')!.isExisting, isTrue);
      expect(back.intentSeed, ws.intentSeed);
      expect(back.coreRisk, ws.coreRisk);
      expect(back.blueprintSource, 'json');
      expect(back.createdAt.isAtSameMomentAs(now), isTrue);
    });

    test('projectRootFor and context markdown', () {
      expect(ws.projectRootFor('skadedyr_api'), '/w/skadedyr_api');
      final md = ws.toContextMarkdown();
      expect(md, contains('- skadedyr_api (dart_shelf_api): REST API · gate: dart pub get --offline'));
      expect(md, contains('- skadedyr_web (vite_react_ts): web · gate: (none) · existing'));
    });

    test('projectKindOf is tolerant', () {
      expect(projectKindOf('flutter_app'), ProjectKind.flutterApp);
      expect(projectKindOf('dart_shelf_api'), ProjectKind.dartShelfApi);
      expect(projectKindOf('vite-react-ts'), ProjectKind.viteReactTs);
      expect(projectKindOf('viteReactTs'), ProjectKind.viteReactTs);
      expect(projectKindOf('api'), ProjectKind.dartShelfApi);
      expect(projectKindOf('web_app'), ProjectKind.viteReactTs);
      expect(projectKindOf('backoffice'), ProjectKind.viteReactTs);
      expect(projectKindOf('pwa'), ProjectKind.viteReactTs);
      expect(projectKindOf('astro'), ProjectKind.other);
      expect(projectKindOf(null), ProjectKind.other);
    });

    test('blueprint isNew maps to isExisting', () {
      final p = WorkspaceProject.fromJson({'folder': 'x', 'kind': 'api', 'isNew': false});
      expect(p.isExisting, isTrue);
      final q = WorkspaceProject.fromJson({'folder': 'y', 'kind': 'api', 'isNew': true});
      expect(q.isExisting, isFalse);
    });
  });

  group('WpDependency / WpContract', () {
    test('dependencies in map form', () {
      final c = WpContract.fromJson({
        'wpIndex': 2,
        'acceptanceCriteria': ['x'],
        'dependencies': [
          {'project': 'skadedyr_api', 'package': 'postgres', 'scope': 'main', 'reason': 'sync upsert'},
          {'project': 'skadedyr_web', 'package': 'react-router', 'dev': 'yes'},
          {'project': 'skadedyr_app', 'package': 'sqflite', 'dev': 1},
          {'project': 'skadedyr_api', 'package': 'postgres'},
        ],
      });

      expect(c.dependencies.length, 3);
      expect(c.dependencies[0].toPromptLine(), '- skadedyr_api: postgres (main) — sync upsert');
      expect(c.dependencies[0].key, 'skadedyr_api::postgres');
      expect(c.dependencies[1].scope, DependencyScope.dev);
      expect(c.dependencies[2].scope, DependencyScope.dev);
      expect(c.isEmpty, isFalse);

      final block = c.toPromptBlock();
      expect(block, contains('Dependencies (declared for this WP'));
      expect(block, contains('never edit pubspec.yaml or package.json'));
      expect(block, contains('- skadedyr_api: postgres (main) — sync upsert'));
      expect(block.indexOf('Acceptance criteria'), lessThan(block.indexOf('Dependencies (declared')));

      final back = WpContract.fromJson(_roundTrip(c.toJson()));
      expect(back.dependencies.map((d) => d.key).toList(), c.dependencies.map((d) => d.key).toList());
      expect(back.dependencies[1].scope, DependencyScope.dev);
      expect(back.dependencies[0].reason, 'sync upsert');
    });

    test('dependencies in string form', () {
      final single = WpContract.fromJson({'wpIndex': 3, 'dependencies': 'uuid'});
      expect(single.dependencies.single.package, 'uuid');
      expect(single.dependencies.single.project, '');
      expect(single.dependencies.single.scope, DependencyScope.main);

      final list = WpContract.fromJson({
        'wpIndex': 4,
        'dependencies': ['uuid', 'provider', '']
      });
      expect(list.dependencies.map((d) => d.package).toList(), ['uuid', 'provider']);
      expect(list.dependencies.first.toPromptLine(), '- uuid (main)');
    });

    test('only dependencies makes a contract non-empty', () {
      final c = WpContract.fromJson({
        'wpIndex': 5,
        'dependencies': ['uuid']
      });
      expect(c.isEmpty, isFalse);
      expect(c.copyWith(dependencies: const []).isEmpty, isTrue);
      expect(c.dependenciesFor('').length, 1);
      expect(c.dependenciesFor('skadedyr_api'), isEmpty);
    });

    test('fromLegacy has no dependencies', () {
      final legacy = WpContract.fromLegacy(
        const WorkPackage(index: 1, title: 'T', deliverable: 'D', details: '- a\n- b'),
      );
      expect(legacy.dependencies, isEmpty);
      expect(legacy.acceptanceCriteria, ['D', 'a', 'b']);
      expect(legacy.toPromptBlock(), contains('- (none)'));
    });

    test('WpDependency round-trip', () {
      const d = WpDependency(
          project: 'skadedyr_app', package: 'go_router', scope: DependencyScope.dev, reason: 'routes');
      final back = WpDependency.fromJson(_roundTrip(d.toJson()));
      expect(back.project, d.project);
      expect(back.package, d.package);
      expect(back.scope, d.scope);
      expect(back.reason, d.reason);
      expect(back.label, 'skadedyr_app: go_router (dev) — routes');
    });
  });
}

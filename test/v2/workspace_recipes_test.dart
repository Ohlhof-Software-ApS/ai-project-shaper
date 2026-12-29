import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';
import 'package:ai_project_shaper/v2/workspace/manifest_reader.dart';
import 'package:ai_project_shaper/v2/workspace/project_recipes.dart';
import 'package:ai_project_shaper/v2/workspace/recipe_seeds.dart';
import 'package:ai_project_shaper/v2/workspace/shaper_config_writer.dart';
import 'package:ai_project_shaper/v2/workspace/workspace_bootstrapper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ProjectRecipe', () {
    test('dart shelf api: commands, seeds, task order and cwd', () {
      final r = ProjectRecipe.forKind(ProjectKind.dartShelfApi, 'skadedyr_api');

      expect(r.scaffold!.command, 'dart create -t server-shelf skadedyr_api');
      expect(r.scaffold!.cwdIsWorkspaceRoot, isTrue);
      expect(r.postInstall.map((s) => s.command), ['dart pub add dotenv postgres']);
      expect(
        r.seeds!.seedFiles.keys,
        containsAll([
          '.env.example',
          'docker-compose.dev.yml',
          'Dockerfile',
          'migrations/001_init.sql',
          '.gitignore'
        ]),
      );
      expect(r.seeds!.seedFiles['.env.example'], contains('DB_NAME=skadedyr_api'));
      expect(r.seeds!.seedFiles['docker-compose.dev.yml'], contains('container_name: skadedyr_api_db'));
      expect(r.gitInit.command, 'git init && git add -A && git commit -m "scaffold: dart shelf api"');
      expect(r.gateCommand, 'dart pub get --offline && dart analyze && dart test');
      expect(r.verify!.command, r.gateCommand);
      expect(r.writableScopes, ['lib', 'bin', 'test', 'migrations']);
      expect(r.readOnlyFileNames, ['pubspec.yaml', 'Dockerfile', 'docker-compose.dev.yml', '.env.example']);
      expect(r.allowedExtensions, ['.dart', '.sql']);

      final tasks = ProjectRecipe.toBlockerTasks(
        r,
        workspaceRoot: '/ws/',
        projectName: 'skadedyr_api',
        isExisting: false,
      );
      expect(tasks.map((t) => t.kind), [
        BlockerKind.command,
        BlockerKind.command,
        BlockerKind.seed,
        BlockerKind.command,
        BlockerKind.command,
      ]);
      expect(tasks.map((t) => t.title), [
        ProjectRecipe.kTitleScaffold,
        ProjectRecipe.kTitleHouseDependencies,
        ProjectRecipe.kTitleSeeds,
        ProjectRecipe.kTitleGitInit,
        ProjectRecipe.kTitleVerify,
      ]);
      expect(tasks.first.cwd, '/ws');
      expect(tasks.skip(1).every((t) => t.cwd == '/ws/skadedyr_api'), isTrue);
      expect(tasks.every((t) => t.origin == BlockerOrigin.bootstrap), isTrue);
      expect(
          tasks.every((t) => t.projectName == 'skadedyr_api' && t.projectRoot == '/ws/skadedyr_api'), isTrue);
      expect(tasks.every((t) => t.status == BlockerStatus.open), isTrue);
      expect(tasks[2].seedFiles.keys, contains('lib/.gitkeep'));
    });

    test('flutter app: scaffold, env seed, git, verify', () {
      final r = ProjectRecipe.forKind(ProjectKind.flutterApp, 'skadedyr_app');
      expect(r.scaffold!.command, 'flutter create --org dk.ohlhof --platforms ios,android skadedyr_app');
      expect(r.postInstall, isEmpty);
      expect(r.seeds!.seedFiles.keys, ['lib/config/env.dart']);
      expect(r.seeds!.seedFiles['lib/config/env.dart'], contains("String.fromEnvironment('API_BASE'"));
      expect(r.gitInit.command, 'git init && git add -A && git commit -m "scaffold: flutter app"');
      expect(r.gateCommand, 'flutter pub get --offline && flutter analyze && flutter test');
      expect(r.writableScopes, ['lib', 'test']);

      final tasks = ProjectRecipe.toBlockerTasks(r,
          workspaceRoot: '/ws', projectName: 'skadedyr_app', isExisting: false);
      expect(tasks.map((t) => t.kind),
          [BlockerKind.command, BlockerKind.seed, BlockerKind.command, BlockerKind.command]);
    });

    test('vite react ts: seeds come after the post-install commands', () {
      final r = ProjectRecipe.forKind(ProjectKind.viteReactTs, 'skadedyr_web');
      expect(r.scaffold!.command, 'npm create vite@latest skadedyr_web -- --template react-ts');
      expect(r.postInstall.map((s) => s.command),
          ['npm install', 'npm install -D tailwindcss @tailwindcss/vite']);
      expect(r.seeds!.seedFiles.keys, containsAll(['vite.config.ts', 'src/index.css', 'src/api/client.ts']));
      expect(r.seeds!.seedFiles['vite.config.ts'], contains('port: 5174'));
      expect(r.seeds!.seedFiles['vite.config.ts'], contains("target: 'http://localhost:8090'"));
      expect(r.gateCommand, 'npm ls --depth=0 && npx tsc -p tsconfig.app.json --noEmit && npm run build');
      expect(r.readOnlyFileNames, contains('vite.config.ts'));

      final tasks = ProjectRecipe.toBlockerTasks(r,
          workspaceRoot: '/ws', projectName: 'skadedyr_web', isExisting: false);
      expect(tasks.map((t) => t.kind), [
        BlockerKind.command,
        BlockerKind.command,
        BlockerKind.command,
        BlockerKind.seed,
        BlockerKind.command,
        BlockerKind.command,
      ]);
      expect(tasks[1].command, 'npm install');
      expect(tasks[2].command, 'npm install -D tailwindcss @tailwindcss/vite');
      expect(tasks[3].title, ProjectRecipe.kTitleSeeds);
      expect(tasks.last.command, r.gateCommand);
    });

    test('other: folder scaffold + git init, no gate, no verify', () {
      final r = ProjectRecipe.forKind(ProjectKind.other, 'tools');
      expect(r.gateCommand, '');
      expect(r.verify, isNull);
      expect(r.seeds, isNull);
      expect(r.postInstall, isEmpty);

      final tasks =
          ProjectRecipe.toBlockerTasks(r, workspaceRoot: '/ws', projectName: 'tools', isExisting: false);
      expect(tasks.length, 2);
      expect(tasks.first.command, 'mkdir -p tools/src');
      expect(tasks.last.title, ProjectRecipe.kTitleGitInit);
      expect(tasks.last.isAutoRunnable, isTrue);
    });

    test('existing project gets the verify task only', () {
      final r = ProjectRecipe.forKind(ProjectKind.dartShelfApi, 'skadedyr_api');
      final tasks = ProjectRecipe.toBlockerTasks(r,
          workspaceRoot: '/ws', projectName: 'skadedyr_api', isExisting: true);
      expect(tasks.length, 1);
      expect(tasks.single.title, ProjectRecipe.kTitleVerify);
      expect(tasks.single.command, r.gateCommand);
      expect(tasks.single.cwd, '/ws/skadedyr_api');

      final other = ProjectRecipe.forKind(ProjectKind.other, 'tools');
      expect(
          ProjectRecipe.toBlockerTasks(other, workspaceRoot: '/ws', projectName: 'tools', isExisting: true),
          isEmpty);
    });

    test('command overrides replace commands by project/title; gate override flows into verify', () {
      final r = ProjectRecipe.forKind(ProjectKind.dartShelfApi, 'skadedyr_api', gateCommand: 'dart analyze');
      expect(r.gateCommand, 'dart analyze');
      expect(r.verify!.command, 'dart analyze');

      final tasks = ProjectRecipe.toBlockerTasks(
        r,
        workspaceRoot: '/ws',
        projectName: 'skadedyr_api',
        isExisting: false,
        commandOverrides: {
          ProjectRecipe.overrideKey('skadedyr_api', ProjectRecipe.kTitleScaffold):
              'dart create -t server-shelf --force skadedyr_api',
          ProjectRecipe.overrideKey('other_project', ProjectRecipe.kTitleGitInit): 'git status',
        },
      );
      expect(tasks.first.command, 'dart create -t server-shelf --force skadedyr_api');
      expect(tasks[3].command, r.gitInit.command);
      expect(tasks[2].command, '');
      expect(tasks[2].seedFiles, isNotEmpty);
    });
  });

  group('ShaperConfigWriter (core-risk check)', () {
    test('anchor config for api+app+web parses via ProjectConfig.fromJson', () {
      final ws = Workspace.create(
        name: 'skadedyr',
        workspaceRoot: '/tmp/ai_projects',
        projects: [
          WorkspaceBootstrapper.withRecipeDefaults(
            const WorkspaceProject(folder: 'skadedyr_api', kind: ProjectKind.dartShelfApi, role: 'REST API'),
          ),
          WorkspaceBootstrapper.withRecipeDefaults(
            const WorkspaceProject(folder: 'skadedyr_app', kind: ProjectKind.flutterApp, role: 'field app'),
          ),
          WorkspaceBootstrapper.withRecipeDefaults(
            const WorkspaceProject(folder: 'skadedyr_web', kind: ProjectKind.viteReactTs, role: 'backoffice'),
          ),
        ],
      );

      final json = ShaperConfigWriter.buildAnchorConfig(ws);
      final raw = json['coreProjectFolderNames'] as List;
      expect(raw.whereType<String>().length, 7);
      expect(raw.whereType<Map>().length, 3);
      expect(raw.whereType<String>().every((s) => s.startsWith('@rw:')), isTrue);

      final cfg = ProjectConfig.fromJson(json);
      expect(cfg.projectName, 'skadedyr');
      expect(cfg.projectKind, ShaperConfigWriter.anchorProjectKind);
      expect(cfg.allowedFileExtensions, containsAll(['.dart', '.sql', '.ts', '.tsx', '.css', '.md']));
      expect(cfg.additionalAiInstructions, contains('READ-ONLY'));
      expect(cfg.scopeEntries.length, 10);

      final rw = cfg.scopeEntries.where((e) => !e.readOnly).toList();
      expect(rw.length, 7);
      expect(
          rw.every((e) => e.isCrossProject && e.path.isNotEmpty && e.allowedFileExtensions == null), isTrue);
      expect(
        rw.map((e) => e.toCompactString()),
        containsAll([
          '@rw:skadedyr_api/lib',
          '@rw:skadedyr_api/bin',
          '@rw:skadedyr_api/test',
          '@rw:skadedyr_api/migrations',
          '@rw:skadedyr_app/lib',
          '@rw:skadedyr_app/test',
          '@rw:skadedyr_web/src',
        ]),
      );

      final ro = cfg.scopeEntries.where((e) => e.readOnly).toList();
      expect(ro.length, 3);
      for (final e in ro) {
        expect(e.isCrossProject, isTrue);
        expect(e.path, '');
        expect(e.allowedFileExtensions, isNotNull);
        expect(e.allowedFileExtensions, isEmpty);
        expect(e.allowedFileNames, isNotEmpty);
        expect(e.needsObjectForm, isTrue);
      }
      final api = ro.firstWhere((e) => e.project == 'skadedyr_api');
      expect(api.allowedFileNames,
          containsAll(['pubspec.yaml', 'Dockerfile', 'docker-compose.dev.yml', '.env.example']));
      expect(ro.firstWhere((e) => e.project == 'skadedyr_web').allowedFileNames, contains('package.json'));

      expect(cfg.scopeEntries.any((e) => e.project == 'skadedyr'), isFalse);

      final summary = ShaperConfigWriter.summaryMarkdown(ws);
      expect(summary, startsWith('### skadedyr'));
      expect(summary, contains('skadedyr_web (vite_react_ts)'));
    });

    test('a project without read-only names gets no names-only entry', () {
      final ws = Workspace.create(
        name: 'solo',
        workspaceRoot: '/tmp/ai_projects',
        projects: const [
          WorkspaceProject(
              folder: 'solo_web',
              kind: ProjectKind.viteReactTs,
              writableScopes: ['src'],
              allowedExtensions: ['.ts']),
        ],
      );
      final cfg = ProjectConfig.fromJson(ShaperConfigWriter.buildAnchorConfig(ws));
      expect(cfg.scopeEntries.length, 1);
      expect(cfg.scopeEntries.single.toCompactString(), '@rw:solo_web/src');
    });
  });

  group('ManifestReader', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('shaper_recipes_');
    });

    tearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    test('pubspec with flutter sdk + dev deps', () async {
      await File('${tmp.path}/pubspec.yaml').writeAsString('''
name: skadedyr_app
description: test
environment:
  sdk: ^3.5.0

dependencies:
  flutter:
    sdk: flutter
  provider: ^6.0.0
  go_router: ^14.0.0

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^4.0.0

flutter:
  uses-material-design: true
''');

      final deps = await ManifestReader.read(tmp.path);
      expect(deps.hasManifest, isTrue);
      expect(deps.kind, ProjectKind.flutterApp);
      expect(deps.main, {'flutter', 'provider', 'go_router'});
      expect(deps.dev, {'flutter_test', 'flutter_lints'});
      expect(deps.has('provider'), isTrue);
      expect(deps.has('flutter_lints'), isTrue);
      expect(deps.has('sdk'), isFalse);
      expect(deps.has('uses-material-design'), isFalse);
      expect(deps.has('postgres'), isFalse);
    });

    test('pubspec without flutter is a dart shelf api', () {
      final deps = ManifestReader.parsePubspec('''
name: skadedyr_api
environment:
  sdk: ^3.5.0
dependencies:
  shelf: ^1.4.0
  shelf_router: ^1.1.0
dev_dependencies:
  test: ^1.24.0
  lints: ^4.0.0
''', manifestPath: '/x/pubspec.yaml');
      expect(deps.kind, ProjectKind.dartShelfApi);
      expect(deps.main, {'shelf', 'shelf_router'});
      expect(deps.dev, {'test', 'lints'});
      expect(deps.label, 'pubspec.yaml · 2 main / 2 dev');
    });

    test('package.json with deps/devDeps', () async {
      await File('${tmp.path}/package.json').writeAsString('''
{
  "name": "skadedyr_web",
  "private": true,
  "dependencies": { "react": "^19.0.0", "react-dom": "^19.0.0" },
  "devDependencies": { "vite": "^6.0.0", "typescript": "~5.7.0", "@vitejs/plugin-react": "^4.3.0" }
}
''');

      final deps = await ManifestReader.read(tmp.path);
      expect(deps.hasManifest, isTrue);
      expect(deps.kind, ProjectKind.viteReactTs);
      expect(deps.main, {'react', 'react-dom'});
      expect(deps.dev, {'vite', 'typescript', '@vitejs/plugin-react'});
      expect(deps.has('@vitejs/plugin-react'), isTrue);
      expect(deps.has('tailwindcss'), isFalse);
    });

    test('empty dir: no manifest, kind null; broken package.json never throws', () async {
      final deps = await ManifestReader.read(tmp.path);
      expect(deps.hasManifest, isFalse);
      expect(deps.kind, isNull);
      expect(deps.main, isEmpty);
      expect(deps.dev, isEmpty);
      expect(deps.label, 'no manifest');

      await File('${tmp.path}/package.json').writeAsString('{ not json');
      final broken = await ManifestReader.read(tmp.path);
      expect(broken.hasManifest, isTrue);
      expect(broken.kind, ProjectKind.viteReactTs);
      expect(broken.all, isEmpty);
    });

    test('addCommand strings', () {
      expect(ManifestReader.addCommand(ProjectKind.dartShelfApi, ['dotenv', 'postgres'], ['test']),
          'dart pub add dotenv postgres dev:test');
      expect(ManifestReader.addCommand(ProjectKind.flutterApp, ['provider'], []), 'flutter pub add provider');
      expect(ManifestReader.addCommand(ProjectKind.flutterApp, [], ['mocktail']),
          'flutter pub add dev:mocktail');
      expect(ManifestReader.addCommand(ProjectKind.viteReactTs, ['react-router'], ['vitest']),
          'npm install react-router && npm install -D vitest');
      expect(ManifestReader.addCommand(ProjectKind.viteReactTs, [], ['vitest']), 'npm install -D vitest');
      expect(ManifestReader.addCommand(ProjectKind.viteReactTs, ['zod'], []), 'npm install zod');
      expect(ManifestReader.addCommand(ProjectKind.other, ['x'], ['y']), '');
      expect(ManifestReader.addCommand(ProjectKind.dartShelfApi, [], []), '');
      expect(
          ManifestReader.addCommand(ProjectKind.dartShelfApi, ['a', 'a', ' b '], ['a']), 'dart pub add a b');
    });
  });

  group('RecipeSeeds', () {
    test('render replaces every placeholder; env example carries the house ports', () {
      final env = RecipeSeeds.render(RecipeSeeds.kDartApiEnvExample, 'skadedyr_api');
      expect(env.contains('{{'), isFalse);
      expect(env, contains('DB_PORT=5433'));
      expect(env, contains('PORT=8090'));
      expect(env, contains('DB_NAME=skadedyr_api'));
      expect(env, contains('DB_USER=skadedyr_api'));
      expect(env, contains('ALLOWED_ORIGINS=http://localhost:5174'));

      final all = <String, String>{
        ...RecipeSeeds.dartApiSeeds,
        ...RecipeSeeds.viteSeeds,
        ...RecipeSeeds.flutterSeeds
      };
      final rendered = RecipeSeeds.renderAll(all, 'skadedyr_api');
      expect(rendered.keys, all.keys);
      for (final content in rendered.values) {
        expect(content.contains(RecipeSeeds.kPlaceholder), isFalse);
      }

      expect(rendered['docker-compose.dev.yml'], contains('skadedyr_api_db_data'));
      expect(rendered['Dockerfile'], contains('EXPOSE 8090'));
      expect(rendered['migrations/001_init.sql'], contains('CREATE TABLE IF NOT EXISTS schema_migrations'));
      expect(rendered['src/index.css'], '@import "tailwindcss";\n');
      expect(rendered['src/api/client.ts'], contains("export const API_BASE = '/api';"));
    });
  });

  group('WorkspaceBootstrapper.validate', () {
    test('rejects bad names, self-reference, duplicates and non-package dart folders', () {
      const draft = WorkspaceDraft(
        name: 'Skadedyr',
        projects: [
          WorkspaceProject(folder: 'Skadedyr', kind: ProjectKind.dartShelfApi),
          WorkspaceProject(folder: 'my-api', kind: ProjectKind.dartShelfApi),
          WorkspaceProject(folder: 'my-api', kind: ProjectKind.viteReactTs),
          WorkspaceProject(folder: '', kind: ProjectKind.other),
        ],
      );
      final problems = WorkspaceBootstrapper.validate(draft);
      expect(problems.any((p) => p.contains('Workspace name "Skadedyr"')), isTrue);
      expect(problems.any((p) => p.contains('must not reference itself')), isTrue);
      expect(problems.any((p) => p.contains('listed twice')), isTrue);
      expect(problems.any((p) => p.contains('valid Dart package name')), isTrue);
      expect(problems.any((p) => p.contains('no folder name')), isTrue);
    });

    test('an empty draft names the missing rows', () {
      final problems = WorkspaceBootstrapper.validate(const WorkspaceDraft(name: ''));
      expect(problems, contains('Workspace name is empty.'));
      expect(problems, contains('Add at least one project row.'));
    });
  });
}

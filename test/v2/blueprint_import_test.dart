import 'dart:convert';

import 'package:ai_project_shaper/v2/import/blueprint_import.dart';
import 'package:ai_project_shaper/v2/models/blocker_task.dart';
import 'package:ai_project_shaper/v2/models/workspace.dart';
import 'package:flutter_test/flutter_test.dart';

final Map<String, dynamic> _fixture = <String, dynamic>{
  'result': '## Architecture\nThree projects: a shelf API with Postgres, a Flutter field app, the existing Vite backoffice.',
  'coreTechnicalRisk': 'Can the BLE trap readings be received reliably in the Flutter app?',
  'projects': [
    {'name': 'Skadedyr App', 'kind': 'flutter_app', 'isNew': true, 'description': 'Field app for technicians'},
    {'name': 'Skadedyr API', 'kind': 'api', 'isNew': true, 'description': 'Shelf REST API with Postgres'},
    {'name': 'Skadedyr Backoffice', 'kind': 'backoffice', 'isNew': false, 'description': 'Existing Vite backoffice'},
  ],
  'workPackages': [
    {
      'index': 1,
      'title': 'Domain schema',
      'goal': 'Tables for inspections',
      'projects': ['Skadedyr API'],
      'deliverable': 'Migrations applied',
      'details': 'Create tables inspection, trap, reading.',
      'manualTasks': ['Run `dart pub add postgres` in the API'],
      'machineShare': 0.82,
      'milestone': 1,
    },
    {
      'index': 2,
      'title': 'App skeleton',
      'goal': 'Navigation and login',
      'projects': ['Skadedyr App'],
      'deliverable': 'App boots to the inspection list',
      'details': 'Bottom navigation with three tabs.',
      'manualTasks': ['Create the Flutter project'],
      'machineShare': 0.61,
      'milestone': 1,
    },
    {
      'index': 3,
      'title': 'Hosting',
      'goal': 'API reachable from the field',
      'projects': ['Skadedyr API'],
      'deliverable': 'API answers on the public host',
      'details': 'Reverse proxy in front of the shelf server.',
      'manualTasks': ['Set DNS for api.skadedyr.dk'],
      'machineShare': 0.4,
      'milestone': 2,
    },
    {
      'index': 4,
      'title': 'BLE readings',
      'goal': 'Read traps over BLE',
      'projects': ['Skadedyr App', 'Skadedyr API'],
      'deliverable': 'Readings land in the API',
      'details': 'Scan, connect, read the counter characteristic.',
      'manualTasks': ['Buy nRF sniffer'],
      'machineShare': 0.55,
      'milestone': 2,
    },
  ],
  'milestones': [
    {
      'number': 1,
      'title': 'Data foundation',
      'clientOutcome': 'Technicians see the inspection list on the phone',
      'effortSharePercent': 35,
      'internalNotes': 'INTERNAL: buffer for schema churn',
    },
    {
      'number': 2,
      'title': 'Field readings',
      'clientOutcome': 'Trap counters arrive without typing',
      'effortSharePercent': 65,
      'internalNotes': 'INTERNAL: BLE is the risk',
    },
  ],
  'milestone1Rationale': 'RATIONALE: we front-load the schema to de-risk the data model',
  'deliveryWeeksEstimate': 9,
};

const String _markdown = '''
# Blueprint Skadedyr

## Projects
- Skadedyr API (api): REST API
- **Skadedyr Web** (web_app, existing)

**Core technical risk:** BLE sniffer reliability

## Manual tasks
- [ ] Buy nRF sniffer
- [ ] Run `flutter create skadedyr_app`
- [x] already done

## Work packages
### WP 1 Something
Details here.
''';

void main() {
  group('BlueprintImport.parse (json)', () {
    final imp = BlueprintImport.parse(jsonEncode(_fixture));

    test('source, proposals and suggested name', () {
      expect(imp.source, BlueprintImport.kSourceJson);
      expect(imp.isJson, isTrue);
      expect(imp.proposals.map((p) => p.folder), ['skadedyr_app', 'skadedyr_api', 'skadedyr_backoffice']);
      expect(imp.proposals.map((p) => p.kind),
          [ProjectKind.flutterApp, ProjectKind.dartShelfApi, ProjectKind.viteReactTs]);
      expect(imp.proposals.map((p) => p.isExisting), [false, false, true]);
      expect(imp.proposals[1].role, 'Shelf REST API with Postgres');
      expect(imp.suggestedName, 'skadedyr');
      expect(imp.coreRisk, 'Can the BLE trap readings be received reliably in the Flutter app?');
    });

    test('intent text carries header, architecture, requirements and client outcomes only', () {
      final t = imp.intentText;
      expect(t, startsWith(BlueprintImport.kHeader));
      expect(t.trim(), endsWith(BlueprintImport.kEndMarker));
      expect(t, contains('plan your own micro work packages'));
      expect(t, contains('## Architecture'));
      expect(t, contains('Three projects: a shelf API'));
      expect(t, contains('## Core risk (answer at the checkpoint)'));
      expect(t, contains('Can the BLE trap readings'));
      expect(t, contains('## Projects'));
      expect(t, contains('skadedyr_backoffice'));
      expect(t, contains('existing'));
      expect(t, contains('### Domain schema'));
      expect(t, contains('Goal: Tables for inspections'));
      expect(t, contains('Deliverable: Migrations applied'));
      expect(t, contains('Create tables inspection, trap, reading.'));
      expect(t, contains('### BLE readings'));
      expect(t, contains('## Milestones (client outcomes)'));
      expect(t, contains('Technicians see the inspection list on the phone'));
      expect(t, contains('Trap counters arrive without typing'));

      expect(t, isNot(contains('machineShare')));
      expect(t, isNot(contains('0.82')));
      expect(t, isNot(contains('effortSharePercent')));
      expect(t, isNot(contains('INTERNAL: buffer')));
      expect(t, isNot(contains('RATIONALE: we front-load')));
      expect(t, isNot(contains('deliveryWeeksEstimate')));
    });

    test('manual tasks: one command, one manual, setup ones skipped with warnings', () {
      expect(imp.manualTasks.length, 2);

      final command = imp.manualTasks.where((t) => t.kind == BlockerKind.command).single;
      expect(command.command, 'dart pub add postgres');
      expect(command.title, 'dart pub add postgres');
      expect(command.origin, BlockerOrigin.blueprint);
      expect(command.projectName, 'skadedyr_api');
      expect(command.cwd, BlueprintImport.kCwdPlaceholder);
      expect(command.planId, isNull);
      expect(command.wpIndex, isNull);
      expect(command.reason, contains('WP 1 "Domain schema"'));
      expect(command.isOpen, isTrue);

      final manual = imp.manualTasks.where((t) => t.kind == BlockerKind.manual).single;
      expect(manual.title, 'Buy nRF sniffer');
      expect(manual.origin, BlockerOrigin.blueprint);
      expect(manual.projectName, '');
      expect(manual.command, '');

      expect(imp.warnings.where((w) => w.contains('Create the Flutter project')).length, 1);
      expect(imp.warnings.where((w) => w.contains('Set DNS for api.skadedyr.dk')).length, 1);
      expect(imp.commandTaskCount, 1);
    });

    test('resolveCwd puts commands into their project folder, the rest into the root', () {
      final resolved = BlueprintImport.resolveCwd(
        imp.manualTasks,
        workspaceRoot: '/w/',
        knownFolders: {'skadedyr_app', 'skadedyr_api', 'skadedyr_backoffice'},
      );
      final command = resolved.where((t) => t.kind == BlockerKind.command).single;
      expect(command.cwd, '/w/skadedyr_api');
      expect(command.projectRoot, '/w/skadedyr_api');
      expect(command.projectName, 'skadedyr_api');

      final manual = resolved.where((t) => t.kind == BlockerKind.manual).single;
      expect(manual.cwd, '/w');
      expect(manual.projectRoot, '');

      final renamed = BlueprintImport.resolveCwd(imp.manualTasks, workspaceRoot: '/w', knownFolders: {'other'});
      expect(renamed.every((t) => t.cwd == '/w' && t.projectName == ''), isTrue);
    });

    test('a wrapped blueprint_json is unwrapped', () {
      final wrapped = BlueprintImport.parse(jsonEncode({'blueprint_json': _fixture}));
      expect(wrapped.isJson, isTrue);
      expect(wrapped.proposals.length, 3);

      final asString = BlueprintImport.parse(jsonEncode({'blueprint_json': jsonEncode(_fixture)}));
      expect(asString.isJson, isTrue);
      expect(asString.proposals.length, 3);
    });

    test('json without projects warns and proposes nothing', () {
      final imp2 = BlueprintImport.parse(jsonEncode({'workPackages': <dynamic>[]}));
      expect(imp2.isJson, isTrue);
      expect(imp2.proposals, isEmpty);
      expect(imp2.suggestedName, '');
      expect(imp2.warnings.any((w) => w.contains('no projects')), isTrue);
      expect(imp2.warnings.any((w) => w.contains('no work packages')), isTrue);
    });
  });

  group('BlueprintImport.parse (markdown fallback)', () {
    final imp = BlueprintImport.parse(_markdown);

    test('wraps the paste verbatim with header and end marker', () {
      expect(imp.source, BlueprintImport.kSourceMarkdown);
      expect(imp.intentText, startsWith(BlueprintImport.kHeader));
      expect(imp.intentText, contains('# Blueprint Skadedyr'));
      expect(imp.intentText, contains('Details here.'));
      expect(imp.intentText.trim(), endsWith(BlueprintImport.kEndMarker));
    });

    test('best-effort projects, core risk and checkbox tasks', () {
      expect(imp.proposals.map((p) => p.folder), ['skadedyr_api', 'skadedyr_web']);
      expect(imp.proposals[0].kind, ProjectKind.dartShelfApi);
      expect(imp.proposals[0].role, 'REST API');
      expect(imp.proposals[0].isExisting, isFalse);
      expect(imp.proposals[1].kind, ProjectKind.viteReactTs);
      expect(imp.proposals[1].isExisting, isTrue);
      expect(imp.suggestedName, 'skadedyr');
      expect(imp.coreRisk, 'BLE sniffer reliability');

      expect(imp.manualTasks.length, 1);
      expect(imp.manualTasks.single.kind, BlockerKind.manual);
      expect(imp.manualTasks.single.title, 'Buy nRF sniffer');
      expect(imp.warnings.any((w) => w.contains('flutter create skadedyr_app')), isTrue);
    });

    test('garbage input takes the markdown path with a warning', () {
      final g = BlueprintImport.parse('lorem ipsum dolor sit amet');
      expect(g.source, BlueprintImport.kSourceMarkdown);
      expect(g.proposals, isEmpty);
      expect(g.manualTasks, isEmpty);
      expect(g.warnings, isNotEmpty);
      expect(g.intentText, contains('lorem ipsum'));
      expect(g.intentText, startsWith(BlueprintImport.kHeader));

      final almostJson = BlueprintImport.parse('{"foo": 1}');
      expect(almostJson.source, BlueprintImport.kSourceMarkdown);
      expect(almostJson.warnings.any((w) => w.contains('looks like JSON')), isTrue);

      expect(BlueprintImport.parse('   ').warnings, ['Nothing pasted.']);
    });
  });

  group('helpers', () {
    test('slug and suggestedNameFor', () {
      expect(BlueprintImport.slug('Skadedyr API'), 'skadedyr_api');
      expect(BlueprintImport.slug('  Web-App (v2) '), 'web_app_v2');
      expect(BlueprintImport.suggestedNameFor(['skadedyr_api', 'skadedyr_app', 'skadedyr_backoffice']), 'skadedyr');
      expect(BlueprintImport.suggestedNameFor(['flutter_app', 'api', 'backoffice']), 'flutter');
      expect(BlueprintImport.suggestedNameFor(['skadedyr_api']), 'skadedyr');
      expect(BlueprintImport.suggestedNameFor(['api']), 'api_ws');
      expect(BlueprintImport.suggestedNameFor([]), '');
    });

    test('commandOf and the setup filters', () {
      expect(BlueprintImport.commandOf('Run `dart pub add postgres` in the API'), 'dart pub add postgres');
      expect(BlueprintImport.commandOf('npm install react-router in the web project'),
          'npm install react-router in the web project');
      expect(BlueprintImport.commandOf('Add the DNS entry for `api.skadedyr.dk`'), isNull);
      expect(BlueprintImport.commandOf('Buy nRF sniffer'), isNull);
      expect(BlueprintImport.commandOf('Run this:\n```sh\nflutter pub add go_router\n```'), 'flutter pub add go_router');

      expect(BlueprintImport.isSetupCommand('flutter create skadedyr_app'), isTrue);
      expect(BlueprintImport.isSetupCommand('npm create vite@latest web -- --template react-ts'), isTrue);
      expect(BlueprintImport.isSetupCommand('npm install'), isTrue);
      expect(BlueprintImport.isSetupCommand('dart pub get'), isTrue);
      expect(BlueprintImport.isSetupCommand('docker compose up -d'), isTrue);
      expect(BlueprintImport.isSetupCommand('npm install react-router'), isFalse);
      expect(BlueprintImport.isSetupCommand('dart pub add postgres'), isFalse);

      expect(BlueprintImport.isSetupText('Create the Flutter project'), isTrue);
      expect(BlueprintImport.isSetupText('Set DNS for api.skadedyr.dk'), isTrue);
      expect(BlueprintImport.isSetupText('Write the .env file for the API'), isTrue);
      expect(BlueprintImport.isSetupText('Deploy the API behind Caddy'), isTrue);
      expect(BlueprintImport.isSetupText('Buy nRF sniffer'), isFalse);
      expect(BlueprintImport.isSetupText('Ask the client for the trap model list'), isFalse);
    });

    test('matchProject: folder, name token, wp project, command kind', () {
      const proposals = [
        WorkspaceProject(folder: 'skadedyr_app', kind: ProjectKind.flutterApp),
        WorkspaceProject(folder: 'skadedyr_api', kind: ProjectKind.dartShelfApi),
        WorkspaceProject(folder: 'skadedyr_web', kind: ProjectKind.viteReactTs),
      ];
      const names = {'skadedyr_app': 'Skadedyr App', 'skadedyr_api': 'Skadedyr API', 'skadedyr_web': 'Skadedyr Web'};

      expect(BlueprintImport.matchProject('run it in skadedyr_web', proposals: proposals, namesByFolder: names),
          'skadedyr_web');
      expect(BlueprintImport.matchProject('run it in the API', proposals: proposals, namesByFolder: names),
          'skadedyr_api');
      expect(
          BlueprintImport.matchProject('do it',
              proposals: proposals, namesByFolder: names, wpProjects: const ['Skadedyr App']),
          'skadedyr_app');
      expect(
          BlueprintImport.matchProject('do it',
              proposals: proposals, namesByFolder: names, command: 'npm install zod'),
          'skadedyr_web');
      expect(BlueprintImport.matchProject('do it', proposals: proposals, namesByFolder: names), '');
    });
  });
}

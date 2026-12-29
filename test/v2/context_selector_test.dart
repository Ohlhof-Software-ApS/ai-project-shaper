import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/v2/context/context_selector.dart';
import 'package:ai_project_shaper/v2/context/import_resolver.dart';
import 'package:ai_project_shaper/v2/context/surface_extractor.dart';
import 'package:ai_project_shaper/v2/models/wp_contract.dart';
import 'package:flutter_test/flutter_test.dart';

ProjectFile _f(String path, String content, {bool ro = false}) =>
    ProjectFile(filePath: path, content: content, isReadOnly: ro);

final List<ProjectFile> _snapshot = [
  _f('lib/a.dart', "import 'package:app/b.dart';\nimport 'c.dart';\nclass A {}\n"),
  _f('lib/b.dart', 'class B {}\n'),
  _f('lib/c.dart', "import 'd.dart';\nclass C {}\n"),
  _f('lib/d.dart', "import 'big.dart';\nclass D {}\n"),
  _f('lib/hub.dart', 'class Hub {}\n'),
  _f('lib/big.dart', 'class Big {}\n${'x' * 4000}\n'),
  _f('lib/other.dart', 'class Other {}\n', ro: true),
];

void main() {
  final map = SurfaceExtractor.buildMap(_snapshot);

  group('ImportResolver', () {
    test('relative and package: imports, closure depth 1 and 2, never the seeds', () {
      final r = ImportResolver(_snapshot, map: map);
      expect(r.resolve('lib/a.dart', 'package:app/b.dart'), 'lib/b.dart');
      expect(r.resolve('lib/a.dart', 'c.dart'), 'lib/c.dart');
      expect(r.resolve('lib/a.dart', 'dart:io'), isNull);
      expect(r.resolve('lib/a.dart', 'missing.dart'), isNull);

      expect(r.closure(['lib/a.dart']), {'lib/b.dart', 'lib/c.dart'});
      expect(r.closure(['lib/a.dart'], depth: 2), {'lib/b.dart', 'lib/c.dart', 'lib/d.dart'});
      expect(r.closure(['lib/nope.dart']), isEmpty);
    });

    test('workspace mode prefers the importing project for package: imports', () {
      final ws = [
        _f('proj_a/lib/x.dart', "import 'package:proj_a/y.dart';\n"),
        _f('proj_a/lib/y.dart', 'class Y {}\n'),
        _f('proj_b/lib/y.dart', 'class Y2 {}\n'),
        _f('proj_b/lib/z.dart', "import 'package:proj_a/y.dart';\n"),
      ];
      final r = ImportResolver(ws);
      expect(r.resolve('proj_a/lib/x.dart', 'package:proj_a/y.dart'), 'proj_a/lib/y.dart');
      // Cross-project import: no same-project hit, the package-named folder wins.
      expect(r.resolve('proj_b/lib/z.dart', 'package:proj_a/y.dart'), 'proj_a/lib/y.dart');
      expect(r.closure(['proj_a/lib/x.dart']), {'proj_a/lib/y.dart'});
    });

    test('TS relative, @/ alias and index resolution', () {
      final ts = [
        _f('web/src/App.tsx', "import { api } from '@/lib/api';\nimport { Card } from './Card';\nimport { Util } from './util';\nimport x from 'react';\n"),
        _f('web/src/lib/api.ts', 'export const api = 1;\n'),
        _f('web/src/Card.tsx', 'export const Card = () => null;\n'),
        _f('web/src/util/index.ts', 'export const Util = 1;\n'),
      ];
      final r = ImportResolver(ts);
      expect(r.resolve('web/src/App.tsx', '@/lib/api'), 'web/src/lib/api.ts');
      expect(r.resolve('web/src/App.tsx', './Card'), 'web/src/Card.tsx');
      expect(r.resolve('web/src/App.tsx', './util'), 'web/src/util/index.ts');
      expect(r.resolve('web/src/App.tsx', 'react'), isNull);
      expect(r.closure(['web/src/App.tsx']), {'web/src/lib/api.ts', 'web/src/Card.tsx', 'web/src/util/index.ts'});
    });
  });

  group('ContextSelector.select', () {
    const wp = WorkPackage(
      index: 3,
      title: 'test',
      files: ['lib/a.dart', 'lib/new.dart'],
      hubFiles: ['lib/hub.dart'],
    );
    const contract = WpContract(wpIndex: 3, contextFiles: ['lib/d.dart']);

    test('selected: priority order a → b → c → closure, budget drops into dropped, surface for the rest', () {
      final sel = ContextSelector.select(
        snapshot: _snapshot,
        map: map,
        mode: ContextMode.selected,
        wp: wp,
        contract: contract,
        budgetTokens: 500,
      );

      expect(sel.mode, ContextMode.selected);
      expect(sel.fullPaths, ['lib/a.dart', 'lib/hub.dart', 'lib/d.dart', 'lib/b.dart', 'lib/c.dart']);
      expect(sel.dropped.length, 1);
      expect(sel.dropped.single, startsWith('lib/big.dart'));
      expect(sel.surfaceSection, contains('## lib/big.dart'));
      expect(sel.surfaceSection, contains('## lib/other.dart'));
      expect(sel.surfaceSection, isNot(contains('## lib/a.dart')));
      expect(sel.explanation, contains('lib/new.dart'));
      expect(sel.explanation, contains('mode: selected'));
      expect(sel.explanation, contains('WP 3'));
      expect(sel.estimatedTokens, greaterThan(0));
      expect(sel.contextSections.length, 1);
    });

    test('selected: edited files are attached even beyond the budget', () {
      final sel = ContextSelector.select(
        snapshot: _snapshot,
        map: map,
        mode: ContextMode.selected,
        wp: const WorkPackage(index: 1, title: 'big', files: ['lib/big.dart'], hubFiles: ['lib/hub.dart']),
        budgetTokens: 10,
      );
      expect(sel.fullPaths, ['lib/big.dart']);
      expect(sel.dropped.single, startsWith('lib/hub.dart'));
      expect(sel.explanation, contains('WARNING'));
    });

    test('selected is deterministic', () {
      ContextSelection run() => ContextSelector.select(
            snapshot: _snapshot,
            map: map,
            mode: ContextMode.selected,
            wp: wp,
            contract: contract,
            budgetTokens: 500,
          );
      expect(run().fullPaths, run().fullPaths);
      expect(run().surfaceSection, run().surfaceSection);
    });

    test('full: every file, no surface', () {
      final sel = ContextSelector.select(snapshot: _snapshot, map: map, mode: ContextMode.full);
      expect(sel.fullFiles.length, _snapshot.length);
      expect(sel.surfaceSection, '');
      expect(sel.dropped, isEmpty);
    });

    test('surface: no files, surface of all', () {
      final sel = ContextSelector.select(snapshot: _snapshot, map: map, mode: ContextMode.surface);
      expect(sel.fullFiles, isEmpty);
      for (final f in _snapshot) {
        expect(sel.surfaceSection, contains('## ${f.filePath}'));
      }
    });

    test('none: nothing', () {
      final sel = ContextSelector.select(snapshot: _snapshot, map: map, mode: ContextMode.none);
      expect(sel.fullFiles, isEmpty);
      expect(sel.surfaceSection, '');
      expect(sel.estimatedTokens, 0);
    });
  });

  group('helpers', () {
    test('forFiles = paths + closure depth 1', () {
      final sel = ContextSelector.forFiles(_snapshot, map, ['lib/a.dart']);
      expect(sel.fullPaths, ['lib/a.dart', 'lib/b.dart', 'lib/c.dart']);
    });

    test('forProject: prefix filter, empty prefix = all', () {
      final ws = [
        _f('proj_a/lib/x.dart', 'class X {}\n'),
        _f('proj_b/lib/y.dart', 'class Y {}\n'),
      ];
      final wsMap = SurfaceExtractor.buildMap(ws);
      final a = ContextSelector.forProject(ws, wsMap, 'proj_a');
      expect(a.fullPaths, ['proj_a/lib/x.dart']);
      expect(a.surfaceSection, contains('## proj_b/lib/y.dart'));
      final all = ContextSelector.forProject(ws, wsMap, '');
      expect(all.fullPaths.length, 2);
      expect(all.surfaceSection, '');
    });
  });
}

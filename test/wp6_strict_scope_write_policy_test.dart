import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const root = '/ws';
  const scopes = ['/ws/project_d/lib', '/ws/project_c'];

  ScopedWritePathDecision inspect(String raw, {List<String>? s, bool meta = false}) {
    return PersistantFileHelper.inspectStrictInsideScopes(
      raw,
      projectRoot: root,
      scopeFolderPaths: s ?? scopes,
      allowPlanningMetaFiles: meta,
    );
  }

  group('cross-project (two-segment) scope acceptance', () {
    test('relative path inside write scope is allowed', () {
      final d = inspect('project_d/lib/main.dart');
      expect(d.isAllowed, isTrue);
      expect(d.normalizedRelativePath, 'project_d/lib/main.dart');
      expect(d.matchingScopeFolderPath, '/ws/project_d/lib');
    });

    test('absolute path inside effective root is allowed', () {
      final d = inspect('/ws/project_d/lib/a.dart');
      expect(d.isAllowed, isTrue);
      expect(d.normalizedRelativePath, 'project_d/lib/a.dart');
    });

    test('whole-project scope matches root files of that project', () {
      final d = inspect('project_c/pubspec.yaml');
      expect(d.isAllowed, isTrue);
      expect(d.matchingScopeFolderPath, '/ws/project_c');
    });
  });

  group('fail-closed blocking', () {
    final blocked = <String>[
      'project_b/lib/a.dart', // outside scopes
      'lib/a.dart', // bare project-local path in workspace mode
      '../etc/passwd',
      'project_d/lib/../secret.dart',
      '/etc/passwd',
      'project_d/lib/', // folder, not file
      'project_d//lib/a.dart', // repeated slash
      '~/x.dart',
      'https://evil.example/x.dart',
      '',
    ];

    for (final raw in blocked) {
      test('blocks "$raw"', () {
        expect(inspect(raw).isAllowed, isFalse);
      });
    }

    test('blocks nested selected-scope paths', () {
      final d = inspect('a/b/x.dart', s: ['/ws/a', '/ws/b']);
      expect(d.isAllowed, isFalse);
      expect(d.reason.toLowerCase(), contains('nested'));
    });

    test('root scope is dropped for strict writes (no permissive fallthrough)', () {
      final d = inspect('anything.dart', s: ['/ws']);
      expect(d.isAllowed, isFalse);
    });
  });

  group('planning meta handling', () {
    test('meta path allowed only when explicitly enabled', () {
      expect(inspect('$kPlanningMetaDir/x.md', meta: true).isAllowed, isTrue);
      expect(inspect('$kPlanningMetaDir/x.md', meta: false).isAllowed, isFalse);
    });
  });
}

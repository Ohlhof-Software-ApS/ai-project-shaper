import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ScopeEntry.parse - legacy/local strings', () {
    test('plain folder is local and writable', () {
      final e = ScopeEntry.parse('lib');
      expect(e.path, 'lib');
      expect(e.project, isNull);
      expect(e.isCrossProject, isFalse);
      expect(e.readOnly, isFalse);
      expect(e.toCompactString(), 'lib');
    });

    test('nested folder path is preserved', () {
      final e = ScopeEntry.parse('lib/module_1');
      expect(e.path, 'lib/module_1');
      expect(e.toCompactString(), 'lib/module_1');
    });
  });

  group('ScopeEntry.parse - compact cross-project strings', () {
    test('@project defaults to read-only whole project', () {
      final e = ScopeEntry.parse('@project_c');
      expect(e.project, 'project_c');
      expect(e.path, '');
      expect(e.isCrossProject, isTrue);
      expect(e.readOnly, isTrue);
      expect(e.toCompactString(), '@project_c');
    });

    test('@project/path defaults to read-only', () {
      final e = ScopeEntry.parse('@project_c/lib');
      expect(e.project, 'project_c');
      expect(e.path, 'lib');
      expect(e.readOnly, isTrue);
      expect(e.toCompactString(), '@project_c/lib');
    });

    test('@rw: prefix makes cross-project writable', () {
      final e = ScopeEntry.parse('@rw:project_c/lib');
      expect(e.project, 'project_c');
      expect(e.path, 'lib');
      expect(e.readOnly, isFalse);
      expect(e.toCompactString(), '@rw:project_c/lib');
    });

    test('@rw: whole project round-trips', () {
      final e = ScopeEntry.parse('@rw:project_c');
      expect(e.path, '');
      expect(e.readOnly, isFalse);
      expect(e.toCompactString(), '@rw:project_c');
    });
  });

  group('ScopeEntry.parse - object form', () {
    test('cross-project object with explicit readOnly=false', () {
      final e = ScopeEntry.parse({'path': 'lib', 'project': 'project_c', 'readOnly': false});
      expect(e.project, 'project_c');
      expect(e.readOnly, isFalse);
    });

    test('cross-project object defaults readOnly=true when key absent', () {
      final e = ScopeEntry.parse({'path': 'lib', 'project': 'project_c'});
      expect(e.readOnly, isTrue);
    });

    test('local read-only object form is supported', () {
      final e = ScopeEntry.parse({'path': 'docs', 'readOnly': true});
      expect(e.project, isNull);
      expect(e.readOnly, isTrue);
      expect(e.path, 'docs');
    });
  });

  group('ScopeEntry.parse - invalid entries fail loud', () {
    final invalid = <dynamic>[
      '',
      '@',
      '@rw:',
      '/lib',
      'lib/',
      'lib//x',
      '../x',
      'lib/../x',
      {'path': ''}, // local with empty path
      {'path': 'lib', 'project': 'a/b'}, // nested project ref
      {'path': 'lib', 'project': '..'},
    ];

    for (final raw in invalid) {
      test('rejects $raw', () {
        expect(() => ScopeEntry.parse(raw), throwsA(isA<ProjectConfigException>()));
      });
    }
  });

  group('ProjectConfig.fromJson', () {
    test('parses mixed entries and dedupes identical ones', () {
      final cfg = ProjectConfig.fromJson({
        'coreProjectFolderNames': [
          'lib',
          '@project_c',
          {'path': 'docs', 'readOnly': true},
          'lib', // duplicate
        ],
        'allowedFileExtensions': ['.dart'],
      });

      expect(cfg.scopeEntries.length, 3);
      expect(cfg.scopeEntries[1].isCrossProject, isTrue);
      expect(cfg.scopeEntries[2].readOnly, isTrue);
      expect(cfg.scopeEntries[2].isCrossProject, isFalse);
    });

    test('falls back to legacy coreProjectFolderName', () {
      final cfg = ProjectConfig.fromJson({
        'coreProjectFolderName': 'src',
        'allowedFileExtensions': ['.ts'],
      });
      expect(cfg.scopeEntries.single.path, 'src');
    });

    test('throws when no scopes are configured', () {
      expect(
        () => ProjectConfig.fromJson({
          'allowedFileExtensions': ['.dart']
        }),
        throwsA(isA<ProjectConfigException>()),
      );
    });
  });
}

import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/plan_host_scope_guard.dart';
import 'package:flutter_test/flutter_test.dart';

ProjectConfigSnapshot _snapshotWithNames() {
  return ProjectConfigSnapshot(
    configName: 'default',
    configFilePath: '/p/.ai_shaper.json',
    projectRootPath: '/p',
    effectiveRootPath: '/p',
    folderPolicies: [
      ProjectConfigFolderPolicy(
        configName: 'default',
        configFilePath: '/p/.ai_shaper.json',
        projectRootPath: '/p',
        ownerProjectRootPath: '/p',
        folderRelPath: 'lib',
        folderAbsPath: '/p/lib',
        isReadOnly: false,
        effectiveAllowedFileExtensions: {'.dart'},
        effectiveAllowedFileNames: {'Dockerfile', '.gitignore'},
        effectiveAdditionalAiInstructions: '',
        additionalAiInstructionsSourcePath: '',
        allowedFileExtensionsSourcePath: '',
      ),
    ],
  );
}

void main() {
  group('ScopeEntry - WP7 allowedFileNames parsing', () {
    test('object form with names parses and round-trips as object', () {
      final e = ScopeEntry.parse({
        'path': 'deploy',
        'allowedFileNames': ['Dockerfile', '.gitignore'],
      });

      expect(e.allowedFileNames, ['Dockerfile', '.gitignore']);
      expect(e.needsObjectForm, isTrue);

      final ser = e.toSerializable();
      expect(ser, isA<Map>());
      expect((ser as Map)['allowedFileNames'], ['Dockerfile', '.gitignore']);
    });

    test('plain scope serializes as compact string', () {
      expect(ScopeEntry.parse('lib').toSerializable(), 'lib');
      expect(ScopeEntry.parse('@project_c').toSerializable(), '@project_c');
    });

    test('local read-only serializes as object form (lossless)', () {
      final e = ScopeEntry.parse({'path': 'docs', 'readOnly': true});
      expect(e.toSerializable(), isA<Map>());
    });

    test('local whole-project scope requires readOnly', () {
      expect(() => ScopeEntry.parse({'path': ''}), throwsA(isA<ProjectConfigException>()));
      final e = ScopeEntry.parse({'path': '', 'readOnly': true});
      expect(e.path, '');
      expect(e.readOnly, isTrue);
    });

    test('per-scope extension override parses (empty list = names-only)', () {
      final e = ScopeEntry.parse({
        'path': '',
        'readOnly': true,
        'allowedFileExtensions': <String>[],
        'allowedFileNames': ['Dockerfile'],
      });
      expect(e.allowedFileExtensions, isEmpty);
      expect(e.allowedFileNames, ['Dockerfile']);
    });

    test('invalid names fail loud', () {
      expect(
        () => ScopeEntry.parse({
          'path': 'lib',
          'allowedFileNames': ['deploy/Dockerfile']
        }),
        throwsA(isA<ProjectConfigException>()),
      );
      expect(
        () => ScopeEntry.parse({
          'path': 'lib',
          'allowedFileNames': ['pubspec.lock']
        }),
        throwsA(isA<ProjectConfigException>()),
      );
      expect(
        () => ScopeEntry.parse({
          'path': 'lib',
          'allowedFileNames': ['..']
        }),
        throwsA(isA<ProjectConfigException>()),
      );
    });
  });

  group('DevPathFilter - WP7 session allowlist', () {
    setUp(DevPathFilter.clearSessionAllowedFileNames);
    tearDown(DevPathFilter.clearSessionAllowedFileNames);

    test('without registration, dotfiles/noisy names stay excluded', () {
      expect(DevPathFilter.shouldExcludePath('/p/.gitignore', isDirectory: false), isTrue);
    });

    test('registered names become visible (case-insensitive)', () {
      DevPathFilter.registerSessionAllowedFileNames(['Dockerfile', '.gitignore']);
      expect(DevPathFilter.shouldExcludePath('/p/Dockerfile', isDirectory: false), isFalse);
      expect(DevPathFilter.shouldExcludePath('/p/dockerfile', isDirectory: false), isFalse);
      expect(DevPathFilter.shouldExcludePath('/p/.gitignore', isDirectory: false), isFalse);
    });

    test('parent segments always follow normal rules', () {
      DevPathFilter.registerSessionAllowedFileNames(['Dockerfile']);
      expect(DevPathFilter.shouldExcludePath('/p/.git/Dockerfile', isDirectory: false), isTrue);
      expect(DevPathFilter.shouldExcludePath('/p/node_modules/Dockerfile', isDirectory: false), isTrue);
    });

    test('directories are never allowlisted; .lock can never be registered', () {
      DevPathFilter.registerSessionAllowedFileNames(['.gitignore', 'pubspec.lock']);
      expect(DevPathFilter.shouldExcludePath('/p/.gitignore', isDirectory: true), isTrue);
      expect(DevPathFilter.shouldExcludePath('/p/pubspec.lock', isDirectory: false), isTrue);
    });
  });

  group('snapshot read/write eligibility (WP7)', () {
    final s = _snapshotWithNames();

    test('read: extension, name and dot-name all eligible', () {
      expect(s.isReadEligibleRelativePath('lib/main.dart'), isTrue);
      expect(s.isReadEligibleRelativePath('lib/Dockerfile'), isTrue);
      expect(s.isReadEligibleRelativePath('lib/.gitignore'), isTrue);
      expect(s.isReadEligibleRelativePath('lib/README'), isFalse);
    });

    test('write: name eligible, dot-name never, unknown never', () {
      expect(s.isWriteEligibleRelativePath('lib/main.dart'), isTrue);
      expect(s.isWriteEligibleRelativePath('lib/Dockerfile'), isTrue);
      expect(s.isWriteEligibleRelativePath('lib/.gitignore'), isFalse);
      expect(s.isWriteEligibleRelativePath('lib/notes.txt'), isFalse);
    });
  });

  group('PlanHostScopeGuard - WP7 exact-name targets', () {
    final snap = _snapshotWithNames();

    test('allowlisted non-dot name is a valid task target', () async {
      final d = await PlanHostScopeGuard.inspectTargetPath(
        'lib/Dockerfile',
        projectRoot: '/p',
        configSnapshot: snap,
      );
      expect(d.isBlocked, isFalse);
    });

    test('allowlisted dot-name is blocked as read-only', () async {
      final d = await PlanHostScopeGuard.inspectTargetPath(
        'lib/.gitignore',
        projectRoot: '/p',
        configSnapshot: snap,
      );
      expect(d.isBlocked, isTrue);
      expect(d.reason.toLowerCase(), contains('read-only'));
    });

    test('non-allowlisted extensionless name stays blocked', () async {
      final d = await PlanHostScopeGuard.inspectTargetPath(
        'lib/Makefile',
        projectRoot: '/p',
        configSnapshot: snap,
      );
      expect(d.isBlocked, isTrue);
    });
  });
}

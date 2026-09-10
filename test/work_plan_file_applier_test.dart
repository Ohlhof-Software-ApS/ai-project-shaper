import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_file_applier.dart';
import 'package:flutter_test/flutter_test.dart';

ProjectConfigFolderPolicy _policy(String root, String rel, {bool readOnly = false}) {
  return ProjectConfigFolderPolicy(
    configName: 'default',
    configFilePath: '$root/.ai_shaper.json',
    projectRootPath: root,
    ownerProjectRootPath: root,
    folderRelPath: rel,
    folderAbsPath: '$root/$rel',
    isReadOnly: readOnly,
    effectiveAllowedFileExtensions: const {'.dart'},
    effectiveAdditionalAiInstructions: '',
    additionalAiInstructionsSourcePath: '',
    allowedFileExtensionsSourcePath: '',
  );
}

ProjectConfigSnapshot _snapshot(String root, {bool readOnlyOnly = false}) {
  return ProjectConfigSnapshot(
    configName: 'default',
    configFilePath: '$root/.ai_shaper.json',
    projectRootPath: root,
    effectiveRootPath: root,
    folderPolicies: [
      _policy(root, 'lib', readOnly: readOnlyOnly),
      _policy(root, 'ro', readOnly: true),
    ],
  );
}

GeneratedFile _file(String path, [String code = 'line1\nline2']) => GeneratedFile(fileName: path, code: code);

void main() {
  late Directory root;
  late String rootPath;
  late WorkPlanFileApplier applier;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wp_applier_');
    rootPath = root.path;

    await Directory('$rootPath/lib/sub').create(recursive: true);
    await Directory('$rootPath/ro').create(recursive: true);
    await File('$rootPath/lib/existing.dart').writeAsString('a\nb\nc');
    await File('$rootPath/lib/sub/dup.dart').writeAsString('x');
    await File('$rootPath/ro/readme.dart').writeAsString('ro');

    applier = WorkPlanFileApplier(_snapshot(rootPath));
  });

  tearDown(() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  group('constructor', () {
    test('refuses snapshots without writable scopes', () {
      expect(
        () => WorkPlanFileApplier(_snapshot(rootPath, readOnlyOnly: true)),
        throwsA(isA<ProjectConfigException>()),
      );
    });
  });

  group('inspect verdicts', () {
    test('existing file => replace with line counts', () async {
      final ins = await applier.inspect(_file('lib/existing.dart', 'new\ncode'));
      expect(ins.kind, FileApplyKind.replace);
      expect(ins.isApplicable, isTrue);
      expect(ins.normalizedRelPath, 'lib/existing.dart');
      expect(ins.existingLineCount, 3);
      expect(ins.newLineCount, 2);
      expect(ins.lineCountLabel, '3 → 2 lines');
      expect(ins.matchingScopeRelPath, 'lib');
    });

    test('unknown path without basename twin => create', () async {
      final ins = await applier.inspect(_file('lib/brand_new.dart'));
      expect(ins.kind, FileApplyKind.create);
      expect(ins.isApplicable, isTrue);
      expect(ins.suggestions, isEmpty);
      expect(ins.existingLineCount, isNull);
      expect(ins.lineCountLabel, '2 lines');
    });

    test('unknown path with same basename elsewhere => possiblePathMistake + suggestion', () async {
      final ins = await applier.inspect(_file('lib/other/existing.dart'));
      expect(ins.kind, FileApplyKind.possiblePathMistake);
      expect(ins.isApplicable, isFalse);
      expect(ins.suggestions, ['lib/existing.dart']);
      expect(ins.reason, contains('lib/existing.dart'));
    });

    test('basename index includes read-only scopes as hints', () async {
      final ins = await applier.inspect(_file('lib/readme.dart'));
      expect(ins.kind, FileApplyKind.possiblePathMistake);
      expect(ins.suggestions, ['ro/readme.dart']);
    });

    test('acceptAsNew turns a path-mistake candidate into create', () async {
      final ins = await applier.inspect(_file('lib/other/existing.dart'), acceptAsNew: true);
      expect(ins.kind, FileApplyKind.create);
      expect(ins.suggestions, ['lib/existing.dart']); // still shown, no longer blocking
    });

    test('retarget via override path inspects the new target', () async {
      final ins = await applier.inspect(_file('lib/other/existing.dart'), overridePath: 'lib/existing.dart');
      expect(ins.kind, FileApplyKind.replace);
      expect(ins.requestedPath, 'lib/existing.dart');
      expect(ins.file.fileName, 'lib/other/existing.dart'); // original key preserved
    });

    test('read-only scope => blocked with READ-ONLY reason', () async {
      final ins = await applier.inspect(_file('ro/readme.dart'));
      expect(ins.kind, FileApplyKind.blocked);
      expect(ins.reason, contains('READ-ONLY'));
      expect(ins.normalizedRelPath, 'ro/readme.dart');
    });

    test('disallowed extension => blocked', () async {
      final ins = await applier.inspect(_file('lib/notes.txt'));
      expect(ins.kind, FileApplyKind.blocked);
      expect(ins.reason.toLowerCase(), contains('not allowed'));
    });

    test('dot-named file => blocked as read-only context', () async {
      final ins = await applier.inspect(_file('lib/.env'));
      expect(ins.kind, FileApplyKind.blocked);
      expect(ins.reason, contains('Dot-named'));
    });

    test('traversal, absolute-outside, bare and empty paths => blocked', () async {
      for (final raw in ['lib/../etc.dart', '/etc/passwd.dart', 'main.dart', '', 'lib/']) {
        final ins = await applier.inspect(_file(raw));
        expect(ins.kind, FileApplyKind.blocked, reason: 'expected "$raw" to be blocked');
        expect(ins.isApplicable, isFalse);
      }
    });

    test('target that is a directory => blocked', () async {
      final ins = await applier.inspect(_file('lib/sub'));
      expect(ins.kind, FileApplyKind.blocked);
    });

    test('inspectAll honours overrides and acceptAsNew per original fileName', () async {
      final files = [
        _file('lib/existing.dart'),
        _file('lib/other/existing.dart'),
        _file('lib/x/dup.dart'),
      ];

      final list = await applier.inspectAll(
        files,
        pathOverrides: {'lib/other/existing.dart': 'lib/existing.dart'},
        acceptAsNew: {'lib/x/dup.dart'},
      );

      expect(list.length, 3);
      expect(list[0].kind, FileApplyKind.replace);
      expect(list[1].kind, FileApplyKind.replace);
      expect(list[1].normalizedRelPath, 'lib/existing.dart');
      expect(list[2].kind, FileApplyKind.create);
    });
  });

  group('apply', () {
    test('writes applicable files, reports skipped ones, never writes blocked', () async {
      final inspections = await applier.inspectAll([
        _file('lib/existing.dart', 'replaced'),
        _file('lib/new_dir/created.dart', 'created'),
        _file('ro/readme.dart', 'must not be written'),
        _file('lib/notes.txt', 'nope'),
      ]);

      final report = await applier.apply(inspections);

      expect(report.writtenCount, 2);
      expect(report.replacedCount, 1);
      expect(report.createdCount, 1);
      expect(report.skipped.length, 2);
      expect(report.wroteAnything, isTrue);
      expect(report.hasSkipped, isTrue);

      expect(await File('$rootPath/lib/existing.dart').readAsString(), 'replaced');
      expect(await File('$rootPath/lib/new_dir/created.dart').readAsString(), 'created');
      expect(await File('$rootPath/ro/readme.dart').readAsString(), 'ro');
      expect(await File('$rootPath/lib/notes.txt').exists(), isFalse);

      final md = report.toMarkdown();
      expect(md, contains('[new] lib/new_dir/created.dart'));
      expect(md, contains('ro/readme.dart'));
    });

    test('inspectAndApplyAll skips path-mistake candidates instead of creating them', () async {
      final report = await applier.inspectAndApplyAll([
        _file('lib/other/existing.dart', 'suspicious'),
        _file('lib/ok.dart', 'fine'),
      ]);

      expect(report.writtenCount, 1);
      expect(report.skipped.single.requestedPath, 'lib/other/existing.dart');
      expect(report.skipped.single.reason, contains('path mistake?'));
      expect(await File('$rootPath/lib/other/existing.dart').exists(), isFalse);
      expect(await File('$rootPath/lib/ok.dart').readAsString(), 'fine');
    });

    test('apply with nothing applicable writes nothing', () async {
      final inspections = await applier.inspectAll([_file('ro/readme.dart')]);
      final report = await applier.apply(inspections);
      expect(report.wroteAnything, isFalse);
      expect(report.skipped.length, 1);
    });
  });
}

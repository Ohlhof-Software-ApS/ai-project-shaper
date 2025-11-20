import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';

void main() {
  group('TaskApplicator path behavior in Flutter-like project', () {
    late Directory tmpRoot;

    setUp(() async {
      tmpRoot = await Directory.systemTemp.createTemp('task_applicator_test_');

      // Create minimal Flutter-ish structure
      await File('${tmpRoot.path}/pubspec.yaml').writeAsString('name: task_applicator_test');

      final libDir = Directory('${tmpRoot.path}/lib');
      await libDir.create(recursive: true);
      await File('${libDir.path}/foo.dart').writeAsString('void main() {}');

      final assetsFile = File('${tmpRoot.path}/assets/ui/button.png');
      await assetsFile.parent.create(recursive: true);
      await assetsFile.writeAsString('image placeholder');

      // Create typical dev / metadata folders that must be ignored
      final buildFile = File('${tmpRoot.path}/build/ignore_me.txt');
      await buildFile.parent.create(recursive: true);
      await buildFile.writeAsString('should not be touched');

      final dartToolFile = File('${tmpRoot.path}/.dart_tool/ignore_me.txt');
      await dartToolFile.parent.create(recursive: true);
      await dartToolFile.writeAsString('should not be touched');
    });

    tearDown(() async {
      if (await tmpRoot.exists()) {
        await tmpRoot.delete(recursive: true);
      }
    });

    test('existing Dart file: appends TODO to lib/foo.dart without creating lib/lib/foo.dart', () async {
      final report = await TaskApplicator.apply(
        tasks: const ['do something'],
        fileNames: const ['lib/foo.dart'],
        rootPath: tmpRoot.path,
      );

      final fooFile = File('${tmpRoot.path}/lib/foo.dart');
      expect(await fooFile.exists(), isTrue);

      final content = await fooFile.readAsString();
      expect(content.contains('//TODO do something'), isTrue);

      // Ensure no duplicated lib/lib/... was created
      final libLibDir = Directory('${tmpRoot.path}/lib/lib');
      expect(await libLibDir.exists(), isFalse);

      expect(report.appliedCount, 1);
      expect(report.createdFiles, isEmpty);
      expect(report.failures, isEmpty);
      expect(report.tasksPerFile.length, 1);
      expect(report.tasksPerFile.keys.first, fooFile.path);
    });

    test('existing asset file: appends TODO in assets/ui/button.png without creating lib/assets or src/assets',
        () async {
      final report = await TaskApplicator.apply(
        tasks: const ['describe asset work'],
        fileNames: const ['assets/ui/button.png'],
        rootPath: tmpRoot.path,
      );

      final assetFile = File('${tmpRoot.path}/assets/ui/button.png');
      expect(await assetFile.exists(), isTrue);
      final content = await assetFile.readAsString();
      expect(content.contains('//TODO describe asset work'), isTrue);

      // Ensure no wrongly prefixed asset folders exist
      expect(await Directory('${tmpRoot.path}/lib/assets').exists(), isFalse);
      expect(await Directory('${tmpRoot.path}/src/assets').exists(), isFalse);

      expect(report.appliedCount, 1);
      expect(report.createdFiles, isEmpty);
      expect(report.failures, isEmpty);
      expect(report.tasksPerFile.length, 1);
      expect(report.tasksPerFile.keys.first, assetFile.path);
    });

    test('root config file: appends TODO in pubspec.yaml at root without creating lib/pubspec.yaml or src/pubspec.yaml',
        () async {
      final report = await TaskApplicator.apply(
        tasks: const ['update dependencies'],
        fileNames: const ['pubspec.yaml'],
        rootPath: tmpRoot.path,
      );

      final pubspec = File('${tmpRoot.path}/pubspec.yaml');
      expect(await pubspec.exists(), isTrue);
      final content = await pubspec.readAsString();
      expect(content.contains('//TODO update dependencies'), isTrue);

      expect(await File('${tmpRoot.path}/lib/pubspec.yaml').exists(), isFalse);
      expect(await File('${tmpRoot.path}/src/pubspec.yaml').exists(), isFalse);

      expect(report.appliedCount, 1);
      expect(report.createdFiles, isEmpty);
      expect(report.failures, isEmpty);
      expect(report.tasksPerFile.length, 1);
      expect(report.tasksPerFile.keys.first, pubspec.path);
    });

    test('DevPathFilter excludes dev/metadata folders from consideration', () async {
      // Sanity-check DevPathFilter behavior used by TaskApplicator
      expect(
        DevPathFilter.shouldExcludePath('${tmpRoot.path}/build/ignore_me.txt', isDirectory: false),
        isTrue,
      );
      expect(
        DevPathFilter.shouldExcludePath('${tmpRoot.path}/.dart_tool/ignore_me.txt', isDirectory: false),
        isTrue,
      );
    });
  });
}
//TODO Implement proper integration tests for `TaskApplicator` path resolution under `test/task_applicator_path_test.dart`, based on the logic already present in `lib/test/task_applicator_path_test.dart`. Implementation details: - Create a Dart test file at `test/task_applicator_path_test.dart` with imports: ```dart import 'dart:io'; import 'package:flutter_test/flutter_test.dart'; import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart'; import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart'; ``` - In a `group('TaskApplicator path behavior in Flutter-like project', ...)`, set up a temporary project root using `Directory.systemTemp.createTemp()` in `setUp()`. Within that root: - Write a minimal `pubspec.yaml`. - Create `lib/foo.dart` with dummy contents (`void main() {}`) so it exists. - Create `assets/ui/button.png` (text placeholder is fine). - Create `build/` and `.dart_tool/` subtrees with dummy files to verify they are ignored. - Port over and run the following test cases (one test each): 1. *Existing Dart file*: call `TaskApplicator.apply` with `tasks: ['do something']`, `fileNames: ['lib/foo.dart']`, `rootPath: tmpRoot.path`. Assert: - `<tmpRoot>/lib/foo.dart` exists and contains a `//TODO do something` line. - No `<tmpRoot>/lib/lib/foo.dart` directory or file exists (no duplicated `lib/`). - The returned `TaskApplyReport` shows `appliedCount == 1`, empty `createdFiles`/`failures`, and exactly one `tasksPerFile` entry keyed by the absolute path of `lib/foo.dart`. 2. *Existing asset file*: call `TaskApplicator.apply` with `fileNames: ['assets/ui/button.png']`. Assert: - `<tmpRoot>/assets/ui/button.png` contains the appended `//TODO describe asset work`. - No `<tmpRoot>/lib/assets` or `<tmpRoot>/src/assets` directories exist. 3. *Root config (`pubspec.yaml`)*: call `TaskApplicator.apply` with `fileNames: ['pubspec.yaml']`. Assert: - `<tmpRoot>/pubspec.yaml` is modified with `//TODO update dependencies`. - No `<tmpRoot>/lib/pubspec.yaml` or `<tmpRoot>/src/pubspec.yaml` exists. 4. *DevPathFilter sanity check*: assert that `DevPathFilter.shouldExcludePath` returns true for paths under `build/` and `.dart_tool/` created in `setUp`, confirming they are excluded from candidate search. - Clean up the temporary directory in `tearDown()`. - Optionally remove or comment out `lib/test/task_applicator_path_test.dart` once the `test/` version is in place, to avoid redundant maintenance. - Run `flutter test` and ensure this file runs and passes.

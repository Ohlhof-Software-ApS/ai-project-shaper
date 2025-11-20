import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';

void main() {
  group('TaskApplicator path behavior in Flutter-like project', () {
    late Directory tmpRoot;

    setUp(() async {
      tmpRoot = await Directory.systemTemp.createTemp('task_applicator_test_');

      // Minimal Flutter-ish structure
      await File('${tmpRoot.path}/pubspec.yaml').writeAsString('name: task_applicator_test');

      final libDir = Directory('${tmpRoot.path}/lib');
      await libDir.create(recursive: true);
      await File('${libDir.path}/foo.dart').writeAsString('void main() {}');

      final assetsFile = File('${tmpRoot.path}/assets/ui/button.png');
      await assetsFile.parent.create(recursive: true);
      await assetsFile.writeAsString('image placeholder');

      // Dev / metadata folders that must be ignored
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

      // Ensure no duplicated lib/lib/... was created (directory or file)
      final libLibDir = Directory('${tmpRoot.path}/lib/lib');
      expect(await libLibDir.exists(), isFalse);

      // Also make sure no path under lib contains a duplicated /lib/lib/ segment
      await for (final entity in Directory('${tmpRoot.path}/lib').list(recursive: true)) {
        final norm = entity.path.replaceAll('\\', '/');
        expect(norm.contains('/lib/lib/'), isFalse);
      }

      expect(report.appliedCount, 1);
      expect(report.createdFiles, isEmpty);
      expect(report.failures, isEmpty);
      expect(report.tasksPerFile.length, 1);
      expect(report.tasksPerFile.keys.first, fooFile.path);
      expect(report.tasksPerFile[fooFile.path], contains('do something'));
    });

    test(
        'existing asset file: appends TODO in assets/ui/button.png without creating lib/assets or src/assets',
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
      expect(report.tasksPerFile[assetFile.path], contains('describe asset work'));
    });

    test(
        'root config file: appends TODO in pubspec.yaml at root without creating lib/pubspec.yaml or src/pubspec.yaml',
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
      expect(report.tasksPerFile[pubspec.path], contains('update dependencies'));
    });

    test('TaskApplicator does not record tasks for dev/metadata paths', () async {
      // Create dev-only files that share basenames with requested fileNames.
      final devCache = File('${tmpRoot.path}/.dart_tool/some_cache.dart');
      await devCache.parent.create(recursive: true);
      await devCache.writeAsString('dev only');

      final buildGen = File('${tmpRoot.path}/build/generated.dart');
      await buildGen.parent.create(recursive: true);
      await buildGen.writeAsString('dev only');

      final report = await TaskApplicator.apply(
        tasks: const ['dev task 1', 'dev task 2'],
        fileNames: const ['some_cache.dart', 'generated.dart'],
        rootPath: tmpRoot.path,
      );

      // Ensure no tasks were applied into .dart_tool or build locations.
      for (final path in report.tasksPerFile.keys) {
        final norm = path.replaceAll('\\', '/');
        expect(norm.contains('/.dart_tool/'), isFalse,
            reason: 'Tasks must not be applied under .dart_tool');
        expect(norm.contains('/build/'), isFalse,
            reason: 'Tasks must not be applied under build');
      }

      // Optionally check that new files, if any, live outside dev folders.
      for (final created in report.createdFiles) {
        final norm = created.replaceAll('\\', '/');
        expect(norm.contains('/.dart_tool/'), isFalse);
        expect(norm.contains('/build/'), isFalse);
      }
    });

    test('DevPathFilter excludes dev/metadata folders from consideration', () async {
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

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_path_resolver.dart';

void main() {
  group('JobPathResolver – Flutter project path resolution', () {
    late Directory tmpRoot;
    late JobPathResolver resolver;

    setUp(() async {
      tmpRoot = await Directory.systemTemp.createTemp('job_result_viewer_resolver_');

      // Simulate a minimal Flutter project structure
      await File('${tmpRoot.path}/pubspec.yaml').writeAsString('name: job_viewer_test');

      final libDir = Directory('${tmpRoot.path}/lib/feature');
      await libDir.create(recursive: true);
      await File('${tmpRoot.path}/lib/foo.dart').writeAsString('// foo');
      await File('${tmpRoot.path}/lib/feature/widget.dart').writeAsString('// widget');

      final assetFile = File('${tmpRoot.path}/assets/ui/button.png');
      await assetFile.parent.create(recursive: true);
      await assetFile.writeAsString('image placeholder');

      resolver = JobPathResolver(tmpRoot.path);
    });

    tearDown(() async {
      if (await tmpRoot.exists()) {
        await tmpRoot.delete(recursive: true);
      }
    });

    test('locateFilePathSmart for explicit lib/foo.dart', () async {
      final result = await resolver.locateFilePathSmart('lib/foo.dart');
      expect(result, '${tmpRoot.path}/lib/foo.dart');
    });

    test('locateFilePathSmart for feature/widget.dart normalizes to lib/feature/widget.dart', () async {
      final result = await resolver.locateFilePathSmart('feature/widget.dart');
      expect(result, '${tmpRoot.path}/lib/feature/widget.dart');
    });

    test('locateFilePathSmart for absolute path under project returns same absolute path', () async {
      final abs = '${tmpRoot.path}/lib/feature/widget.dart';
      final result = await resolver.locateFilePathSmart(abs);
      expect(result, abs);
    });

    test('locateFilePathSmart for assets/ui/button.png stays under assets/', () async {
      final result = await resolver.locateFilePathSmart('assets/ui/button.png');
      expect(result, '${tmpRoot.path}/assets/ui/button.png');
    });

    test('locateFilePathSmart for pubspec.yaml stays at project root', () async {
      final result = await resolver.locateFilePathSmart('pubspec.yaml');
      expect(result, '${tmpRoot.path}/pubspec.yaml');
    });

    test('absPath applies project-aware rules for root file', () {
      final abs = resolver.absPath('pubspec.yaml');
      expect(abs, '${tmpRoot.path}/pubspec.yaml');
    });

    test('absPath applies project-aware rules for assets path', () {
      final abs = resolver.absPath('assets/ui/button.png');
      expect(abs, '${tmpRoot.path}/assets/ui/button.png');
    });

    test('absPath prefixes bare Dart path with lib/', () {
      final abs = resolver.absPath('feature/widget.dart');
      expect(abs, '${tmpRoot.path}/lib/feature/widget.dart');
    });
  });
}

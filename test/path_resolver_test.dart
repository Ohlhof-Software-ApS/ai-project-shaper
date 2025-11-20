import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';

void main() {
  group('PersistantFileHelper.resolveForTest – Flutter project', () {
    late Directory flutterRoot;

    setUp(() async {
      flutterRoot = await Directory.systemTemp.createTemp('flutter_project_');
      // Minimal Flutter-ish structure
      await File('${flutterRoot.path}/pubspec.yaml').writeAsString('name: test_app');
      await Directory('${flutterRoot.path}/lib').create(recursive: true);
      await Directory('${flutterRoot.path}/assets/images').create(recursive: true);
      await Directory('${flutterRoot.path}/test').create(recursive: true);
    });

    tearDown(() async {
      if (await flutterRoot.exists()) {
        await flutterRoot.delete(recursive: true);
      }
    });

    test('keeps pubspec.yaml at project root', () {
      final rel = PersistantFileHelper.resolveForTest('pubspec.yaml', flutterRoot.path);
      expect(rel, 'pubspec.yaml');
    });

    test('keeps assets/* paths under assets/', () {
      final rel = PersistantFileHelper.resolveForTest('assets/images/logo.png', flutterRoot.path);
      expect(rel, 'assets/images/logo.png');
    });

    test('maps bare Dart path into lib/', () {
      final rel = PersistantFileHelper.resolveForTest('feature/widget.dart', flutterRoot.path);
      expect(rel, 'lib/feature/widget.dart');
    });

    test('strips absolute project/lib prefix', () {
      final abs = '${flutterRoot.path}/lib/feature/widget.dart';
      final rel = PersistantFileHelper.resolveForTest(abs, flutterRoot.path);
      expect(rel, 'lib/feature/widget.dart');
    });

    test('dedupes leading lib/lib segments', () {
      final rel = PersistantFileHelper.resolveForTest('lib/lib/feature/foo.dart', flutterRoot.path);
      expect(rel, 'lib/feature/foo.dart');
    });
  });

  group('PersistantFileHelper.resolveForTest – Web React/Tailwind project', () {
    late Directory webRoot;

    setUp(() async {
      webRoot = await Directory.systemTemp.createTemp('web_project_');
      await File('${webRoot.path}/package.json').writeAsString('{"name":"web_app"}');
      await Directory('${webRoot.path}/src/components').create(recursive: true);
      await Directory('${webRoot.path}/public').create(recursive: true);
      await Directory('${webRoot.path}/assets').create(recursive: true);
    });

    tearDown(() async {
      if (await webRoot.exists()) {
        await webRoot.delete(recursive: true);
      }
    });

    test('keeps package.json at project root', () {
      final rel = PersistantFileHelper.resolveForTest('package.json', webRoot.path);
      expect(rel, 'package.json');
    });

    test('keeps tailwind.config.js at project root', () {
      final rel = PersistantFileHelper.resolveForTest('tailwind.config.js', webRoot.path);
      expect(rel, 'tailwind.config.js');
    });

    test('keeps src/components/Button.tsx as-is', () {
      final rel = PersistantFileHelper.resolveForTest('src/components/Button.tsx', webRoot.path);
      expect(rel, 'src/components/Button.tsx');
    });

    test('strips absolute root/src prefix', () {
      final abs = '${webRoot.path}/src/components/Button.tsx';
      final rel = PersistantFileHelper.resolveForTest(abs, webRoot.path);
      expect(rel, 'src/components/Button.tsx');
    });
  });

  group('PersistantFileHelper.dedupeLeadingSegments', () {
    test('collapses simple lib/lib prefix', () {
      final out = PersistantFileHelper.dedupeLeadingSegments(
        'lib/lib/feature/foo.dart',
        const ['lib', 'src'],
      );
      expect(out, 'lib/feature/foo.dart');
    });

    test('collapses simple src/src prefix', () {
      final out = PersistantFileHelper.dedupeLeadingSegments(
        'src/src/lib/src/foo.dart',
        const ['lib', 'src'],
      );
      // Leading src/src should collapse to src
      expect(out, 'src/lib/src/foo.dart');
    });

    test('handles mixed lib/src/lib/src head', () {
      final out = PersistantFileHelper.dedupeLeadingSegments(
        'lib/src/lib/src/foo.dart',
        const ['lib', 'src'],
      );
      // Implementation keeps first lib and src and drops redundant ones.
      expect(out, 'lib/src/foo.dart');
    });
  });
}

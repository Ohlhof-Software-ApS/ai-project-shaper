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
//TODO Create a proper Dart test file at `test/path_resolver_test.dart` that mirrors the existing resolver tests currently located in `lib/test/path_resolver_test.dart`, then remove or thin the `lib/test` copy so only the `test/` version is authoritative. Implementation details: - Copy the contents of `lib/test/path_resolver_test.dart` into a new file `test/path_resolver_test.dart` and fix imports to use the package import for `PersistantFileHelper`: ```dart import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart'; ``` - Keep the structure of the groups: - Flutter project behavior (creating a temp project root with `pubspec.yaml`, `lib/`, `assets/`, `test/`). - Web React/Tailwind behavior (temp root with `package.json`, `src/`, `public/`, `assets/`). - `dedupeLeadingSegments` unit tests. - Ensure the tests call `PersistantFileHelper.resolveForTest` and `PersistantFileHelper.dedupeLeadingSegments` exactly as in the lib version. - Delete or comment out the old `lib/test/path_resolver_test.dart` to avoid confusion, or turn it into a very small forwarder that just references the real test file via comments. - Run `flutter test` and confirm the new test file is discovered and passes on CI/local.
//TODO Create a proper Dart test file at `test/path_resolver_test.dart` that mirrors and supersedes the existing resolver tests in `lib/test/path_resolver_test.dart`, then deprecate the lib-side copy. Implementation details: - Copy the contents of `lib/test/path_resolver_test.dart` into a new file `test/path_resolver_test.dart`. - Adjust imports to use package imports rather than `lib/test` relative imports, e.g.: ```dart import 'dart:io'; import 'package:flutter_test/flutter_test.dart'; import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart'; ``` - Keep the existing test groups and semantics: - Flutter project behavior: create a temp directory with `pubspec.yaml`, `lib/`, `assets/`, `test/`. Assert that `resolveForTest` and `dedupeLeadingSegments` behave as currently specified: `pubspec.yaml` at root, `assets/images/logo.png` under `assets/`, `.dart` paths into `lib/`, dedupe of `lib/lib/...`. - Web React/Tailwind behavior: temp project with `package.json`, `src/`, `public/`, `assets/`. Assert that `package.json` and `tailwind.config.js` remain at root and that `src/components/Button.tsx` and its absolute variant normalize to `src/components/Button.tsx`. - `dedupeLeadingSegments` edge cases (lib/lib, src/src, lib/src/lib/src). - Ensure that the helper calls are: ```dart PersistantFileHelper.resolveForTest(rawPath, projectRoot); PersistantFileHelper.dedupeLeadingSegments(input, ['lib','src']); ``` - Once the test in `test/path_resolver_test.dart` passes, either delete `lib/test/path_resolver_test.dart` or reduce it to a short comment pointing developers to the canonical test under `test/` to avoid confusion. - Run `flutter test` to confirm these tests are picked up and succeed in the standard test run.

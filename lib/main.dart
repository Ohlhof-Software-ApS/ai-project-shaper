import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/code_assistant_page.dart';
import 'package:flutter/material.dart';

void main() {
  final keyIsUnknown = kOpenAiApiKey.contains(kUnknown);
  print('key is know: ${!keyIsUnknown}');
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Project Shaper',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: AiCodeAssistantPage(),
    );
  }
}
//TODO Implement the integration tests for `TaskApplicator` path behavior as a real test file under `test/task_applicator_path_test.dart` based on the TODO spec currently in `lib/test/task_applicator_path_test.dart`. Implementation details: - Import the relevant classes: ```dart import 'dart:io'; import 'package:flutter_test/flutter_test.dart'; import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart'; import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart'; ``` - In each test, create a temporary Flutter-like project structure using `Directory.systemTemp.createTemp()`: - Create `<tmp>/pubspec.yaml` with minimal YAML. - Create `<tmp>/lib/foo.dart` containing a small stub (e.g., `void main() {}`). - Create `<tmp>/assets/ui/button.png` as a small text file (content doesn’t matter; it’s treated as text for TODOs in this harness). - Test case 1 – existing Dart file: - Call `TaskApplicator.apply(tasks: ['do something'], fileNames: ['lib/foo.dart'], rootPath: tmpRoot.path)`. - Assert that `<tmp>/lib/foo.dart` exists and that it contains a `//TODO do something` line. - Assert that no `lib/lib/foo.dart` (or other duplicated lib segments) exists by scanning `<tmp>/lib` recursively. - Test case 2 – existing asset file: - Call `TaskApplicator.apply(tasks: ['describe asset work'], fileNames: ['assets/ui/button.png'], rootPath: tmpRoot.path)`. - Assert that `<tmp>/assets/ui/button.png` exists and now contains a `//TODO describe asset work` line. - Assert that no `<tmp>/lib/assets` or `<tmp>/src/assets` directories were created. - Test case 3 – root config (`pubspec.yaml`): - Call `TaskApplicator.apply(tasks: ['update dependencies'], fileNames: ['pubspec.yaml'], rootPath: tmpRoot.path)`. - Assert that `<tmp>/pubspec.yaml` contains `//TODO update dependencies` and that neither `<tmp>/lib/pubspec.yaml` nor `<tmp>/src/pubspec.yaml` have been created. - Optionally create a `.dart_tool` or `build` directory under `<tmp>` with fake files, call `TaskApplicator.apply`, and assert that `TaskApplyReport.tasksPerFile` never contains entries under those dev paths, confirming `DevPathFilter` is being honored. - Clean up the temp directories in `tearDown`. - Run `flutter test` to validate that these tests pass and cover the acceptance criteria around `TaskApplicator.apply` not creating duplicates or misplacing files.
//TODO Implement logic-level tests for JobResultViewer’s path resolution used by the “Add TODO to file” action, in a new `test/job_result_viewer_path_test.dart`. Implementation details: - To avoid pumping the whole widget tree, factor the core path resolution logic out of `JobResultViewer` into a small utility you can import in tests: - Create `lib/modules/code_assistant_page/utils/job_path_resolver.dart` with a class like: ```dart class JobPathResolver { final String projectRoot; JobPathResolver(this.projectRoot); Future<String?> locateFilePathSmart(String proposed) async { /* move logic from _locateFilePathSmart */ } String absPath(String relative) { /* move logic from _absPath */ } } ``` - Internally, delegate to `PersistantFileHelper.resolveProjectPath` and reuse `_searchByFileName`-style scanning with `DevPathFilter`. - Update `JobResultViewer` to use `JobPathResolver` instead of having its own `_locateFilePathSmart` / `_absPath` logic; the behavior should remain identical. - In `test/job_result_viewer_path_test.dart`, create a temporary Flutter-like project root like in the TaskApplicator tests with: - `pubspec.yaml` at root. - `lib/foo.dart`. - `lib/feature/widget.dart`. - `assets/ui/button.png`. - Instantiate `JobPathResolver(tmpRoot.path)` and assert: - `locateFilePathSmart('lib/foo.dart')` returns `<tmp>/lib/foo.dart`. - `locateFilePathSmart('feature/widget.dart')` returns `<tmp>/lib/feature/widget.dart` (verifies `lib/` defaulting). - `locateFilePathSmart('$tmpRoot/lib/feature/widget.dart')` returns the absolute path under `lib/feature/widget.dart` (absolute → relative normalization). - `locateFilePathSmart('assets/ui/button.png')` returns `<tmp>/assets/ui/button.png`. - `locateFilePathSmart('pubspec.yaml')` returns `<tmp>/pubspec.yaml`. - Also test `absPath` directly: - `absPath('pubspec.yaml')` → `<tmp>/pubspec.yaml`. - `absPath('assets/ui/button.png')` → `<tmp>/assets/ui/button.png`. - Optionally, add a test that passes `feature/widget.dart` to `absPath` and confirms it becomes `<tmp>/lib/feature/widget.dart`, ensuring the same `lib/` normalization used by TaskApplicator. - Run `flutter test` to make sure the new tests run successfully and effectively cover the JobResultViewer path resolution acceptance criteria.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/screenshot_review_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart';

/// Orchestrates the QA flow: Review Tests -> Implement Tests -> Run Tests (with Visusal Checks) -> Summarize.
class QaWorkflowOrchestrator {
  final AiCodeJobManager manager;
  final AiDataSource aiDataSource;
  final String rootPath;

  QaWorkflowOrchestrator(
      {required this.manager, required this.aiDataSource, required this.rootPath});

  Future<void> runQaFlow(GenerationJob parentJob) async {
    // 1. Initial Review: Check test coverage and quality vs code
    await _runTestReviewPhase(parentJob);

    // 2. Setup Driver: Ensure the special integration driver exists
    await _ensureTestDriverExists();

    // 3. Execution Phase: Run tests and intercept screenshots
    final log = await _runTestsAndReviewScreenshots(parentJob);

    // 4. Summarize Phase
    await _summarizeResults(parentJob, log);
  }

  Future<void> _runTestReviewPhase(GenerationJob parentJob) async {
    // Load config to get QA instructions
    await ProjectConfigProvider.setCurrentForRoot(rootPath);
    final qaInstructions = ProjectConfigProvider.currentQaInstructions.join('\n');
    final projectSnapshot =
        await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: rootPath);

    // We also need to read the 'test' and 'integration_test' folders explicitly as snapshot builder might skip them if not 'core'
    // Let's assume snapshot builder covers lib. We append test files.
    final testSnapshot = await _buildTestFolderSnapshot(rootPath);
    final fullContext = '$projectSnapshot\n\n// TESTS SNAPSHOT\n$testSnapshot';

    final reviewJob = manager.startJob(
      type: JobType.review,
      prompt: 'Review existing tests against code and QA instructions.',
      generator: (_) async {
        return aiDataSource.reviewTests(fullContext, qaInstructions);
      },
      basePathSnapshot: rootPath,
      titleSuffix: 'qa review',
      parentId: parentJob.id,
      groupId: parentJob.id,
    );

    await _waitForCompletion(reviewJob);

    if (reviewJob.status == JobStatus.success && reviewJob.result is CodePlanResult) {
      final plan = reviewJob.result as CodePlanResult;
      if (plan.tasks.isNotEmpty) {
        // Apply tasks to files
        await TaskApplicator.apply(
            tasks: plan.tasks, fileNames: plan.fileNameToAddTheTaskTo, rootPath: rootPath);

        // Run Implementation of tests (similar to 'update' but tailored for tests)
        // We pass the updated test snapshot + the tasks as context is embedded in the files now
        final updatedTestSnapshot = await _buildTestFolderSnapshot(rootPath);
        // Actually, we should just read the specific files modified, but a full snapshot is safer for context.
        final implJob = manager.startJob(
          type: JobType.update,
          prompt: 'Implement test updates based on TODOs.',
          generator: (p) async {
            return aiDataSource.implementTests(updatedTestSnapshot);
          },
          basePathSnapshot: rootPath,
          titleSuffix: 'qa implement',
          parentId: parentJob.id,
          groupId: parentJob.id,
        );
        await _waitForCompletion(implJob);
      }
    }
  }

  Future<void> _ensureTestDriverExists() async {
    final driverDir = Directory('$rootPath/test_driver');
    if (!await driverDir.exists()) {
      await driverDir.create(recursive: true);
    }
    final driverFile = File('$rootPath/test_driver/ai_shaper_driver.dart');
    // Always overwrite to ensure it has the correct logic
    await driverFile.writeAsString(_aiShaperDriverContent);
  }

  Future<String> _runTestsAndReviewScreenshots(GenerationJob parentJob) async {
    // We will run 'flutter drive' targeting all files in integration_test.
    // For simplicity, let's assume we find one main entry point or iterate.
    // A common pattern is integration_test/app_test.dart. Let's look for it.

    // Find integration tests
    final integrationDir = Directory('$rootPath/integration_test');
    if (!await integrationDir.exists()) {
      return 'No integration_test folder found. Skipped execution phase.';
    }

    final testFiles = await integrationDir
        .list()
        .where((e) => e.path.endsWith('_test.dart'))
        .toList();

    if (testFiles.isEmpty) {
      return 'No integration tests found ending in _test.dart.';
    }

    final logBuffer = StringBuffer();
    logBuffer.writeln('QA Execution Log started at ${DateTime.now()}\n');

    // We'll run them one by one or create a test suite. Running one by one is safer for isolation.
    for (final testFile in testFiles) {
      final testName = testFile.path.split('/').last;
      logBuffer.writeln('Running test: $testName');

      // Setup screenshot folder for this run
      final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
      final screenshotDirName = 'qa_$ts';
      // We don't need to pass this to the driver via args easily without complex setup,
      // but the driver content below uses a fixed pattern or we can try to pass via env vars if needed.
      // For simplicity, the driver below handles saving to a folder relative to project.

      final process = await Process.start(
        'flutter',
        [
          'drive',
          '--driver=test_driver/ai_shaper_driver.dart',
          '--target=${testFile.path}',
          // '--keep-app-running', // optional
        ],
        workingDirectory: rootPath,
        runInShell: true,
      );

      // Listen to stdout for AI_SHAPER_SCREENSHOT
      final stdoutSub = process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) async {
        // Capture logs for summary
        print('[QA-Driver] $line'); // Echo to console
        logBuffer.writeln(line);

        if (line.contains('AI_SHAPER_SCREENSHOT:')) {
          final jsonPart = line.substring(line.indexOf('AI_SHAPER_SCREENSHOT:') + 21);
          try {
            final data = jsonDecode(jsonPart);
            final relativePath = data['path'];
            final args = data['args'];
            
            // Determine full path. The driver writes relative to project root usually.
            final fullPath = '$rootPath/$relativePath';
            final file = File(fullPath);
            
            if (await file.exists()) {
              final bytes = await file.readAsBytes();
              final b64 = base64Encode(bytes);

              // Run review job (synchronously blocking the stream listener effectively, but process continues running)
              // Ideally we might want to pause the test? Integration tests run independently.
              // We just process it as it comes.
              
              await _processScreenshotReview(parentJob, b64, args, relativePath, logBuffer);
            } else {
              logBuffer.writeln('Error: Screenshot file not found at $fullPath');
            }
          } catch (e) {
            logBuffer.writeln('Error parsing screenshot msg: $e');
          }
        }
      });

      final stderrSub = process.stderr.transform(utf8.decoder).listen((data) {
         print('[QA-Driver-Err] $data');
         logBuffer.writeln('[STDERR] $data');
      });

      final exitCode = await process.exitCode;
      logBuffer.writeln('Test $testName finished with exit code $exitCode\n');
      
      await stdoutSub.cancel();
      await stderrSub.cancel();
    }

    return logBuffer.toString();
  }

  Future<void> _processScreenshotReview(GenerationJob parentJob, String b64, String args, String path, StringBuffer log) async {
    final job = manager.startJob(
      type: JobType.visualReview, // Reusing existing visual review type or create a specific one if needed. Let's use generic imageRate behavior but via proper method.
      prompt: 'Reviewing screenshot: $path', 
      generator: (_) async {
        return aiDataSource.reviewScreenshot(b64, args);
      },
      basePathSnapshot: rootPath,
      titleSuffix: 'screen check',
      parentId: parentJob.id,
      groupId: parentJob.id,
    );
    
    await _waitForCompletion(job);

    if (job.status == JobStatus.success && job.result is ScreenshotReviewResult) {
      final res = job.result as ScreenshotReviewResult;
      log.writeln('\n--- Screenshot Review: $path ---');
      log.writeln('Score: ${res.score}');
      log.writeln('Passed: ${res.passed}');
      log.writeln('Summary: ${res.summary}');
      log.writeln('----------------------------------\n');
    } else {
      log.writeln('Screenshot review failed for $path');
    }
  }

  Future<void> _summarizeResults(GenerationJob parentJob, String log) async {
    manager.startJob(
      type: JobType.generic, // or create a specific summary type
      prompt: 'Summarize QA Session',
      generator: (_) async {
        return aiDataSource.summarizeQa(log);
      },
      basePathSnapshot: rootPath,
      titleSuffix: 'qa report',
      parentId: parentJob.id,
      groupId: parentJob.id,
    );
  }

  Future<String> _buildTestFolderSnapshot(String root) async {
    final buffer = StringBuffer();
    for (final folder in ['test', 'integration_test']) {
      final dir = Directory('$root/$folder');
      if (!await dir.exists()) continue;
      await for (final entity in dir.list(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
           try {
             final content = await entity.readAsString();
             buffer.writeln('//beginning of new file. file name: ${entity.path}');
             buffer.writeln(content);
             buffer.writeln();
           } catch (_) {}
        }
      }
    }
    return buffer.toString();
  }

  Future<void> _waitForCompletion(GenerationJob job) async {
    while (job.status == JobStatus.queued || job.status == JobStatus.running || job.status == JobStatus.saving) {
      await Future.delayed(const Duration(milliseconds: 200));
    }
  }

  static const String _aiShaperDriverContent = r'''
import 'dart:convert';
import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';
import 'package:flutter_driver/flutter_driver.dart';

Future<void> main() async {
  final driver = await FlutterDriver.connect();
  
  await integrationDriver(
    driver: driver,
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      // 1. Save image to disk
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final dirName = 'qa_screenshots';
      final dir = Directory('screenshots/$dirName');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final filePath = '${dir.path}/${name}_$timestamp.png';
      final file = File(filePath);
      await file.writeAsBytes(bytes);
      
      // 2. Print special token for Orchestrator
      final payload = {
        'path': filePath,
        'args': args?.toString() ?? 'No context provided',
      };
      // Print to stdout so the parent process can read it
      print('AI_SHAPER_SCREENSHOT:${jsonEncode(payload)}');
      
      // 3. Pause briefly to allow AI to process if needed (optional, orchestrator handles async)
      await Future.delayed(const Duration(seconds: 3));
      
      return true;
    },
  );
}
''';
}

//PLAN update the qa orchestrated flow: Make sure all integration tests are executed on the following device : iPhone 16 Plus (mobile) • 4BD2E989-D9C7-4A9A-9121-0FCAC4221077 • ios            • com.apple.CoreSimulator.SimRuntime.iOS-18-4 (simulator). Make it a clear variable to easiliy update the used device manually later on. The last tests revealed neither _ensureTestDriverExists nor _runTestsAndReviewScreenshots add proper jobs to the job list (and being displayed in the ui job viewer list). Make both functions execute their functionality as jobs so users can see where in the flow we are right now and what's being executed and being able to view a jobs result when it's done. When proper Job results are missing, add new types end to end.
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
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';

/// Orchestrates the QA flow: Review Tests -> Implement Tests -> Run Tests (with Visual Checks) -> Summarize.
/// Now includes iterative improvement loops and git integration.
class QaWorkflowOrchestrator {
  final AiCodeJobManager manager;
  final AiDataSource aiDataSource;
  final String rootPath;
  final GitClient _git = const GitClient();

  QaWorkflowOrchestrator({required this.manager, required this.aiDataSource, required this.rootPath});

  Future<void> runQaFlow(GenerationJob parentJob) async {
    // 0. Git Initialization
    final branchInfo = await _initializeGitBranch();
    final qaBranch = branchInfo.workingBranch;
    final integrationBranch = branchInfo.integrationBranch;

    if (qaBranch == null) {
      print('Failed to initialize QA branch. Aborting QA flow.');
      return;
    }

    try {
      // 1. Improvement Loop: Review -> Apply -> Implement -> Commit
      await _runImprovementLoop(parentJob, qaBranch);

      // 2. Setup Driver: Ensure the special integration driver exists
      final sessionTimestamp = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
      await _ensureTestDriverExists(sessionTimestamp);

      // 3. Execution Phase: Run tests and intercept screenshots
      final log = await _runTestsAndReviewScreenshots(parentJob, sessionTimestamp);

      // 4. Summarize Phase
      await _summarizeResults(parentJob, log);

      // 5. Final Commit & Merge
      await _gitCommit(qaBranch, 'QA: Summary');
      if (integrationBranch != null) {
        await _mergeBack(qaBranch, integrationBranch);
      }
    } catch (e) {
      print('QA Flow Error: $e');
      // Optionally attempt to return to integration branch if something fails hard
      if (integrationBranch != null) {
        await _git.run(['checkout', integrationBranch], workingDirectory: rootPath);
      }
    }
  }

  Future<GitBranchInfo> _initializeGitBranch() async {
    // Detect current branch as base or use configured integration branch
    String base = 'dev'; // Default to dev
    final currentBranchRes =
        await _git.run(['rev-parse', '--abbrev-ref', 'HEAD'], workingDirectory: rootPath);
    if (currentBranchRes.isSuccess) {
      final current = currentBranchRes.stdout.trim();
      if (current != 'HEAD') base = current;
    }

    // Try to respect existing context if any
    final ctxIntegration = GitWorkflowContext.instance.getIntegrationBranchForRoot(rootPath);
    if (ctxIntegration != null) base = ctxIntegration;

    // Create unique QA branch name
    final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
    final qaBranch = 'ai/qa-$ts';

    // Checkout base first (to be sure)
    await _git.run(['checkout', base], workingDirectory: rootPath);
    // Create and checkout new branch
    final createRes = await _git.run(['checkout', '-b', qaBranch], workingDirectory: rootPath);

    if (!createRes.isSuccess) {
      print('Git branch creation failed: ${createRes.stderr}');
      return GitBranchInfo();
    }

    GitWorkflowContext.instance.setBranchForRoot(rootPath, qaBranch);
    GitWorkflowContext.instance.setIntegrationBranchForRoot(rootPath, base);

    return GitBranchInfo(workingBranch: qaBranch, integrationBranch: base);
  }

  Future<void> _runImprovementLoop(GenerationJob parentJob, String branchName) async {
    const maxIterations = 10;
    await ProjectConfigProvider.setCurrentForRoot(rootPath);
    final qaInstructions = ProjectConfigProvider.currentQaInstructions.join('\n');

    for (int i = 1; i <= maxIterations; i++) {
      // Snapshot
      final projectSnapshot =
          await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: rootPath);
      final testSnapshot = await ProjectSnapshotBuilder.buildTestFolderSnapshot(rootPath: rootPath);
      final fullContext = '$projectSnapshot\n\n// TESTS SNAPSHOT\n$testSnapshot';

      // Review Job
      final reviewJob = manager.startJob(
        type: JobType.review,
        prompt: 'Review tests (Iter $i) against QA instructions.',
        generator: (_) => aiDataSource.reviewTests(fullContext, qaInstructions),
        basePathSnapshot: rootPath,
        titleSuffix: 'qa review $i',
        parentId: parentJob.id,
        groupId: parentJob.id,
        iteration: i,
      );
      await _waitForCompletion(reviewJob);

      if (reviewJob.status != JobStatus.success || reviewJob.result is! CodePlanResult) {
        print('Review job failed or invalid result. Stopping loop.');
        break;
      }

      final plan = reviewJob.result as CodePlanResult;
      if (plan.tasks.isEmpty) {
        print('QA Review passed with no tasks. Tests are ready.');
        break;
      }

      // Apply Tasks Job
      final applyJob = manager.startJob(
        type: JobType.taskApply,
        prompt: 'Apply ${plan.tasks.length} QA tasks.',
        generator: (_) async {
          final report = await TaskApplicator.apply(
              tasks: plan.tasks, fileNames: plan.fileNameToAddTheTaskTo, rootPath: rootPath);
          return SimpleTextResult(
              fileName: 'qa_applied_tasks_$i.md',
              content: report.toMarkdown(),
              commitMessage: 'applied qa tasks');
        },
        basePathSnapshot: rootPath,
        titleSuffix: 'qa apply $i',
        parentId: parentJob.id,
        groupId: parentJob.id,
        iteration: i,
      );
      await _waitForCompletion(applyJob);

      // Commit after applying tasks
      await _gitCommit(branchName, 'QA: Applied tasks');

      // Implement Job
      final updatedTestSnapshot = await ProjectSnapshotBuilder.buildTestFolderSnapshot(rootPath: rootPath);
      final implJob = manager.startJob(
        type: JobType.update,
        prompt: 'Implement QA updates (Iter $i).',
        generator: (p) => aiDataSource
            .implementTests('All test files:\n$updatedTestSnapshot\n\nReference Code:\n$projectSnapshot'),
        basePathSnapshot: rootPath,
        titleSuffix: 'qa implement $i',
        parentId: parentJob.id,
        groupId: parentJob.id,
        iteration: i,
      );
      await _waitForCompletion(implJob);

      // Commit this iteration
      await _gitCommit(branchName, 'QA: Implemented tests');
    }
  }

  Future<void> _gitCommit(String branch, String message) async {
    await _git.run(['add', '.'], workingDirectory: rootPath);
    await _git.run(['commit', '-m', message], workingDirectory: rootPath);
  }

  Future<void> _mergeBack(String sourceBranch, String targetBranch) async {
    // Checkout target
    await _git.run(['checkout', targetBranch], workingDirectory: rootPath);
    // Merge source
    final mergeRes = await _git.run(['merge', '--no-ff', '-m', 'Merge QA branch $sourceBranch', sourceBranch],
        workingDirectory: rootPath);
    if (mergeRes.isSuccess) {
      // Cleanup source branch
      await _git.run(['branch', '-d', sourceBranch], workingDirectory: rootPath);
      GitWorkflowContext.instance.setBranchForRoot(rootPath, targetBranch);
    } else {
      print('Merge failed: ${mergeRes.stderr}');
      await _git.run(['merge', '--abort'], workingDirectory: rootPath);
      await _git.run(['checkout', sourceBranch], workingDirectory: rootPath);
    }
  }

  Future<void> _ensureTestDriverExists(String sessionTimestamp) async {
    final driverDir = Directory('$rootPath/test_driver');
    if (!await driverDir.exists()) {
      await driverDir.create(recursive: true);
    }
    final driverFile = File('$rootPath/test_driver/ai_shaper_driver.dart');
    // Always overwrite to ensure it has the correct logic and timestamp
    await driverFile.writeAsString(_generateDriverContent(sessionTimestamp));
  }

  Future<String> _runTestsAndReviewScreenshots(GenerationJob parentJob, String sessionTimestamp) async {
    // Find integration tests
    final integrationDir = Directory('$rootPath/integration_test');
    if (!await integrationDir.exists()) {
      return 'No integration_test folder found. Skipped execution phase.';
    }

    final testFiles = await integrationDir.list().where((e) => e.path.endsWith('_test.dart')).toList();

    if (testFiles.isEmpty) {
      return 'No integration tests found ending in _test.dart.';
    }

    final logBuffer = StringBuffer();
    logBuffer.writeln('QA Execution Log started at ${DateTime.now()}\n');

    for (final testFile in testFiles) {
      final testName = testFile.path.split('/').last;
      logBuffer.writeln('Running test: $testName');

      final process = await Process.start(
        'fvm flutter',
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
      final stdoutSub =
          process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) async {
        print('[QA-Driver] $line'); // Echo to console
        logBuffer.writeln(line);

        if (line.contains('AI_SHAPER_SCREENSHOT:')) {
          final jsonPart = line.substring(line.indexOf('AI_SHAPER_SCREENSHOT:') + 21);
          try {
            final data = jsonDecode(jsonPart);
            final relativePath = data['path'];
            final args = data['args'];

            // Determine full path. The driver writes relative to project root.
            final fullPath = '$rootPath/$relativePath';
            final file = File(fullPath);

            if (await file.exists()) {
              final bytes = await file.readAsBytes();
              final b64 = base64Encode(bytes);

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

  Future<void> _processScreenshotReview(
      GenerationJob parentJob, String b64, String args, String path, StringBuffer log) async {
    final job = manager.startJob(
      type: JobType.visualReview,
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
    final summaryJob = manager.startJob(
      type: JobType.generic,
      prompt: 'Summarize QA Session',
      generator: (_) async {
        return aiDataSource.summarizeQa(log);
      },
      basePathSnapshot: rootPath,
      titleSuffix: 'qa report',
      parentId: parentJob.id,
      groupId: parentJob.id,
    );
    await _waitForCompletion(summaryJob);
  }

  Future<void> _waitForCompletion(GenerationJob job) async {
    while (
        job.status == JobStatus.queued || job.status == JobStatus.running || job.status == JobStatus.saving) {
      await Future.delayed(const Duration(milliseconds: 200));
    }
  }

  String _generateDriverContent(String sessionTimestamp) {
    // Dynamic generation of driver content with session-specific folder
    return '''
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
      final dirName = 'qa_$sessionTimestamp';
      final dir = Directory('$currentGlobalEditorRootPath/screenshots/\$dirName');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final filePath = '\${dir.path}/\${name}.png';
      final file = File(filePath);
      await file.writeAsBytes(bytes);
      
      // 2. Print special token for Orchestrator
      final payload = {
        'path': filePath,
        'args': args?.toString() ?? 'No context provided',
      };
      // Print to stdout so the parent process can read it
      print('AI_SHAPER_SCREENSHOT:\${jsonEncode(payload)}');
      
      // 3. Pause briefly to allow AI to process if needed
      await Future.delayed(const Duration(seconds: 3));
      
      return true;
    },
  );
}
''';
  }
}
//TODO //PLAN_IMPLEMENTATION // 1. Define constants for the target device (ID and Name) at the top of the class. // 2. Refactor `_ensureTestDriverExists`: Wrap the file creation logic inside a `manager.startJob` call (JobType.taskApply). Return a SimpleTextResult. // 3. Refactor `_runTestsAndReviewScreenshots`: Wrap the process execution logic inside a `manager.startJob` call (JobType.generic). The generator should return the execution log as a SimpleTextResult. // 4. Update the `flutter drive` command in the execution logic to use the `-d` flag with the new device ID constant. // 5. Ensure that the new jobs use `parentJob.id` as their `parentId` and `groupId` to maintain the visual hierarchy in the job list.

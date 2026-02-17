//PLAN rework the copied integration test driver code to no longer utilize the args (causes a crash) map but rather expecting a json as 'name' String property like this code: import 'dart:convert'; import 'dart:io'; import 'package:integration_test/integration_test_driver_extended.dart'; import 'package:flutter_driver/flutter_driver.dart';  Future<void> main() async {   print('🚗 QA_TOOL_DRIVER: Engine Starting...');   final driver = await FlutterDriver.connect();    await integrationDriver(     driver: driver,     onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {              // --- DECODER LOGIC START ---       String finalName = name;       Map<String, dynamic> finalArgs = args != null ? Map.from(args) : {};       const delimiter = '___META___';        if (name.contains(delimiter)) {         final parts = name.split(delimiter);         finalName = parts.first;         if (parts.length > 1) {           try {             final decodedMetadata = jsonDecode(parts.last);             if (decodedMetadata is Map<String, dynamic>) {               finalArgs.addAll(decodedMetadata);               print('✅ QA_TOOL: Metadata extracted successfully for $finalName');             }           } catch (e) {             print('⚠️ QA_TOOL: Failed to decode metadata from screenshot name: $e');           }         }       }       // --- DECODER LOGIC END ---        // 1. Save image to disk using the clean name       final dirName = 'qa_${DateTime.now().millisecondsSinceEpoch}';       final dir = Directory('./screenshots/$dirName'); // Adjusted path for brevity       if (!await dir.exists()) {         await dir.create(recursive: true);       }              final filePath = '${dir.path}/$finalName.png';       final file = File(filePath);       await file.writeAsBytes(bytes);        // 2. Print special token with the RESTORED args       final payload = {         'path': filePath,         'args': finalArgs, // Now contains your review_instruction       };              print('AI_SHAPER_SCREENSHOT:${jsonEncode(payload)}');              return true;     },   ); }. The integration tests in the target project will use this VisualCheck helper from now on: import 'dart:convert';  import 'package:integration_test/integration_test.dart';  /// A utility to attach QA metadata to screenshots on mobile platforms /// where the native 'args' parameter is currently unsupported. class VisualCheck {   static const String _delimiter = '___META___';    final IntegrationTestWidgetsFlutterBinding binding;    VisualCheck(this.binding);    /// Takes a screenshot while tunneling the [reviewInstructions] through the name channel.   Future<void> capture(String name, {required String reviewInstruction}) async {     // We construct a payload that the driver can verify     final payload = {       'review_instruction': reviewInstruction,       'timestamp': DateTime.now().toIso8601String(),       'platform': 'iOS Simulator', // Dynamic detection can be added here     };      // Encode JSON and attach to name with a safe delimiter     final encodedPayload = jsonEncode(payload);     final tunnelName = '$name$_delimiter$encodedPayload';      // Call the original binding WITHOUT the args map to avoid the crash     await binding.takeScreenshot(tunnelName);   } }. Also copy / ensure the current version of the helper exists in the target project like for the driver. The path of the helper is root/integration_test/helper/visual_check.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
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

/// Orchestrates the QA flow separated into Update Loop and Execution Loop.
class QaWorkflowOrchestrator {
  final AiCodeJobManager manager;
  final AiDataSource aiDataSource;
  final String rootPath;
  final GitClient _git = const GitClient();

  static const String kTargetDeviceId = '00008101-001224903C46001E';
  static const String kTargetDeviceName = 'iPhone 12 Mini';

  QaWorkflowOrchestrator({required this.manager, required this.aiDataSource, required this.rootPath});

  // --- QA Update Loop ---
  Future<void> runUpdateLoop(GenerationJob parentJob) async {
    // 0. Git Initialization
    final branchInfo = await _initializeGitBranch(prefix: 'qa-update');
    final qaBranch = branchInfo.workingBranch;
    final integrationBranch = branchInfo.integrationBranch;

    if (qaBranch == null) {
      print('Failed to initialize QA Update branch. Aborting.');
      return;
    }

    final updateLog = StringBuffer();
    updateLog.writeln('# QA Update Session Log');
    updateLog.writeln('Date: ${DateTime.now()}');

    try {
      // 1. Improvement Loop: Review -> Apply -> Implement -> Commit
      await _runImprovementLoop(parentJob, qaBranch, updateLog);

      // 2. Summarize Phase
      final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
      final reverseTimestamp = _reverseString(ts);
      final summaryFileName = 'qa_update_summary_$reverseTimestamp.md';

      final summaryJob = manager.startJob(
        type: JobType.generic,
        prompt: 'Summarize QA Update Session',
        generator: (_) async {
          return aiDataSource.summarizeQaUpdate(updateLog.toString(), desiredFileName: summaryFileName);
        },
        basePathSnapshot: rootPath,
        titleSuffix: 'qa update report',
        parentId: parentJob.id,
        groupId: parentJob.id,
      );
      await _waitForCompletion(summaryJob);

      // 3. Final Commit & Merge
      await _gitCommit(qaBranch, 'QA: Update Summary');
      if (integrationBranch != null) {
        await _mergeBack(qaBranch, integrationBranch);
      }
    } catch (e) {
      print('QA Update Flow Error: $e');
      // Attempt to return to integration branch if something fails hard
      if (integrationBranch != null) {
        await _git.run(['checkout', integrationBranch], workingDirectory: rootPath);
      }
    }
  }

  // --- QA Execution Loop ---
  Future<void> runExecutionLoop(GenerationJob parentJob) async {
    // 0. Git Initialization
    final branchInfo = await _initializeGitBranch(prefix: 'qa-run');
    final qaBranch = branchInfo.workingBranch;
    final integrationBranch = branchInfo.integrationBranch;

    if (qaBranch == null) {
      print('Failed to initialize QA Execution branch. Aborting.');
      return;
    }

    try {
      // 1. Setup Driver: Ensure the special integration driver exists
      final sessionTimestamp = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
      await _ensureTestDriverExists(parentJob, sessionTimestamp);

      // 2. Execution Phase: Run tests and intercept screenshots
      final log = await _runTestsAndReviewScreenshots(parentJob, sessionTimestamp);

      // 3. Summarize Phase
      final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
      final reverseTimestamp = _reverseString(ts);
      final summaryFileName = 'qa_execution_summary_$reverseTimestamp.md';

      final summaryJob = manager.startJob(
        type: JobType.generic,
        prompt: 'Summarize QA Execution Session',
        generator: (_) async {
          // Reuse summarizeQa for execution summary, but pass filename constraint
          return aiDataSource.summarizeQa(log, desiredFileName: summaryFileName);
        },
        basePathSnapshot: rootPath,
        titleSuffix: 'qa exec report',
        parentId: parentJob.id,
        groupId: parentJob.id,
      );
      await _waitForCompletion(summaryJob);

      // 4. Final Commit & Merge
      await _gitCommit(qaBranch, 'QA: Execution Summary');
      if (integrationBranch != null) {
        await _mergeBack(qaBranch, integrationBranch);
      }
    } catch (e) {
      print('QA Execution Flow Error: $e');
      if (integrationBranch != null) {
        await _git.run(['checkout', integrationBranch], workingDirectory: rootPath);
      }
    }
  }

  Future<GitBranchInfo> _initializeGitBranch({required String prefix}) async {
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
    final qaBranch = 'ai/$prefix-$ts';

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

  Future<void> _runImprovementLoop(GenerationJob parentJob, String branchName, StringBuffer log) async {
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
        log.writeln('Iteration $i: Review passed. No further tasks.');
        break;
      }

      log.writeln('Iteration $i: ${plan.tasks.length} tasks identified.');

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
      log.writeln('Iteration $i: Implementation completed.');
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

  Future<void> _ensureTestDriverExists(GenerationJob parentJob, String sessionTimestamp) async {
    final job = manager.startJob(
      type: JobType.taskApply,
      prompt: 'Setup AI Shaper Test Driver',
      generator: (_) async {
        final content = _generateDriverContent(sessionTimestamp);
        return SimpleTextResult(
          fileName: 'test_driver/ai_shaper_driver.dart',
          content: content,
          commitMessage: 'Setup test driver',
        );
      },
      basePathSnapshot: rootPath,
      titleSuffix: 'setup driver',
      parentId: parentJob.id,
      groupId: parentJob.id,
    );
    await _waitForCompletion(job);
  }

  Future<String> _runTestsAndReviewScreenshots(GenerationJob parentJob, String sessionTimestamp) async {
    final job = manager.startJob(
      type: JobType.generic,
      prompt: 'Run Integration Tests on $kTargetDeviceName',
      generator: (_) async {
        final integrationDir = Directory('$rootPath/integration_test');
        if (!await integrationDir.exists()) {
          return SimpleTextResult(
              fileName: 'qa_error.md',
              content: 'No integration_test folder found.',
              commitMessage: 'qa error');
        }

        final testFiles = await integrationDir.list().where((e) => e.path.endsWith('_test.dart')).toList();
        if (testFiles.isEmpty) {
          return SimpleTextResult(
              fileName: 'qa_error.md', content: 'No integration tests found.', commitMessage: 'qa error');
        }

        final logBuffer = StringBuffer();
        logBuffer.writeln('QA Execution Log started at ${DateTime.now()}\n');
        logBuffer.writeln('Target Device: $kTargetDeviceName ($kTargetDeviceId)\n');

        final List<Future<void>> pendingReviews = [];

        for (final testFile in testFiles) {
          final testName = testFile.path.split('/').last;
          logBuffer.writeln('Running test: $testName');

          final process = await Process.start(
            'flutter',
            [
              'drive',
              '-d',
              kTargetDeviceId,
              '--driver=$rootPath/test_driver/ai_shaper_driver.dart',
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

                  // Track the review future
                  pendingReviews.add(_processScreenshotReview(parentJob, b64, args, relativePath, logBuffer));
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

        // Ensure all screenshot reviews are finished before finalizing the log
        if (pendingReviews.isNotEmpty) {
          logBuffer.writeln('Waiting for ${pendingReviews.length} screenshot reviews to complete...');
          await Future.wait(pendingReviews);
          logBuffer.writeln('All screenshot reviews completed.');
        }

        return SimpleTextResult(
          fileName: 'qa_execution_log.md',
          content: logBuffer.toString(),
          commitMessage: 'QA execution log',
        );
      },
      basePathSnapshot: rootPath,
      titleSuffix: 'run tests',
      parentId: parentJob.id,
      groupId: parentJob.id,
    );

    await _waitForCompletion(job);

    if (job.status == JobStatus.success && job.result is SimpleTextResult) {
      return (job.result as SimpleTextResult).content;
    }
    return 'QA Execution failed or no log generated.';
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

  Future<void> _waitForCompletion(GenerationJob job) async {
    while (
        job.status == JobStatus.queued || job.status == JobStatus.running || job.status == JobStatus.saving) {
      await Future.delayed(const Duration(milliseconds: 200));
    }
  }

  String _reverseString(String input) {
    return input.split('').reversed.join('');
  }

  String _generateDriverContent(String sessionTimestamp) {
    // Dynamic generation of driver content with session-specific folder
    return '''
import 'dart:convert';
import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';
import 'package:flutter_driver/flutter_driver.dart';

Future<void> main() async {

print('TEST_DRIVER STARTING UP!');
  final driver = await FlutterDriver.connect();
  
  await integrationDriver(
    driver: driver,
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      // 1. Save image to disk
      final dirName = 'qa_$sessionTimestamp';
      print('TEST_DRIVER DEBUG \$dirName');
      final dir = Directory('$currentGlobalEditorRootPath/screenshots/\u0024dirName');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final filePath = '\u0024{dir.path}/\u0024{name}.png';
      final file = File(filePath);
      await file.writeAsBytes(bytes);
      
      // 2. Print special token for Orchestrator
      final payload = {
        'path': filePath,
        'args': args?.toString() ?? 'No context provided',
      };
      // Print to stdout so the parent process can read it
      print('AI_SHAPER_SCREENSHOT:\u0024{jsonEncode(payload)}');
      
      // 3. Pause briefly to allow AI to process if needed
      await Future.delayed(const Duration(seconds: 3));
      
      return true;
    },
  );
}
''';
  }
}
//TODO Update `_ensureTestDriverExists` method to generate and save two files instead of one: 1) `test_driver/ai_shaper_driver.dart` and 2) `integration_test/helper/visual_check.dart`. Use `CodeUpdateResult` to return multiple files in the job generator. Ensure the job title reflects this infrastructure setup.
//TODO Implement `_generateVisualCheckContent` method that returns the source code for the `VisualCheck` class. This class must encode `reviewInstruction` into a JSON string and append it to the screenshot name with the `___META___` delimiter.
//TODO Update `_generateDriverContent` method to produce the new driver logic. The driver must: 1) Check for `___META___` in the incoming `name` parameter. 2) Split the string to get the clean filename and the JSON metadata. 3) Decode the JSON and merge it into `finalArgs`. 4) Use `finalName` for file saving. 5) Include `finalArgs` (containing the review instructions) in the `AI_SHAPER_SCREENSHOT` print payload.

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
      await _runImprovementLoop(parentJob, qaBranch, updateLog);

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

      await _gitCommit(qaBranch, 'QA: Update Summary');
      if (integrationBranch != null) {
        await _mergeBack(qaBranch, integrationBranch);
      }
    } catch (e) {
      print('QA Update Flow Error: $e');
      if (integrationBranch != null) {
        await _git.run(['checkout', integrationBranch], workingDirectory: rootPath);
      }
    }
  }

  // --- QA Execution Loop ---
  Future<void> runExecutionLoop(GenerationJob parentJob) async {
    final branchInfo = await _initializeGitBranch(prefix: 'qa-run');
    final qaBranch = branchInfo.workingBranch;
    final integrationBranch = branchInfo.integrationBranch;

    if (qaBranch == null) {
      print('Failed to initialize QA Execution branch. Aborting.');
      return;
    }

    try {
      final sessionTimestamp = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
      await _ensureTestDriverExists(parentJob, sessionTimestamp);

      final log = await _runTestsAndReviewScreenshots(parentJob, sessionTimestamp);

      final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
      final reverseTimestamp = _reverseString(ts);
      final summaryFileName = 'qa_execution_summary_$reverseTimestamp.md';

      final summaryJob = manager.startJob(
        type: JobType.generic,
        prompt: 'Summarize QA Execution Session',
        generator: (_) async {
          return aiDataSource.summarizeQa(log, desiredFileName: summaryFileName);
        },
        basePathSnapshot: rootPath,
        titleSuffix: 'qa exec report',
        parentId: parentJob.id,
        groupId: parentJob.id,
      );
      await _waitForCompletion(summaryJob);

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
    String base = 'dev';

    final devCheck = await _git.run(['branch', '--list', 'dev'], workingDirectory: rootPath);
    final devExists = devCheck.isSuccess && devCheck.stdout.trim().isNotEmpty;

    if (!devExists) {
      final currentBranchRes =
          await _git.run(['rev-parse', '--abbrev-ref', 'HEAD'], workingDirectory: rootPath);
      if (currentBranchRes.isSuccess) {
        final current = currentBranchRes.stdout.trim();
        if (current != 'HEAD') base = current;
      }

      final ctxIntegration = GitWorkflowContext.instance.getIntegrationBranchForRoot(rootPath);
      if (ctxIntegration != null) base = ctxIntegration;
    }

    final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
    final qaBranch = 'ai/$prefix-$ts';

    final checkoutBase = await _git.run(['checkout', base], workingDirectory: rootPath);
    if (!checkoutBase.isSuccess) {
      print('Failed to checkout base branch $base: ${checkoutBase.stderr}');
      return GitBranchInfo();
    }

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

    final initialSnapshotContext = await ProjectSnapshotBuilder.buildProjectSnapshotContext(rootPath: rootPath);

    final planJob = manager.startJob(
      type: JobType.plan,
      prompt: 'Plan QA updates based on QA instructions.',
      generator: (_) => aiDataSource.planQaUpdates(
        'Create a QA update plan from attached project/test context.',
        qaInstructions,
        projectSnapshotContext: initialSnapshotContext,
      ),
      basePathSnapshot: rootPath,
      titleSuffix: 'qa plan',
      parentId: parentJob.id,
      groupId: parentJob.id,
      iteration: 0,
    );
    await _waitForCompletion(planJob);

    if (planJob.status != JobStatus.success || planJob.result is! CodePlanResult) {
      print('QA Planning job failed or invalid result. Stopping loop.');
      return;
    }

    final plan = planJob.result as CodePlanResult;
    final acceptanceCriteria = plan.acceptanceCriteria.join('\n');
    log.writeln('QA Plan generated. ACs defined. Initial tasks: ${plan.tasks.length}');

    if (plan.tasks.isNotEmpty) {
      await _applyAndImplement(parentJob, branchName, log, plan.tasks, plan.fileNameToAddTheTaskTo, 0);
    } else {
      log.writeln('QA Plan found no initial tasks required.');
    }

    for (int i = 1; i <= maxIterations; i++) {
      final reviewSnapshotContext = await ProjectSnapshotBuilder.buildProjectSnapshotContext(rootPath: rootPath);

      final reviewJob = manager.startJob(
        type: JobType.review,
        prompt: 'Review test implementation against Acceptance Criteria (Iter $i).',
        generator: (_) => aiDataSource.reviewTestImplementation(
          'Review current tests against ACs using attached project/test context.',
          acceptanceCriteria,
          projectSnapshotContext: reviewSnapshotContext,
        ),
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

      final reviewResult = reviewJob.result as CodePlanResult;
      if (reviewResult.tasks.isEmpty) {
        print('QA Review passed with no tasks. Tests satisfy ACs.');
        log.writeln('Iteration $i: Review passed. ACs satisfied.');
        break;
      }

      log.writeln('Iteration $i: ${reviewResult.tasks.length} tasks identified to fix deviations.');

      await _applyAndImplement(
          parentJob, branchName, log, reviewResult.tasks, reviewResult.fileNameToAddTheTaskTo, i);
    }
  }

  Future<void> _applyAndImplement(GenerationJob parentJob, String branchName, StringBuffer log,
      List<String> tasks, List<String> fileNames, int iter) async {
    final applyJob = manager.startJob(
      type: JobType.taskApply,
      prompt: 'Apply ${tasks.length} QA tasks (Iter $iter).',
      generator: (_) async {
        final report = await TaskApplicator.apply(tasks: tasks, fileNames: fileNames, rootPath: rootPath);
        return SimpleTextResult(
            fileName: 'qa_applied_tasks_$iter.md',
            content: report.toMarkdown(),
            commitMessage: 'applied qa tasks iter $iter');
      },
      basePathSnapshot: rootPath,
      titleSuffix: 'qa apply $iter',
      parentId: parentJob.id,
      groupId: parentJob.id,
      iteration: iter,
    );
    await _waitForCompletion(applyJob);

    await _gitCommit(branchName, 'QA: Applied tasks (Iter $iter)');

    final implementationSnapshot = await ProjectSnapshotBuilder.buildProjectSnapshotContext(rootPath: rootPath);

    final implJob = manager.startJob(
      type: JobType.update,
      prompt: 'Implement QA updates (Iter $iter).',
      generator: (_) => aiDataSource.implementTests(
        'Implement QA test updates for applied TODOs using attached context.',
        projectSnapshotContext: implementationSnapshot,
      ),
      basePathSnapshot: rootPath,
      titleSuffix: 'qa implement $iter',
      parentId: parentJob.id,
      groupId: parentJob.id,
      iteration: iter,
    );
    await _waitForCompletion(implJob);

    await _gitCommit(branchName, 'QA: Implemented tests (Iter $iter)');
    log.writeln('Iteration $iter: Implementation completed.');
  }

  Future<void> _gitCommit(String branch, String message) async {
    await _git.run(['add', '.'], workingDirectory: rootPath);
    await _git.run(['commit', '-m', message], workingDirectory: rootPath);
  }

  Future<void> _mergeBack(String sourceBranch, String targetBranch) async {
    await _git.run(['checkout', targetBranch], workingDirectory: rootPath);

    final mergeRes = await _git.run(['merge', '--squash', sourceBranch], workingDirectory: rootPath);

    if (mergeRes.isSuccess) {
      final commitRes = await _git.run(['commit', '-m', 'Merge (squash) $sourceBranch into $targetBranch'],
          workingDirectory: rootPath);

      if (commitRes.isSuccess) {
        await _git.run(['branch', '-D', sourceBranch], workingDirectory: rootPath);
        GitWorkflowContext.instance.setBranchForRoot(rootPath, targetBranch);
      } else {
        print('Commit failed after squash merge: ${commitRes.stderr}');
      }
    } else {
      print('Squash merge failed: ${mergeRes.stderr}');
      await _git.run(['merge', '--abort'], workingDirectory: rootPath);
      await _git.run(['checkout', sourceBranch], workingDirectory: rootPath);
    }
  }

  Future<void> _ensureTestDriverExists(GenerationJob parentJob, String sessionTimestamp) async {
    final job = manager.startJob(
      type: JobType.taskApply,
      prompt: 'Setup AI Shaper Test Driver & Infrastructure',
      generator: (_) async {
        final driverContent = _generateDriverContent(sessionTimestamp);
        final visualCheckContent = _generateVisualCheckContent();

        return CodeUpdateResult(
          files: [
            GeneratedCodeFile(fileName: 'test_driver/ai_shaper_driver.dart', code: driverContent),
            GeneratedCodeFile(
                fileName: 'integration_test/helper/visual_check.dart', code: visualCheckContent),
          ],
          commitMessage: 'Setup test driver and visual check helper',
        );
      },
      basePathSnapshot: rootPath,
      titleSuffix: 'setup infra',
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
            ],
            workingDirectory: rootPath,
            runInShell: true,
          );

          final stdoutSub =
              process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) async {
            print('[QA-Driver] $line');
            logBuffer.writeln(line);

            if (line.contains('AI_SHAPER_SCREENSHOT:')) {
              final jsonPart = line.substring(line.indexOf('AI_SHAPER_SCREENSHOT:') + 21);
              try {
                final data = jsonDecode(jsonPart);
                final path = data['path'].toString();
                final args = data['args'].toString();

                final file = File(path);

                if (file.existsSync()) {
                  final bytes = file.readAsBytesSync();
                  final b64 = base64Encode(bytes);

                  pendingReviews.add(_processScreenshotReview(parentJob, b64, args, path, logBuffer));
                } else {
                  logBuffer.writeln('Error: Screenshot file not found at $path');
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
          await Future.delayed(Duration(seconds: 1));
          logBuffer.writeln('Test $testName finished with exit code $exitCode\n');

          await stdoutSub.cancel();
          await stderrSub.cancel();
        }

        print('after for tests block');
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
    return '''
import 'dart:convert';
import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';
import 'package:flutter_driver/flutter_driver.dart';

Future<void> main() async {
  print('🚗 QA_TOOL_DRIVER: Engine Starting...');
  final driver = await FlutterDriver.connect();

  await integrationDriver(
    driver: driver,
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      
      // --- DECODER LOGIC START ---
      String finalName = name;
      Map<String, dynamic> finalArgs = args != null ? Map.from(args) : {};
      const delimiter = '___META___';

      if (name.contains(delimiter)) {
        final parts = name.split(delimiter);
        finalName = parts.first;
        if (parts.length > 1) {
          try {
            // The rest is the json payload
            final jsonPart = parts.sublist(1).join(delimiter);
            final decodedMetadata = jsonDecode(jsonPart);
            if (decodedMetadata is Map<String, dynamic>) {
              finalArgs.addAll(decodedMetadata);
              print('✅ QA_TOOL: Metadata extracted for \$finalName');
            }
          } catch (e) {
            print('⚠️ QA_TOOL: Failed to decode metadata: \$e');
          }
        }
      }
      // --- DECODER LOGIC END ---

      // 1. Save image to disk using the clean name
      final dirName = 'qa_$sessionTimestamp';
      final dir = Directory('$rootPath/screenshots/\$dirName');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      
      final filePath = '\${dir.path}/\$finalName.png';
      final file = File(filePath);
      await file.writeAsBytes(bytes);
      
      // 2. Print special token with the RESTORED args
      final payload = {
        'path': filePath,
        'args': finalArgs,
      };
      
      // Print to stdout so the parent process can read it
      print('AI_SHAPER_SCREENSHOT:\${jsonEncode(payload)}');
      
      return true;
    },
  );
}
''';
  }

  String _generateVisualCheckContent() {
    return '''
import 'dart:convert';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_test/flutter_test.dart';

/// A utility to attach QA metadata to screenshots on mobile platforms
/// where the native 'args' parameter is currently unsupported or flaky.
class VisualCheck {
  static const String _delimiter = '___META___';

  final IntegrationTestWidgetsFlutterBinding binding;

  VisualCheck(this.binding);

  /// Takes a screenshot while tunneling the [reviewInstruction] through the name channel.
  Future<void> capture(String name, {required String reviewInstruction}) async {
    // We construct a payload that the driver can verify
    final payload = {
      'review_instruction': reviewInstruction,
      'timestamp': DateTime.now().toIso8601String(),
    };

    // Encode JSON and attach to name with a safe delimiter
    final encodedPayload = jsonEncode(payload);
    final tunnelName = '\$name\$_delimiter\$encodedPayload';

    // Call the original binding WITHOUT the args map to avoid the crash
    await binding.takeScreenshot(tunnelName);
  }
}
''';
  }
}

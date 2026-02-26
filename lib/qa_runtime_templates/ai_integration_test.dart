import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:ai_project_shaper/main.dart' as app; //__AI_SHAPER_APP_MAIN_IMPORT__
import 'helper/ai_action_executor.dart';
import 'helper/ai_action_models.dart';
import 'helper/ai_loop_guard.dart';
import 'helper/ai_runtime_ai_data_source.dart';
import 'helper/ai_runtime_next_action_payload.dart';
import 'helper/ai_runtime_settings.dart';
import 'helper/ai_semantic_dump.dart';
import 'helper/ai_waits.dart';
import 'helper/visual_check.dart';

const String _eventMarker = 'AI_SHAPER_RUNTIME_EVENT:';
const String _reportMarker = 'AI_SHAPER_RUNTIME_REPORT:';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final visualCheck = VisualCheck(binding);

  testWidgets('agentic exploratory QA loop', (tester) async {
    WidgetsFlutterBinding.ensureInitialized();

    final runtimeSettings = AiRuntimeSettings.fromEnvironment();
    final scenario = runtimeSettings.scenario;
    final goal = runtimeSettings.goal;
    final sessionId = runtimeSettings.sessionId;

    final guard = AiLoopGuard(
      config: AiLoopGuardConfig(
        maxSteps: runtimeSettings.maxSteps,
        maxDuration: Duration(minutes: runtimeSettings.maxDurationMinutes),
        repeatedStateThreshold: 6,
      ),
    );

    final runtimeDataSource = AiRuntimeAiDataSourceFactory.create(runtimeSettings);

    final executor = AiActionExecutor(tester: tester);
    final actionHistory = <Map<String, dynamic>>[];
    final timeline = <Map<String, dynamic>>[];
    final screenshotReviews = <Map<String, dynamic>>[];

    bool passed = false;
    String terminationReason = '';
    int fallbackDecisionCount = 0;

    app.main();
    await AiWaits.pumpWithBudget(tester, totalBudget: const Duration(seconds: 3));

    _emitEvent('runtime_start', {
      'sessionId': sessionId,
      'scenario': scenario,
      'goal': goal,
      'provider': runtimeSettings.provider.name,
      'effectiveProvider': runtimeSettings.effectiveProvider.name,
      'model': runtimeSettings.effectiveModel,
      'verbosity': runtimeSettings.verbosity.name,
      'maxOutputTokens': runtimeSettings.maxOutputTokens,
      'thinkingLevel': runtimeSettings.thinkingLevel.name,
      'maxSteps': runtimeSettings.maxSteps,
      'maxDurationMinutes': runtimeSettings.maxDurationMinutes,
      'hasOpenAiApiKey': runtimeSettings.hasOpenAiApiKey,
      'hasGeminiApiKey': runtimeSettings.hasGeminiApiKey,
    });

    while (true) {
      final dump = await AiSemanticDump.capture(tester);
      final guardDecision = guard.next(stateHash: dump.stateHash);

      if (!guardDecision.canContinue) {
        terminationReason = guardDecision.reason ?? 'loop guard stop';
        _emitEvent('loop_guard_stop', {
          'sessionId': sessionId,
          'reason': terminationReason,
          'state': guard.state.toJson(),
        });
        break;
      }

      final stepIndex = guard.state.stepCount;
      final capture = await visualCheck.captureWithBytes(
        'explore',
        stepIndex: stepIndex,
        reviewInstruction:
            'Exploratory QA step $stepIndex. Verify current screen consistency and obvious UI defects.',
        metadata: {
          'sessionId': sessionId,
          'state_hash': dump.stateHash,
        },
      );

      _emitEvent('screenshot_captured', {
        'sessionId': sessionId,
        'step': stepIndex,
        'name': capture.name,
      });

      RuntimeScreenshotReviewPayload reviewPayload;
      if (capture.bytes.isEmpty) {
        reviewPayload = RuntimeScreenshotReviewPayload.safeFallback(
          reason: 'Runtime capture returned no bytes for screenshot review.',
          parseDiagnostics: {
            'step': stepIndex,
            'name': capture.name,
          },
        );
      } else {
        reviewPayload = await runtimeDataSource.requestScreenshotReview(
          input: RuntimeScreenshotReviewInput(
            scenario: scenario,
            goal: goal,
            stepIndex: stepIndex,
            screenshotName: capture.name,
            reviewInstruction:
                'Exploratory QA step $stepIndex. Verify current screen consistency and obvious UI defects.',
            imageBase64: base64Encode(capture.bytes),
            semanticNodes: dump.nodes.map((e) => e.toJson()).toList(growable: false),
            actionHistory: actionHistory,
          ),
        );
      }

      final reviewEvent = {
        'sessionId': sessionId,
        'step': stepIndex,
        'name': capture.name,
        'score': reviewPayload.score,
        'passed': reviewPayload.passed,
        'summary': reviewPayload.summary,
        'reviewInstruction':
            'Exploratory QA step $stepIndex. Verify current screen consistency and obvious UI defects.',
        'parse_error': reviewPayload.parseError,
        'parse_message': reviewPayload.parseMessage,
      };

      screenshotReviews.add(reviewEvent);
      _emitEvent('screenshot_review', reviewEvent);

      actionHistory.add({
        'step': stepIndex,
        'action': 'screenshot_review',
        'target_id': capture.name,
        'success': reviewPayload.passed,
        'summary': reviewPayload.summary,
        'score': reviewPayload.score,
      });

      final decisionPayload = await runtimeDataSource.requestNextAction(
        input: RuntimePlannerTurnInput(
          scenario: scenario,
          goal: goal,
          stepIndex: stepIndex,
          semanticNodes: dump.nodes.map((e) => e.toJson()).toList(growable: false),
          actionHistory: actionHistory,
        ),
      );

      final decision = decisionPayload.toAiActionDecision();
      if (decisionPayload.parseError) {
        fallbackDecisionCount += 1;
        _emitEvent('planner_fallback', {
          'sessionId': sessionId,
          'step': stepIndex,
          'message': decisionPayload.parseMessage,
          'diagnostics': decisionPayload.parseDiagnostics,
        });
      }

      _emitEvent('planner_decision', {
        'sessionId': sessionId,
        'step': stepIndex,
        ...decision.toJson(),
      });

      final exec = await executor.execute(decision.action, stepIndex: stepIndex);

      final historyItem = {
        'step': stepIndex,
        'action': decision.action.type.name,
        'target_id': decision.action.targetId,
        'success': exec.success,
        'summary': exec.summary,
      };
      actionHistory.add(historyItem);
      timeline.add(historyItem);

      _emitEvent('action_executed', {
        'sessionId': sessionId,
        'step': stepIndex,
        ...exec.toJson(),
      });

      if (decision.action.type == AiActionType.finishBug) {
        passed = false;
        terminationReason = 'finish_bug';
        _emitEvent('finish_bug', {
          'sessionId': sessionId,
          'step': stepIndex,
          'reason': decision.action.reason,
        });
        break;
      }

      if (decision.action.type == AiActionType.finishSuccess) {
        passed = true;
        terminationReason = 'finish_success';
        _emitEvent('finish_success', {
          'sessionId': sessionId,
          'step': stepIndex,
          'reason': decision.action.reason,
        });
        break;
      }

      if (exec.terminal) {
        passed = decision.action.type != AiActionType.finishBug;
        terminationReason = 'terminal_executor';
        break;
      }

      await AiWaits.pumpWithBudget(tester, totalBudget: const Duration(milliseconds: 220));
    }

    final hasFailedScreenshotReview = screenshotReviews.any((e) => e['passed'] == false);
    if (hasFailedScreenshotReview && passed) {
      passed = false;
      if (terminationReason.trim().isEmpty) {
        terminationReason = 'screenshot_review_failed';
      }
    }

    final report = {
      'sessionId': sessionId,
      'passed': passed,
      'terminationReason': terminationReason,
      'guardState': guard.state.toJson(),
      'timelineCount': timeline.length,
      'actionHistoryCount': actionHistory.length,
      'fallbackDecisionCount': fallbackDecisionCount,
      'provider': runtimeSettings.provider.name,
      'effectiveProvider': runtimeSettings.effectiveProvider.name,
      'model': runtimeSettings.effectiveModel,
      'screenshotReviewCount': screenshotReviews.length,
      'failedScreenshotReviewCount': screenshotReviews.where((e) => e['passed'] == false).length,
      'screenshotReviews': screenshotReviews,
      'finishedAt': DateTime.now().toIso8601String(),
    };

    String dirPath = Directory.current.path;
    if (!dirPath.endsWith('/')) {
      dirPath = '$dirPath/';
    }

    final reportDir = Directory('${dirPath}integration_test/qa_runtime_reports');
    await reportDir.create(recursive: true);
    final reportFile = File(
        '${reportDir.path}/qa_runtime_report_${sessionId}_${DateTime.now().microsecondsSinceEpoch}.json');
    await reportFile.writeAsString(const JsonEncoder.withIndent('  ').convert(report));

    // ignore: avoid_print
    print('$_reportMarker${jsonEncode({...report, 'reportPath': reportFile.path})}');
  });
}

void _emitEvent(String type, Map<String, dynamic> payload) {
  final data = {
    'timestamp': DateTime.now().toIso8601String(),
    'type': type,
    ...payload,
  };
  // ignore: avoid_print
  print('$_eventMarker${jsonEncode(data)}');
}

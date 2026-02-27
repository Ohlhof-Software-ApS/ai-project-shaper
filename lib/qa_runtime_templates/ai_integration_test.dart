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

    final ineffectiveActionCounts = <String, int>{};

    bool passed = false;
    String terminationReason = '';
    int fallbackDecisionCount = 0;
    int stateUnchangedAfterActionCount = 0;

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

      _emitEvent('planner_request_start', {
        'sessionId': sessionId,
        'step': stepIndex,
        'state_hash': dump.stateHash,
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

      _emitEvent('planner_request_done', {
        'sessionId': sessionId,
        'step': stepIndex,
        'parse_error': decisionPayload.parseError,
        'parse_message': decisionPayload.parseMessage,
      });

      final decision = decisionPayload.toAiActionDecision();
      if (decisionPayload.parseError) {
        fallbackDecisionCount += 1;
        _emitEvent('planner_fallback', {
          'sessionId': sessionId,
          'step': stepIndex,
          'message': decisionPayload.parseMessage,
          'diagnostics': decisionPayload.parseDiagnostics,
        });
        _emitEvent('fallback_used', {
          'sessionId': sessionId,
          'step': stepIndex,
          'source': 'planner_parse',
          'message': decisionPayload.parseMessage,
        });
      }

      _emitEvent('planner_decision', {
        'sessionId': sessionId,
        'step': stepIndex,
        ...decision.toJson(),
      });

      final exec = await executor.execute(decision.action, stepIndex: stepIndex);

      _emitResolutionLifecycleEvents(
        sessionId: sessionId,
        stepIndex: stepIndex,
        action: decision.action,
        execData: exec.data,
      );

      if (exec.data['used_fallback'] == true) {
        _emitEvent('fallback_used', {
          'sessionId': sessionId,
          'step': stepIndex,
          'source': 'executor_resolution',
          'message': 'Executor used deterministic fallback target strategy.',
          'resolution': exec.data,
        });
      }

      final postDump = await AiSemanticDump.capture(tester);
      final stateChanged = postDump.stateHash != dump.stateHash;
      final nodeCountChanged = postDump.nodes.length != dump.nodes.length;
      final transitionMeaningful = stateChanged || nodeCountChanged;

      _emitEvent('post_action_state', {
        'sessionId': sessionId,
        'step': stepIndex,
        'pre_state_hash': dump.stateHash,
        'post_state_hash': postDump.stateHash,
        'state_changed': stateChanged,
        'node_count_before': dump.nodes.length,
        'node_count_after': postDump.nodes.length,
        'transition_meaningful': transitionMeaningful,
      });

      final historyItem = {
        'step': stepIndex,
        'action': decision.action.type.name,
        'target_id': decision.action.targetId,
        'success': exec.success,
        'summary': exec.summary,
        'state_changed': stateChanged,
        'transition_meaningful': transitionMeaningful,
      };
      actionHistory.add(historyItem);
      timeline.add(historyItem);

      _emitEvent('action_executed', {
        'sessionId': sessionId,
        'step': stepIndex,
        ...exec.toJson(),
        'state_changed': stateChanged,
        'transition_meaningful': transitionMeaningful,
        'pre_state_hash': dump.stateHash,
        'post_state_hash': postDump.stateHash,
      });

      if (_expectsProgress(decision.action.type) && exec.success) {
        final ineffectiveKey = _ineffectiveActionKey(decision.action, exec.data);

        if (!transitionMeaningful) {
          final nextCount = (ineffectiveActionCounts[ineffectiveKey] ?? 0) + 1;
          ineffectiveActionCounts[ineffectiveKey] = nextCount;
          stateUnchangedAfterActionCount += 1;

          _emitEvent('state_unchanged_after_action', {
            'sessionId': sessionId,
            'step': stepIndex,
            'key': ineffectiveKey,
            'count': nextCount,
            'threshold': 3,
          });

          if (nextCount >= 3) {
            final recovered = await _attemptStartScreenEscalation(
              sessionId: sessionId,
              stepIndex: stepIndex,
              baselineStateHash: postDump.stateHash,
              originalAction: decision.action,
              ineffectiveKey: ineffectiveKey,
              dump: postDump,
              executor: executor,
              actionHistory: actionHistory,
            );

            if (recovered) {
              ineffectiveActionCounts.remove(ineffectiveKey);
              _emitEvent('fallback_used', {
                'sessionId': sessionId,
                'step': stepIndex,
                'source': 'start_screen_escalation',
                'message': 'Escalation recovered progression after repeated ineffective action.',
              });
              continue;
            }

            passed = false;
            terminationReason = 'repeated_ineffective_action';
            _emitEvent('finish_bug', {
              'sessionId': sessionId,
              'step': stepIndex,
              'reason':
                  'Repeated ineffective actions for key "$ineffectiveKey" with unchanged UI state.',
            });
            break;
          }
        } else {
          ineffectiveActionCounts.remove(ineffectiveKey);
        }
      }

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
      'stateUnchangedAfterActionCount': stateUnchangedAfterActionCount,
      'trackedIneffectiveKeys': ineffectiveActionCounts.length,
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
    final reportFile =
        File('${reportDir.path}/qa_runtime_report_${sessionId}_${DateTime.now().microsecondsSinceEpoch}.json');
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

void _emitResolutionLifecycleEvents({
  required String sessionId,
  required int stepIndex,
  required AiAction action,
  required Map<String, dynamic> execData,
}) {
  final attemptsRaw = execData['resolution_attempts'];
  if (attemptsRaw is List) {
    for (final attempt in attemptsRaw) {
      if (attempt is! Map) continue;
      final map = Map<String, dynamic>.from(attempt as Map);
      _emitEvent('action_resolution_attempt', {
        'sessionId': sessionId,
        'step': stepIndex,
        'action': action.type.name,
        'strategy': map['strategy'],
        'success': map['success'] == true,
        'detail': map['detail'],
        'target': map['target'],
      });
    }
  }

  if (!_actionUsesResolution(action.type)) return;

  final resolvedTarget = (execData['resolved_target'] ?? '').toString().trim();
  final strategy = (execData['resolution_strategy'] ?? '').toString().trim();

  if (resolvedTarget.isNotEmpty) {
    _emitEvent('action_resolution_success', {
      'sessionId': sessionId,
      'step': stepIndex,
      'action': action.type.name,
      'strategy': strategy,
      'resolved_target': resolvedTarget,
    });
    return;
  }

  _emitEvent('action_resolution_failure', {
    'sessionId': sessionId,
    'step': stepIndex,
    'action': action.type.name,
    'strategy': strategy,
    'resolved_target': resolvedTarget,
    'failure': execData['failure'],
  });
}

bool _actionUsesResolution(AiActionType type) {
  return type == AiActionType.tap ||
      type == AiActionType.enterText ||
      type == AiActionType.assertVisible;
}

bool _expectsProgress(AiActionType type) {
  return type == AiActionType.tap ||
      type == AiActionType.enterText ||
      type == AiActionType.scroll ||
      type == AiActionType.back;
}

String _ineffectiveActionKey(AiAction action, Map<String, dynamic> execData) {
  final resolvedTarget = (execData['resolved_target'] ?? '').toString().trim();
  final strategy = (execData['resolution_strategy'] ?? '').toString().trim();

  final fallbackTarget = (action.targetId ?? action.target?.value ?? '').toString().trim();
  final targetToken = resolvedTarget.isNotEmpty
      ? resolvedTarget
      : (fallbackTarget.isNotEmpty ? fallbackTarget : 'unknown_target');
  final strategyToken = strategy.isNotEmpty ? strategy : 'unknown_strategy';

  return '${action.type.name}|$strategyToken|$targetToken';
}

bool _shouldAttemptStartScreenEscalation({
  required int stepIndex,
  required AiAction originalAction,
}) {
  if (originalAction.type != AiActionType.tap) return false;
  // Start-screen resilience window.
  return stepIndex <= 8;
}

Future<bool> _attemptStartScreenEscalation({
  required String sessionId,
  required int stepIndex,
  required String baselineStateHash,
  required AiAction originalAction,
  required String ineffectiveKey,
  required AiSemanticDumpResult dump,
  required AiActionExecutor executor,
  required List<Map<String, dynamic>> actionHistory,
}) async {
  if (!_shouldAttemptStartScreenEscalation(stepIndex: stepIndex, originalAction: originalAction)) {
    return false;
  }

  _emitEvent('start_screen_escalation_start', {
    'sessionId': sessionId,
    'step': stepIndex,
    'ineffective_key': ineffectiveKey,
    'reason': 'Repeated ineffective tap action on start-screen progression path.',
  });

  final actions = <AiAction>[];

  final originalTargetId = (originalAction.targetId ?? '').trim();
  final firstAlternativeTap = dump.nodes.firstWhere(
    (n) => n.tappable && n.id.trim().isNotEmpty && n.id.trim() != originalTargetId,
    orElse: () => const AiSemanticNode(
      id: '',
      type: '',
      text: '',
      enabled: false,
      tappable: false,
      textInput: false,
      bounds: {},
    ),
  );

  if (firstAlternativeTap.id.trim().isNotEmpty) {
    actions.add(
      AiAction.fromJson({
        'action': 'tap',
        'target': {'strategy': 'semantic_id', 'value': firstAlternativeTap.id},
        'target_id': firstAlternativeTap.id,
        'reason': 'Escalation tap on first alternative tappable semantic node.',
      }),
    );
  }

  actions.addAll([
    AiAction.fromJson({
      'action': 'tap',
      'target': {'strategy': 'by_type', 'value': 'ElevatedButton'},
      'reason': 'Escalation by_type ElevatedButton',
    }),
    AiAction.fromJson({
      'action': 'tap',
      'target': {'strategy': 'by_type', 'value': 'TextButton'},
      'reason': 'Escalation by_type TextButton',
    }),
    AiAction.fromJson({
      'action': 'scroll',
      'direction': 'down',
      'duration_ms': 700,
      'reason': 'Escalation scroll to reveal next actionable widget.',
    }),
  ]);

  var currentBaseline = baselineStateHash;

  for (int i = 0; i < actions.length; i++) {
    final escalationAction = actions[i];

    _emitEvent('start_screen_escalation_attempt', {
      'sessionId': sessionId,
      'step': stepIndex,
      'attempt': i + 1,
      'action': escalationAction.toJson(),
    });

    final result = await executor.execute(escalationAction, stepIndex: stepIndex);
    final after = await AiSemanticDump.capture(executor.tester);

    final changed = after.stateHash != currentBaseline;

    actionHistory.add({
      'step': stepIndex,
      'action': 'start_screen_escalation_${i + 1}',
      'target_id': escalationAction.targetId,
      'success': result.success,
      'summary': result.summary,
      'state_changed': changed,
    });

    _emitEvent(changed ? 'start_screen_escalation_success' : 'start_screen_escalation_failure', {
      'sessionId': sessionId,
      'step': stepIndex,
      'attempt': i + 1,
      'result': result.toJson(),
      'state_changed': changed,
      'baseline_state_hash': currentBaseline,
      'post_state_hash': after.stateHash,
    });

    if (result.success && changed) {
      _emitEvent('start_screen_escalation_end', {
        'sessionId': sessionId,
        'step': stepIndex,
        'status': 'recovered',
        'attempt': i + 1,
      });
      return true;
    }

    currentBaseline = after.stateHash;
  }

  _emitEvent('start_screen_escalation_end', {
    'sessionId': sessionId,
    'step': stepIndex,
    'status': 'exhausted',
    'attempts': actions.length,
  });

  return false;
}

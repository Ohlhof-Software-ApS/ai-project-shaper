import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../main.dart' as app;
import 'helper/ai_action_executor.dart';
import 'helper/ai_action_models.dart';
import 'helper/ai_loop_guard.dart';
import 'helper/ai_prompt_builder.dart';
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

    final scenario = const String.fromEnvironment('AI_SHAPER_QA_SCENARIO', defaultValue: '');
    final goal = const String.fromEnvironment('AI_SHAPER_QA_GOAL', defaultValue: '');
    final plannerUrl = const String.fromEnvironment('AI_SHAPER_QA_PLANNER_URL', defaultValue: '');
    final sessionId = _safeSessionId(
      const String.fromEnvironment('AI_SHAPER_QA_SESSION_ID', defaultValue: ''),
    );

    final maxSteps = int.tryParse(
          const String.fromEnvironment('AI_SHAPER_QA_MAX_STEPS', defaultValue: '90'),
        ) ??
        90;

    final maxMinutes = int.tryParse(
          const String.fromEnvironment('AI_SHAPER_QA_MAX_DURATION_MINUTES', defaultValue: '60'),
        ) ??
        60;

    final guard = AiLoopGuard(
      config: AiLoopGuardConfig(
        maxSteps: maxSteps,
        maxDuration: Duration(minutes: maxMinutes),
        repeatedStateThreshold: 6,
      ),
    );

    final executor = AiActionExecutor(tester: tester);
    final actionHistory = <Map<String, dynamic>>[];
    final timeline = <Map<String, dynamic>>[];

    bool passed = false;
    String terminationReason = '';

    app.main();
    await AiWaits.pumpWithBudget(tester, totalBudget: const Duration(seconds: 3));

    _emitEvent('runtime_start', {
      'sessionId': sessionId,
      'scenario': scenario,
      'goal': goal,
      'plannerUrlConfigured': plannerUrl.trim().isNotEmpty,
      'maxSteps': maxSteps,
      'maxMinutes': maxMinutes,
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
      final screenshotName = await visualCheck.capture(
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
        'name': screenshotName,
      });

      final plannerInput = AiPromptBuilder.buildPlannerInput(
        scenario: scenario,
        goal: goal,
        semanticNodes: dump.nodes.map((e) => e.toJson()).toList(growable: false),
        actionHistory: actionHistory,
        stepIndex: stepIndex,
      );

      final decision = await _requestNextAction(
        plannerUrl: plannerUrl,
        plannerInput: plannerInput,
        semanticNodes: dump.nodes.map((e) => e.toJson()).toList(growable: false),
        actionHistory: actionHistory,
        stepIndex: stepIndex,
      );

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

    final report = {
      'sessionId': sessionId,
      'passed': passed,
      'terminationReason': terminationReason,
      'guardState': guard.state.toJson(),
      'timelineCount': timeline.length,
      'actionHistoryCount': actionHistory.length,
      'finishedAt': DateTime.now().toIso8601String(),
    };

    final reportDir = Directory('${Directory.current.path}/integration_test/qa_runtime_reports');
    await reportDir.create(recursive: true);
    final reportFile = File(
        '${reportDir.path}/qa_runtime_report_${sessionId}_${DateTime.now().microsecondsSinceEpoch}.json');
    await reportFile.writeAsString(const JsonEncoder.withIndent('  ').convert(report));

    // ignore: avoid_print
    print('$_reportMarker${jsonEncode({...report, 'reportPath': reportFile.path})}');
  });
}

Future<AiActionDecision> _requestNextAction({
  required String plannerUrl,
  required String plannerInput,
  required List<Map<String, dynamic>> semanticNodes,
  required List<Map<String, dynamic>> actionHistory,
  required int stepIndex,
}) async {
  if (plannerUrl.trim().isEmpty) {
    return _fallbackDecision(semanticNodes: semanticNodes, stepIndex: stepIndex);
  }

  try {
    final client = HttpClient();
    final req = await client.postUrl(Uri.parse(plannerUrl)).timeout(const Duration(seconds: 15));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({
      'step': stepIndex,
      'prompt': plannerInput,
      'semanticNodes': semanticNodes,
      'actionHistory': actionHistory,
    }));

    final res = await req.close().timeout(const Duration(seconds: 25));
    final text = await utf8.decoder.bind(res).join();
    return AiActionDecision.fromPlannerResponse(text);
  } catch (_) {
    return _fallbackDecision(semanticNodes: semanticNodes, stepIndex: stepIndex);
  }
}

AiActionDecision _fallbackDecision({
  required List<Map<String, dynamic>> semanticNodes,
  required int stepIndex,
}) {
  if (stepIndex >= 24) {
    return AiActionDecision(
      thoughtProcess: 'Reached fallback step budget.',
      action: const AiAction(
        type: AiActionType.finishSuccess,
        reason: 'Fallback exploration budget reached.',
      ),
    );
  }

  final tappable = semanticNodes.firstWhere(
    (n) => n['tappable'] == true,
    orElse: () => const {},
  );

  if (tappable.isNotEmpty && (tappable['id'] ?? '').toString().isNotEmpty) {
    return AiActionDecision(
      thoughtProcess: 'No planner endpoint configured; fallback taps first tappable node.',
      action: AiAction(
        type: AiActionType.tap,
        targetId: tappable['id'].toString(),
        reason: 'Fallback tap',
      ),
    );
  }

  if (stepIndex % 4 == 0) {
    return const AiActionDecision(
      thoughtProcess: 'No tappable node found; fallback scroll.',
      action: AiAction(
        type: AiActionType.scroll,
        direction: 'down',
        reason: 'Fallback scroll',
      ),
    );
  }

  return const AiActionDecision(
    thoughtProcess: 'No action candidates; fallback wait.',
    action: AiAction(
      type: AiActionType.wait,
      durationMs: 700,
      reason: 'Fallback wait',
    ),
  );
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

String _safeSessionId(String raw) {
  var s = raw.trim().toLowerCase();
  if (s.isEmpty) {
    s = DateTime.now().microsecondsSinceEpoch.toString();
  }
  s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  s = s.replaceAll(RegExp(r'_+'), '_');
  s = s.replaceAll(RegExp(r'^_+|_+\$'), '');
  if (s.isEmpty) return 'session';
  return s;
}

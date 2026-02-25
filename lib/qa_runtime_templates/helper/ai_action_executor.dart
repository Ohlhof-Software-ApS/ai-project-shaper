import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ai_action_models.dart';
import 'ai_semantic_dump.dart';
import 'ai_waits.dart';

class AiActionExecutionResult {
  final bool success;
  final bool terminal;
  final int attempts;
  final String summary;
  final Map<String, dynamic> data;

  const AiActionExecutionResult({
    required this.success,
    required this.terminal,
    required this.attempts,
    required this.summary,
    this.data = const {},
  });

  Map<String, dynamic> toJson() => {
        'success': success,
        'terminal': terminal,
        'attempts': attempts,
        'summary': summary,
        'data': data,
      };
}

class AiActionExecutor {
  final WidgetTester tester;
  final int maxRetries;

  const AiActionExecutor({
    required this.tester,
    this.maxRetries = 2,
  });

  Future<AiActionExecutionResult> execute(
    AiAction action, {
    required int stepIndex,
  }) async {
    if (action.type == AiActionType.unknown) {
      await AiWaits.pumpWithBudget(tester, totalBudget: const Duration(milliseconds: 700));
      return AiActionExecutionResult(
        success: false,
        terminal: false,
        attempts: 1,
        summary: 'Unknown action type. Applied safe wait fallback.',
      );
    }

    if (action.isTerminal) {
      return AiActionExecutionResult(
        success: true,
        terminal: true,
        attempts: 1,
        summary: 'Terminal action: ${action.type.name}',
      );
    }

    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        await AiWaits.waitForNoTransientBlockers(tester);

        switch (action.type) {
          case AiActionType.tap:
            await _tap(action);
            break;
          case AiActionType.enterText:
            await _enterText(action);
            break;
          case AiActionType.scroll:
            await _scroll(action);
            break;
          case AiActionType.back:
            await tester.binding.handlePopRoute();
            break;
          case AiActionType.wait:
            await AiWaits.pumpWithBudget(
              tester,
              totalBudget: Duration(milliseconds: action.durationMs),
            );
            break;
          case AiActionType.assertVisible:
            final visible = _isVisible(action);
            return AiActionExecutionResult(
              success: visible,
              terminal: false,
              attempts: attempt,
              summary: visible ? 'Target is visible.' : 'Target not visible.',
            );
          case AiActionType.finishSuccess:
          case AiActionType.finishBug:
          case AiActionType.unknown:
            break;
        }

        await tester.pump(const Duration(milliseconds: 180));

        return AiActionExecutionResult(
          success: true,
          terminal: false,
          attempts: attempt,
          summary: 'Action executed: ${action.type.name}',
          data: {
            'step': stepIndex,
            'target_id': action.targetId,
          },
        );
      } catch (e) {
        if (attempt >= maxRetries) {
          return AiActionExecutionResult(
            success: false,
            terminal: false,
            attempts: attempt,
            summary: 'Action failed after retries: $e',
          );
        }
        await AiWaits.pumpWithBudget(tester, totalBudget: const Duration(milliseconds: 500));
      }
    }

    return const AiActionExecutionResult(
      success: false,
      terminal: false,
      attempts: 1,
      summary: 'Unexpected executor fallthrough.',
    );
  }

  Future<void> _tap(AiAction action) async {
    final targetId = action.targetId;
    if (targetId == null) {
      throw StateError('tap requires target_id');
    }

    final rect = AiSemanticDump.boundsForNodeId(tester, targetId);
    if (rect != null) {
      await tester.tapAt(rect.center);
      return;
    }

    throw StateError('No semantic bounds for target_id: $targetId');
  }

  Future<void> _enterText(AiAction action) async {
    final text = action.inputText ?? '';
    final editable = find.byType(EditableText);
    if (editable.evaluate().isEmpty) {
      throw StateError('No EditableText found for enter_text action');
    }

    if ((action.targetId ?? '').isNotEmpty) {
      final rect = AiSemanticDump.boundsForNodeId(tester, action.targetId!);
      if (rect != null) {
        await tester.tapAt(rect.center);
      } else {
        await tester.tap(editable.first);
      }
    } else if (action.fallbackStrategy == 'first_text_input') {
      await tester.tap(editable.first);
    } else {
      throw StateError('enter_text requires target_id or fallback_strategy=first_text_input');
    }

    await tester.pump(const Duration(milliseconds: 120));
    await tester.enterText(editable.first, text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
  }

  Future<void> _scroll(AiAction action) async {
    final viewSize = tester.view.physicalSize / tester.view.devicePixelRatio;
    final center = Offset(viewSize.width / 2, viewSize.height / 2);

    Offset delta;
    switch (action.direction) {
      case 'up':
        delta = const Offset(0, -260);
        break;
      case 'left':
        delta = const Offset(-220, 0);
        break;
      case 'right':
        delta = const Offset(220, 0);
        break;
      case 'down':
      default:
        delta = const Offset(0, 260);
        break;
    }

    await tester.dragFrom(center, delta);

    // Bounded, deterministic post-gesture settling without pumpAndSettle.
    await AiWaits.pumpWithBudget(
      tester,
      totalBudget: const Duration(milliseconds: 280),
      step: const Duration(milliseconds: 70),
    );
    await AiWaits.waitForNoTransientBlockers(
      tester,
      timeout: const Duration(milliseconds: 700),
      step: const Duration(milliseconds: 100),
    );
  }

  bool _isVisible(AiAction action) {
    final targetId = action.targetId;
    if (targetId == null) return false;
    return AiSemanticDump.boundsForNodeId(tester, targetId) != null;
  }
}
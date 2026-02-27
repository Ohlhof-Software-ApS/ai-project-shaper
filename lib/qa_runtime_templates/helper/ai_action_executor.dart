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

  static const List<String> kDeterministicStrategyChain = <String>[
    'semantic_id',
    'by_key',
    'by_type',
    'by_text',
    'by_tooltip',
    'coordinates',
  ];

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
        data: {
          'step': stepIndex,
          'target_id': action.targetId,
          'resolution_attempts': const <Map<String, dynamic>>[],
          'resolution_strategy': '',
          'resolved_target': '',
          'used_fallback': false,
          'used_strategy': '',
          'strategy_chain': kDeterministicStrategyChain,
        },
      );
    }

    if (action.isTerminal) {
      return AiActionExecutionResult(
        success: true,
        terminal: true,
        attempts: 1,
        summary: 'Terminal action: ${action.type.name}',
        data: {
          'step': stepIndex,
          'target_id': action.targetId,
          'resolution_attempts': const <Map<String, dynamic>>[],
          'resolution_strategy': '',
          'resolved_target': '',
          'used_fallback': false,
          'used_strategy': '',
          'strategy_chain': kDeterministicStrategyChain,
        },
      );
    }

    _ResolvedTarget? lastResolution;
    String lastSummary = '';

    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        await AiWaits.waitForNoTransientBlockers(tester);

        switch (action.type) {
          case AiActionType.tap:
            {
              final resolution = _resolveTarget(
                action,
                allowFirstTextInputFallback: false,
              );
              lastResolution = resolution;

              if (!resolution.isResolved) {
                throw StateError('tap target could not be resolved');
              }

              await _tapResolvedTarget(resolution);
              lastSummary = 'Action executed: ${action.type.name} via ${resolution.strategy}';
            }
            break;

          case AiActionType.enterText:
            {
              final resolution = _resolveTarget(
                action,
                allowFirstTextInputFallback: action.fallbackStrategy == 'first_text_input',
              );
              lastResolution = resolution;

              if (!resolution.isResolved) {
                throw StateError('enter_text target could not be resolved');
              }

              await _enterText(action, resolution);
              lastSummary = 'Action executed: ${action.type.name} via ${resolution.strategy}';
            }
            break;

          case AiActionType.scroll:
            await _scroll(action);
            lastResolution = null;
            lastSummary = 'Action executed: ${action.type.name}';
            break;

          case AiActionType.back:
            await tester.binding.handlePopRoute();
            lastResolution = null;
            lastSummary = 'Action executed: ${action.type.name}';
            break;

          case AiActionType.wait:
            await AiWaits.pumpWithBudget(
              tester,
              totalBudget: Duration(milliseconds: action.durationMs),
            );
            lastResolution = null;
            lastSummary = 'Action executed: ${action.type.name}';
            break;

          case AiActionType.assertVisible:
            {
              final resolution = _resolveTarget(
                action,
                allowFirstTextInputFallback: false,
              );
              lastResolution = resolution;

              final visible = _isVisible(resolution);
              return AiActionExecutionResult(
                success: visible,
                terminal: false,
                attempts: attempt,
                summary: visible ? 'Target is visible.' : 'Target not visible.',
                data: _buildTelemetryData(
                  stepIndex: stepIndex,
                  action: action,
                  resolution: resolution,
                ),
              );
            }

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
          summary: lastSummary,
          data: _buildTelemetryData(
            stepIndex: stepIndex,
            action: action,
            resolution: lastResolution,
          ),
        );
      } catch (e) {
        if (attempt >= maxRetries) {
          return AiActionExecutionResult(
            success: false,
            terminal: false,
            attempts: attempt,
            summary: 'Action failed after retries: $e',
            data: _buildTelemetryData(
              stepIndex: stepIndex,
              action: action,
              resolution: lastResolution,
              failure: e.toString(),
            ),
          );
        }
        await AiWaits.pumpWithBudget(tester, totalBudget: const Duration(milliseconds: 500));
      }
    }

    return AiActionExecutionResult(
      success: false,
      terminal: false,
      attempts: 1,
      summary: 'Unexpected executor fallthrough.',
      data: _buildTelemetryData(
        stepIndex: stepIndex,
        action: action,
        resolution: lastResolution,
      ),
    );
  }

  _ResolvedTarget _resolveTarget(
    AiAction action, {
    required bool allowFirstTextInputFallback,
  }) {
    final attempts = <_ResolutionAttempt>[];

    final semanticCandidate = _firstNonEmpty([
      action.target?.semanticId,
      action.targetId,
    ]);

    final genericCandidate = _firstNonEmpty([
      action.target?.value,
      action.targetId,
    ]);

    // 1) semantic_id
    if ((semanticCandidate ?? '').isNotEmpty) {
      final normalizedId = _normalizeSemanticId(semanticCandidate!);
      final rect = AiSemanticDump.boundsForNodeId(tester, normalizedId);
      if (rect != null) {
        attempts.add(_ResolutionAttempt.success(
          strategy: 'semantic_id',
          detail: 'Resolved to semantic bounds center.',
          target: normalizedId,
        ));
        return _ResolvedTarget(
          strategy: 'semantic_id',
          descriptor: normalizedId,
          finder: null,
          offset: rect.center,
          attempts: attempts,
          usedFallback: false,
        );
      }
      attempts.add(_ResolutionAttempt.failure(
        strategy: 'semantic_id',
        detail: 'No semantic bounds found for id.',
        target: normalizedId,
      ));
    }

    // 2) by_key
    if ((genericCandidate ?? '').isNotEmpty) {
      final finder = _findByKey(genericCandidate!);
      if (finder != null) {
        attempts.add(_ResolutionAttempt.success(
          strategy: 'by_key',
          detail: 'Resolved via Key lookup.',
          target: genericCandidate,
        ));
        return _ResolvedTarget(
          strategy: 'by_key',
          descriptor: genericCandidate,
          finder: finder,
          offset: null,
          attempts: attempts,
          usedFallback: false,
        );
      }
      attempts.add(_ResolutionAttempt.failure(
        strategy: 'by_key',
        detail: 'No widget found by key.',
        target: genericCandidate,
      ));
    }

    // 3) by_type
    if ((genericCandidate ?? '').isNotEmpty) {
      final finder = _findByTypeName(genericCandidate!);
      if (finder != null) {
        attempts.add(_ResolutionAttempt.success(
          strategy: 'by_type',
          detail: 'Resolved via runtimeType lookup.',
          target: genericCandidate,
        ));
        return _ResolvedTarget(
          strategy: 'by_type',
          descriptor: genericCandidate,
          finder: finder,
          offset: null,
          attempts: attempts,
          usedFallback: false,
        );
      }
      attempts.add(_ResolutionAttempt.failure(
        strategy: 'by_type',
        detail: 'No widget found by runtimeType.',
        target: genericCandidate,
      ));
    }

    // 4) by_text
    if ((genericCandidate ?? '').isNotEmpty) {
      final finder = _findByText(genericCandidate!);
      if (finder != null) {
        attempts.add(_ResolutionAttempt.success(
          strategy: 'by_text',
          detail: 'Resolved via text lookup.',
          target: genericCandidate,
        ));
        return _ResolvedTarget(
          strategy: 'by_text',
          descriptor: genericCandidate,
          finder: finder,
          offset: null,
          attempts: attempts,
          usedFallback: false,
        );
      }
      attempts.add(_ResolutionAttempt.failure(
        strategy: 'by_text',
        detail: 'No widget found by text.',
        target: genericCandidate,
      ));
    }

    // 5) by_tooltip
    if ((genericCandidate ?? '').isNotEmpty) {
      final finder = _findByTooltip(genericCandidate!);
      if (finder != null) {
        attempts.add(_ResolutionAttempt.success(
          strategy: 'by_tooltip',
          detail: 'Resolved via tooltip lookup.',
          target: genericCandidate,
        ));
        return _ResolvedTarget(
          strategy: 'by_tooltip',
          descriptor: genericCandidate,
          finder: finder,
          offset: null,
          attempts: attempts,
          usedFallback: false,
        );
      }
      attempts.add(_ResolutionAttempt.failure(
        strategy: 'by_tooltip',
        detail: 'No widget found by tooltip.',
        target: genericCandidate,
      ));
    }

    // 6) coordinates
    final x = action.target?.x;
    final y = action.target?.y;
    if (x != null && y != null) {
      final point = Offset(x, y);
      attempts.add(_ResolutionAttempt.success(
        strategy: 'coordinates',
        detail: 'Resolved via provided coordinates.',
        target: '($x,$y)',
      ));
      return _ResolvedTarget(
        strategy: 'coordinates',
        descriptor: '($x,$y)',
        finder: null,
        offset: point,
        attempts: attempts,
        usedFallback: false,
      );
    }

    // Final deterministic fallback for enter_text only.
    if (allowFirstTextInputFallback) {
      final editable = find.byType(EditableText);
      if (editable.evaluate().isNotEmpty) {
        attempts.add(_ResolutionAttempt.success(
          strategy: 'first_text_input',
          detail: 'Fallback resolved first EditableText.',
          target: 'EditableText.first',
        ));
        return _ResolvedTarget(
          strategy: 'first_text_input',
          descriptor: 'EditableText.first',
          finder: editable.first,
          offset: null,
          attempts: attempts,
          usedFallback: true,
        );
      }
      attempts.add(_ResolutionAttempt.failure(
        strategy: 'first_text_input',
        detail: 'No EditableText found for fallback strategy.',
      ));
    }

    return _ResolvedTarget(
      strategy: '',
      descriptor: '',
      finder: null,
      offset: null,
      attempts: attempts,
      usedFallback: false,
    );
  }

  Finder? _findByKey(String keyValue) {
    final finder = find.byKey(Key(keyValue));
    if (finder.evaluate().isNotEmpty) return finder.first;
    return null;
  }

  Finder? _findByTypeName(String typeName) {
    final normalized = typeName.trim().toLowerCase();
    if (normalized.isEmpty) return null;

    final finder = find.byWidgetPredicate((widget) {
      final runtime = widget.runtimeType.toString().toLowerCase();
      return runtime == normalized || runtime.endsWith('.$normalized');
    });

    if (finder.evaluate().isNotEmpty) return finder.first;
    return null;
  }

  Finder? _findByText(String textValue) {
    final exact = find.text(textValue);
    if (exact.evaluate().isNotEmpty) return exact.first;

    final partial = find.textContaining(
      RegExp(RegExp.escape(textValue), caseSensitive: false),
    );
    if (partial.evaluate().isNotEmpty) return partial.first;

    return null;
  }

  Finder? _findByTooltip(String tooltipValue) {
    final finder = find.byTooltip(tooltipValue);
    if (finder.evaluate().isNotEmpty) return finder.first;
    return null;
  }

  String _normalizeSemanticId(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return t;
    if (t.startsWith('node_')) return t;
    if (RegExp(r'^\d+$').hasMatch(t)) return 'node_$t';
    return t;
  }

  Future<void> _tapResolvedTarget(_ResolvedTarget resolution) async {
    if (resolution.finder != null) {
      await tester.ensureVisible(resolution.finder!.first);
      await tester.tap(resolution.finder!.first);
      return;
    }

    if (resolution.offset != null) {
      await tester.tapAt(resolution.offset!);
      return;
    }

    throw StateError('Resolved target has neither finder nor coordinates.');
  }

  Future<void> _enterText(AiAction action, _ResolvedTarget resolution) async {
    final text = action.inputText ?? '';

    await _tapResolvedTarget(resolution);
    await tester.pump(const Duration(milliseconds: 120));

    Finder editable = find.byType(EditableText);

    if (resolution.finder != null) {
      final descendant = find.descendant(
        of: resolution.finder!,
        matching: find.byType(EditableText),
      );
      if (descendant.evaluate().isNotEmpty) {
        editable = descendant;
      }
    }

    if (editable.evaluate().isEmpty) {
      // Last compatibility fallback.
      if (action.fallbackStrategy == 'first_text_input') {
        editable = find.byType(EditableText);
      }
    }

    if (editable.evaluate().isEmpty) {
      throw StateError('No EditableText found for enter_text action');
    }

    await tester.tap(editable.first);
    await tester.pump(const Duration(milliseconds: 80));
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

  bool _isVisible(_ResolvedTarget resolution) {
    if (!resolution.isResolved) return false;

    if (resolution.finder != null) {
      return resolution.finder!.evaluate().isNotEmpty;
    }

    if (resolution.offset != null) {
      final logicalSize = tester.view.physicalSize / tester.view.devicePixelRatio;
      final bounds = Rect.fromLTWH(0, 0, logicalSize.width, logicalSize.height);
      return bounds.contains(resolution.offset!);
    }

    return false;
  }

  Map<String, dynamic> _buildTelemetryData({
    required int stepIndex,
    required AiAction action,
    _ResolvedTarget? resolution,
    String? failure,
  }) {
    final attempts = (resolution?.attempts ?? const <_ResolutionAttempt>[])
        .map((e) => e.toJson())
        .toList(growable: false);

    return {
      'step': stepIndex,
      'target_id': action.targetId,
      'resolution_strategy': resolution?.strategy ?? '',
      'used_strategy': resolution?.strategy ?? '',
      'resolved_target': resolution?.descriptor ?? '',
      'resolution_attempts': attempts,
      'strategy_chain': kDeterministicStrategyChain,
      'used_fallback': resolution?.usedFallback ?? false,
      'fallback_attempt_count': attempts.where((a) => (a['strategy'] ?? '').toString().contains('fallback')).length,
      if ((failure ?? '').trim().isNotEmpty) 'failure': failure,
    };
  }
}

class _ResolvedTarget {
  final String strategy;
  final String descriptor;
  final Finder? finder;
  final Offset? offset;
  final List<_ResolutionAttempt> attempts;
  final bool usedFallback;

  const _ResolvedTarget({
    required this.strategy,
    required this.descriptor,
    required this.finder,
    required this.offset,
    required this.attempts,
    required this.usedFallback,
  });

  bool get isResolved => finder != null || offset != null;
}

class _ResolutionAttempt {
  final String strategy;
  final bool success;
  final String detail;
  final String? target;

  const _ResolutionAttempt({
    required this.strategy,
    required this.success,
    required this.detail,
    this.target,
  });

  factory _ResolutionAttempt.success({
    required String strategy,
    required String detail,
    String? target,
  }) {
    return _ResolutionAttempt(
      strategy: strategy,
      success: true,
      detail: detail,
      target: target,
    );
  }

  factory _ResolutionAttempt.failure({
    required String strategy,
    required String detail,
    String? target,
  }) {
    return _ResolutionAttempt(
      strategy: strategy,
      success: false,
      detail: detail,
      target: target,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'strategy': strategy,
      'success': success,
      'detail': detail,
      'target': target,
    };
  }
}

String? _firstNonEmpty(List<String?> values) {
  for (final value in values) {
    final v = (value ?? '').trim();
    if (v.isNotEmpty) return v;
  }
  return null;
}

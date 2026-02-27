import 'ai_action_models.dart';

const Set<String> _allowedActionNames = {
  'tap',
  'enter_text',
  'scroll',
  'back',
  'wait',
  'assert_visible',
  'finish_success',
  'finish_bug',
};

const Set<String> _allowedScrollDirections = {'up', 'down', 'left', 'right'};
const Set<String> _allowedFallbackStrategies = {'first_text_input'};
const Set<String> _allowedTargetStrategies = {
  'semantic_id',
  'by_key',
  'by_type',
  'by_text',
  'by_tooltip',
  'coordinates',
};

class RuntimePlannerTurnInput {
  final String scenario;
  final String goal;
  final int stepIndex;
  final List<Map<String, dynamic>> semanticNodes;
  final List<Map<String, dynamic>> actionHistory;

  const RuntimePlannerTurnInput({
    required this.scenario,
    required this.goal,
    required this.stepIndex,
    required this.semanticNodes,
    required this.actionHistory,
  });
}

class RuntimeScreenshotReviewInput {
  final String scenario;
  final String goal;
  final int stepIndex;
  final String screenshotName;
  final String reviewInstruction;
  final String imageBase64;
  final String mimeType;
  final List<Map<String, dynamic>> semanticNodes;
  final List<Map<String, dynamic>> actionHistory;

  const RuntimeScreenshotReviewInput({
    required this.scenario,
    required this.goal,
    required this.stepIndex,
    required this.screenshotName,
    required this.reviewInstruction,
    required this.imageBase64,
    this.mimeType = 'image/png',
    this.semanticNodes = const [],
    this.actionHistory = const [],
  });
}

enum RuntimeTargetStrategy {
  semanticId,
  byKey,
  byType,
  byText,
  byTooltip,
  coordinates,
}

RuntimeTargetStrategy _parseRuntimeTargetStrategy(String raw) {
  switch (raw.trim().toLowerCase()) {
    case 'semantic_id':
      return RuntimeTargetStrategy.semanticId;
    case 'by_key':
      return RuntimeTargetStrategy.byKey;
    case 'by_type':
      return RuntimeTargetStrategy.byType;
    case 'by_text':
      return RuntimeTargetStrategy.byText;
    case 'by_tooltip':
      return RuntimeTargetStrategy.byTooltip;
    case 'coordinates':
      return RuntimeTargetStrategy.coordinates;
    default:
      throw FormatException('Unsupported target strategy: $raw');
  }
}

String _runtimeTargetStrategyWire(RuntimeTargetStrategy strategy) {
  switch (strategy) {
    case RuntimeTargetStrategy.semanticId:
      return 'semantic_id';
    case RuntimeTargetStrategy.byKey:
      return 'by_key';
    case RuntimeTargetStrategy.byType:
      return 'by_type';
    case RuntimeTargetStrategy.byText:
      return 'by_text';
    case RuntimeTargetStrategy.byTooltip:
      return 'by_tooltip';
    case RuntimeTargetStrategy.coordinates:
      return 'coordinates';
  }
}

class RuntimeTargetLocator {
  final RuntimeTargetStrategy strategy;
  final String? value;
  final double? x;
  final double? y;

  const RuntimeTargetLocator({
    required this.strategy,
    this.value,
    this.x,
    this.y,
  });

  factory RuntimeTargetLocator.fromJson(Map<String, dynamic> json) {
    final strategyRaw = (json['strategy'] ?? '').toString().trim().toLowerCase();
    if (!_allowedTargetStrategies.contains(strategyRaw)) {
      throw FormatException('target.strategy must be one of ${_allowedTargetStrategies.join(', ')}');
    }

    final strategy = _parseRuntimeTargetStrategy(strategyRaw);
    final value = _asNullableTrimmed(json['value']);
    final x = _asNullableDouble(json['x']);
    final y = _asNullableDouble(json['y']);

    if (strategy == RuntimeTargetStrategy.coordinates) {
      if (x == null || y == null) {
        throw const FormatException('target.coordinates requires numeric x and y');
      }
    } else {
      if ((value ?? '').isEmpty) {
        throw FormatException('target.value is required for strategy $strategyRaw');
      }
    }

    return RuntimeTargetLocator(
      strategy: strategy,
      value: value,
      x: x,
      y: y,
    );
  }

  String? get semanticId => strategy == RuntimeTargetStrategy.semanticId ? value : null;

  Map<String, dynamic> toJson() {
    return {
      'strategy': _runtimeTargetStrategyWire(strategy),
      'value': value,
      'x': x,
      'y': y,
    };
  }
}

class RuntimePlannerAction {
  final String action;

  /// New target contract.
  final RuntimeTargetLocator? target;

  /// Legacy compatibility field.
  final String? targetId;

  final String? inputText;
  final String? fallbackStrategy;
  final String direction;
  final int durationMs;
  final String reason;

  const RuntimePlannerAction({
    required this.action,
    this.target,
    this.targetId,
    this.inputText,
    this.fallbackStrategy,
    this.direction = 'down',
    this.durationMs = 700,
    this.reason = '',
  });

  factory RuntimePlannerAction.fromJson(Map<String, dynamic> raw) {
    final normalized = _normalize(raw);
    final validationError = _validate(normalized);
    if (validationError != null) {
      throw FormatException(validationError);
    }

    return RuntimePlannerAction(
      action: normalized['action']!.toString(),
      target: normalized['target'] as RuntimeTargetLocator?,
      targetId: _asNullableTrimmed(normalized['target_id']),
      inputText: _asNullableTrimmed(normalized['input_text']),
      fallbackStrategy: _asNullableTrimmed(normalized['fallback_strategy']),
      direction: _asNullableTrimmed(normalized['direction']) ?? 'down',
      durationMs: (normalized['duration_ms'] as int?) ?? 700,
      reason: _asNullableTrimmed(normalized['reason']) ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'action': action,
      'target': target?.toJson(),
      'target_id': targetId,
      'input_text': inputText,
      'fallback_strategy': fallbackStrategy,
      'direction': direction,
      'duration_ms': durationMs,
      'reason': reason,
    };
  }

  Map<String, dynamic> toAiActionJson() {
    return {
      'action': action,
      'target': target?.toJson(),
      'target_id': targetId,
      'input_text': inputText,
      'fallback_strategy': fallbackStrategy,
      'direction': direction,
      'duration_ms': durationMs,
      'reason': reason,
    };
  }

  static Map<String, dynamic> _normalize(Map<String, dynamic> raw) {
    final actionRaw = (raw['action'] ?? raw['type'] ?? '').toString().trim().toLowerCase();
    final directionRaw = (raw['direction'] ?? 'down').toString().trim().toLowerCase();

    final durationRaw = raw['duration_ms'];
    int duration = 700;
    if (durationRaw is num) duration = durationRaw.toInt();
    if (durationRaw is String) duration = int.tryParse(durationRaw.trim()) ?? duration;
    duration = duration.clamp(50, 15000);

    RuntimeTargetLocator? target;
    final rawTarget = raw['target'];
    if (rawTarget is Map<String, dynamic>) {
      target = RuntimeTargetLocator.fromJson(Map<String, dynamic>.from(rawTarget));
    } else if (rawTarget is Map) {
      target = RuntimeTargetLocator.fromJson(Map<String, dynamic>.from(rawTarget));
    }

    // Legacy target fields compatibility:
    // - target_id only
    // - target_strategy + target_value (+ target_x/target_y)
    final legacyTargetId = _asNullableTrimmed(raw['target_id']);
    final legacyTargetStrategy = _asNullableTrimmed(raw['target_strategy'])?.toLowerCase();
    final legacyTargetValue = _asNullableTrimmed(raw['target_value']);
    final legacyTargetX = _asNullableDouble(raw['target_x'] ?? raw['x']);
    final legacyTargetY = _asNullableDouble(raw['target_y'] ?? raw['y']);

    if (target == null && (legacyTargetStrategy ?? '').isNotEmpty) {
      final strategy = legacyTargetStrategy!;
      if (_allowedTargetStrategies.contains(strategy)) {
        if (strategy == 'coordinates') {
          if (legacyTargetX != null && legacyTargetY != null) {
            target = RuntimeTargetLocator(
              strategy: RuntimeTargetStrategy.coordinates,
              x: legacyTargetX,
              y: legacyTargetY,
            );
          }
        } else if ((legacyTargetValue ?? '').isNotEmpty) {
          target = RuntimeTargetLocator(
            strategy: _parseRuntimeTargetStrategy(strategy),
            value: legacyTargetValue,
          );
        }
      }
    }

    // Backward-compatible bridge: legacy target_id => semantic_id locator.
    if (target == null && (legacyTargetId ?? '').isNotEmpty) {
      target = RuntimeTargetLocator(
        strategy: RuntimeTargetStrategy.semanticId,
        value: legacyTargetId,
      );
    }

    final normalizedTargetId = (() {
      if ((legacyTargetId ?? '').isNotEmpty) return legacyTargetId;
      final semantic = target?.semanticId;
      return (semantic ?? '').isEmpty ? null : semantic;
    })();

    return {
      'action': actionRaw,
      'target': target,
      'target_id': normalizedTargetId,
      'input_text': _asNullableTrimmed(raw['input_text']),
      'fallback_strategy': _asNullableTrimmed(raw['fallback_strategy'])?.toLowerCase(),
      'direction': directionRaw,
      'duration_ms': duration,
      'reason': _asNullableTrimmed(raw['reason']) ?? '',
    };
  }

  static String? _validate(Map<String, dynamic> normalized) {
    final action = normalized['action']!.toString();
    final target = normalized['target'] as RuntimeTargetLocator?;
    final targetId = _asNullableTrimmed(normalized['target_id']);
    final inputText = _asNullableTrimmed(normalized['input_text']);
    final fallback = _asNullableTrimmed(normalized['fallback_strategy']);
    final direction = normalized['direction']!.toString();

    final hasTargetLocator = target != null;
    final hasLegacyTarget = (targetId ?? '').isNotEmpty;
    final hasInputText = (inputText ?? '').isNotEmpty;
    final hasFallback = (fallback ?? '').isNotEmpty;

    if (!_allowedActionNames.contains(action)) {
      return 'Unsupported action "$action".';
    }

    if (hasFallback && !_allowedFallbackStrategies.contains(fallback)) {
      return 'Unsupported fallback_strategy: $fallback';
    }

    switch (action) {
      case 'tap':
      case 'assert_visible':
        if (!hasTargetLocator && !hasLegacyTarget) {
          return '$action requires target or target_id.';
        }
        if (hasInputText) {
          return '$action must not include input_text.';
        }
        break;

      case 'enter_text':
        if (!hasInputText) {
          return 'enter_text requires non-empty input_text.';
        }
        if (!hasTargetLocator && !hasLegacyTarget && !hasFallback) {
          return 'enter_text requires target/target_id or fallback_strategy.';
        }
        break;

      case 'scroll':
        if (!_allowedScrollDirections.contains(direction)) {
          return 'scroll direction must be one of ${_allowedScrollDirections.join(', ')}';
        }
        if (hasTargetLocator || hasLegacyTarget || hasInputText) {
          return 'scroll must not include target/target_id/input_text.';
        }
        break;

      case 'back':
      case 'wait':
      case 'finish_success':
      case 'finish_bug':
        if (hasTargetLocator || hasLegacyTarget || hasInputText || hasFallback) {
          return '$action must not include target/target_id/input_text/fallback_strategy.';
        }
        break;

      default:
        break;
    }

    return null;
  }
}

class RuntimeNextActionPayload {
  final String thoughtProcess;
  final RuntimePlannerAction action;
  final bool parseError;
  final String? parseMessage;
  final Map<String, dynamic>? parseDiagnostics;

  const RuntimeNextActionPayload({
    required this.thoughtProcess,
    required this.action,
    this.parseError = false,
    this.parseMessage,
    this.parseDiagnostics,
  });

  factory RuntimeNextActionPayload.fromAction({
    required RuntimePlannerAction action,
    required String thoughtProcess,
    bool parseError = false,
    String? parseMessage,
    Map<String, dynamic>? parseDiagnostics,
  }) {
    return RuntimeNextActionPayload(
      thoughtProcess: thoughtProcess,
      action: action,
      parseError: parseError,
      parseMessage: parseMessage,
      parseDiagnostics: parseDiagnostics,
    );
  }

  factory RuntimeNextActionPayload.fromModelJson(
    Map<String, dynamic> modelJson, {
    Map<String, dynamic>? diagnostics,
  }) {
    try {
      final thought =
          (modelJson['thought_process'] ?? modelJson['thought'] ?? modelJson['reasoning'] ?? '').toString();

      Map<String, dynamic> actionMap;
      final nested = modelJson['action'];
      if (nested is Map<String, dynamic>) {
        actionMap = Map<String, dynamic>.from(nested);
      } else {
        actionMap = Map<String, dynamic>.from(modelJson);
      }

      final action = RuntimePlannerAction.fromJson(actionMap);
      return RuntimeNextActionPayload.fromAction(
        action: action,
        thoughtProcess: thought,
      );
    } catch (e) {
      return RuntimeNextActionPayload.safeFallback(
        reason: 'Failed to parse runtime planner response: $e',
        parseDiagnostics: {
          ...?diagnostics,
          'response': modelJson,
          'stage': 'model_json_parse',
          'error': e.toString(),
        },
      );
    }
  }

  factory RuntimeNextActionPayload.safeFallback({
    required String reason,
    RuntimePlannerTurnInput? input,
    Map<String, dynamic>? parseDiagnostics,
  }) {
    final fallbackAction = _heuristicFallbackAction(input);
    return RuntimeNextActionPayload.fromAction(
      action: fallbackAction,
      thoughtProcess: 'Fallback action due to planner parse/provider issue.',
      parseError: true,
      parseMessage: reason,
      parseDiagnostics: parseDiagnostics,
    );
  }

  AiActionDecision toAiActionDecision() {
    try {
      final aiAction = AiAction.fromJson(action.toAiActionJson());
      return AiActionDecision(
        thoughtProcess: thoughtProcess,
        action: aiAction,
        parseError: parseError,
        parseMessage: parseMessage,
        parseDiagnostics: parseDiagnostics,
      );
    } catch (e) {
      return AiActionDecision(
        thoughtProcess: 'Fallback conversion due to invalid action mapping.',
        action: AiAction.safeFallback(reason: e.toString()),
        parseError: true,
        parseMessage: e.toString(),
        parseDiagnostics: {
          ...?parseDiagnostics,
          'stage': 'to_ai_action_decision',
          'error': e.toString(),
        },
      );
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'thought_process': thoughtProcess,
      'action': action.toJson(),
      'parse_error': parseError,
      'parse_message': parseMessage,
      if (parseDiagnostics != null) 'parse_diagnostics': parseDiagnostics,
    };
  }
}

class RuntimeScreenshotReviewPayload {
  final int score; // 0..100
  final bool passed;
  final String summary;
  final String thoughtProcess;
  final bool parseError;
  final String? parseMessage;
  final Map<String, dynamic>? parseDiagnostics;

  const RuntimeScreenshotReviewPayload({
    required this.score,
    required this.passed,
    required this.summary,
    this.thoughtProcess = '',
    this.parseError = false,
    this.parseMessage,
    this.parseDiagnostics,
  });

  factory RuntimeScreenshotReviewPayload.fromModelJson(
    Map<String, dynamic> modelJson, {
    Map<String, dynamic>? diagnostics,
  }) {
    try {
      final thought = (modelJson['thought_process'] ?? modelJson['thought'] ?? '').toString();
      final score = _parseIntLike(modelJson['score']);
      final passed = _parseBoolLike(modelJson['passed']) ??
          ((_parseIntLike(modelJson['passed_int']) ?? 0) == 1 ? true : null);
      final summary = (modelJson['summary'] ?? '').toString().trim();

      if (score == null || passed == null || summary.isEmpty) {
        throw FormatException('Missing required screenshot review fields.');
      }

      final clampedScore = score.clamp(0, 100);

      return RuntimeScreenshotReviewPayload(
        score: clampedScore,
        passed: passed,
        summary: summary,
        thoughtProcess: thought,
      );
    } catch (e) {
      return RuntimeScreenshotReviewPayload.safeFallback(
        reason: 'Failed to parse runtime screenshot review response: $e',
        parseDiagnostics: {
          ...?diagnostics,
          'response': modelJson,
          'stage': 'screenshot_review_parse',
          'error': e.toString(),
        },
      );
    }
  }

  factory RuntimeScreenshotReviewPayload.safeFallback({
    required String reason,
    Map<String, dynamic>? parseDiagnostics,
  }) {
    return RuntimeScreenshotReviewPayload(
      score: 0,
      passed: false,
      summary: 'Runtime screenshot review fallback: $reason',
      thoughtProcess: 'Fallback due to screenshot review parse/provider issue.',
      parseError: true,
      parseMessage: reason,
      parseDiagnostics: parseDiagnostics,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'score': score,
      'passed': passed,
      'passed_int': passed ? 1 : 0,
      'summary': summary,
      'thought_process': thoughtProcess,
      'parse_error': parseError,
      'parse_message': parseMessage,
      if (parseDiagnostics != null) 'parse_diagnostics': parseDiagnostics,
    };
  }
}

RuntimeNextActionPayload heuristicFallbackForInput({
  required RuntimePlannerTurnInput input,
  required String reason,
  Map<String, dynamic>? diagnostics,
}) {
  return RuntimeNextActionPayload.safeFallback(
    reason: reason,
    input: input,
    parseDiagnostics: diagnostics,
  );
}

RuntimeScreenshotReviewPayload heuristicScreenshotReviewFallback({
  required RuntimeScreenshotReviewInput input,
  required String reason,
  Map<String, dynamic>? diagnostics,
}) {
  return RuntimeScreenshotReviewPayload.safeFallback(
    reason: reason,
    parseDiagnostics: {
      ...?diagnostics,
      'step': input.stepIndex,
      'screenshotName': input.screenshotName,
    },
  );
}

RuntimePlannerAction _heuristicFallbackAction(RuntimePlannerTurnInput? input) {
  if (input == null) {
    return const RuntimePlannerAction(
      action: 'wait',
      durationMs: 700,
      reason: 'Fallback wait (no input context).',
    );
  }

  if (input.stepIndex >= 24) {
    return const RuntimePlannerAction(
      action: 'finish_success',
      reason: 'Fallback exploration budget reached.',
    );
  }

  final tappable = input.semanticNodes.firstWhere(
    (n) => n['tappable'] == true && ((n['id'] ?? '').toString().trim().isNotEmpty),
    orElse: () => const <String, dynamic>{},
  );

  if (tappable.isNotEmpty) {
    final targetId = tappable['id'].toString();
    return RuntimePlannerAction(
      action: 'tap',
      target: RuntimeTargetLocator(
        strategy: RuntimeTargetStrategy.semanticId,
        value: targetId,
      ),
      targetId: targetId,
      reason: 'Fallback tap first tappable node.',
    );
  }

  if (input.stepIndex % 4 == 0) {
    return const RuntimePlannerAction(
      action: 'scroll',
      direction: 'down',
      reason: 'Fallback scroll due to no tappable node.',
    );
  }

  return const RuntimePlannerAction(
    action: 'wait',
    durationMs: 700,
    reason: 'Fallback wait due to no action candidates.',
  );
}

String? _asNullableTrimmed(dynamic value) {
  final text = (value ?? '').toString().trim();
  return text.isEmpty ? null : text;
}

double? _asNullableDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

bool? _parseBoolLike(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value.toInt() == 1;
  if (value is String) {
    final lower = value.trim().toLowerCase();
    if (lower == 'true' || lower == '1') return true;
    if (lower == 'false' || lower == '0') return false;
  }
  return null;
}

int? _parseIntLike(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

import 'dart:convert';

const Set<String> _allowedScrollDirections = {'up', 'down', 'left', 'right'};
const Set<String> _allowedEnterTextFallbackStrategies = {'first_text_input'};
const Set<String> _allowedTargetStrategies = {
  'semantic_id',
  'by_key',
  'by_type',
  'by_text',
  'by_tooltip',
  'coordinates',
};

enum AiActionType {
  tap,
  enterText,
  scroll,
  back,
  wait,
  assertVisible,
  finishSuccess,
  finishBug,
  unknown,
}

enum AiTargetStrategy {
  semanticId,
  byKey,
  byType,
  byText,
  byTooltip,
  coordinates,
}

AiActionType _parseType(String raw) {
  final normalized = raw.trim().toLowerCase();
  switch (normalized) {
    case 'tap':
      return AiActionType.tap;
    case 'enter_text':
    case 'entertext':
      return AiActionType.enterText;
    case 'scroll':
      return AiActionType.scroll;
    case 'back':
      return AiActionType.back;
    case 'wait':
      return AiActionType.wait;
    case 'assert_visible':
    case 'assertvisible':
      return AiActionType.assertVisible;
    case 'finish_success':
    case 'finishsuccess':
      return AiActionType.finishSuccess;
    case 'finish_bug':
    case 'finishbug':
      return AiActionType.finishBug;
    default:
      return AiActionType.unknown;
  }
}

AiTargetStrategy _parseTargetStrategy(String raw) {
  switch (raw.trim().toLowerCase()) {
    case 'semantic_id':
      return AiTargetStrategy.semanticId;
    case 'by_key':
      return AiTargetStrategy.byKey;
    case 'by_type':
      return AiTargetStrategy.byType;
    case 'by_text':
      return AiTargetStrategy.byText;
    case 'by_tooltip':
      return AiTargetStrategy.byTooltip;
    case 'coordinates':
      return AiTargetStrategy.coordinates;
    default:
      throw FormatException('Unsupported target strategy: $raw');
  }
}

String _targetStrategyToWire(AiTargetStrategy strategy) {
  switch (strategy) {
    case AiTargetStrategy.semanticId:
      return 'semantic_id';
    case AiTargetStrategy.byKey:
      return 'by_key';
    case AiTargetStrategy.byType:
      return 'by_type';
    case AiTargetStrategy.byText:
      return 'by_text';
    case AiTargetStrategy.byTooltip:
      return 'by_tooltip';
    case AiTargetStrategy.coordinates:
      return 'coordinates';
  }
}

String _actionTypeToWire(AiActionType type) {
  switch (type) {
    case AiActionType.tap:
      return 'tap';
    case AiActionType.enterText:
      return 'enter_text';
    case AiActionType.scroll:
      return 'scroll';
    case AiActionType.back:
      return 'back';
    case AiActionType.wait:
      return 'wait';
    case AiActionType.assertVisible:
      return 'assert_visible';
    case AiActionType.finishSuccess:
      return 'finish_success';
    case AiActionType.finishBug:
      return 'finish_bug';
    case AiActionType.unknown:
      return 'unknown';
  }
}

class AiActionTarget {
  final AiTargetStrategy strategy;
  final String? value;
  final double? x;
  final double? y;

  const AiActionTarget({
    required this.strategy,
    this.value,
    this.x,
    this.y,
  });

  factory AiActionTarget.fromJson(Map<String, dynamic> map) {
    final strategyRaw = (map['strategy'] ?? '').toString().trim().toLowerCase();
    if (!_allowedTargetStrategies.contains(strategyRaw)) {
      throw FormatException('target.strategy must be one of ${_allowedTargetStrategies.join(', ')}');
    }

    final strategy = _parseTargetStrategy(strategyRaw);
    final value = _asNullableTrimmed(map['value']);
    final x = _asNullableDouble(map['x']);
    final y = _asNullableDouble(map['y']);

    if (strategy == AiTargetStrategy.coordinates) {
      if (x == null || y == null) {
        throw const FormatException('target.coordinates requires numeric x and y');
      }
    } else {
      if ((value ?? '').isEmpty) {
        throw FormatException('target.value is required for strategy ${_targetStrategyToWire(strategy)}');
      }
    }

    return AiActionTarget(
      strategy: strategy,
      value: value,
      x: x,
      y: y,
    );
  }

  String? get semanticId => strategy == AiTargetStrategy.semanticId ? value : null;

  Map<String, dynamic> toJson() {
    return {
      'strategy': _targetStrategyToWire(strategy),
      'value': value,
      'x': x,
      'y': y,
    };
  }
}

class AiAction {
  final AiActionType type;

  /// New contract target-locator object.
  final AiActionTarget? target;

  /// Legacy compatibility field. Kept so existing planner outputs continue to work.
  final String? targetId;

  final String? inputText;
  final String? fallbackStrategy;
  final String direction;
  final int durationMs;
  final String reason;
  final Map<String, dynamic> raw;

  const AiAction({
    required this.type,
    this.target,
    this.targetId,
    this.inputText,
    this.fallbackStrategy,
    this.direction = 'down',
    this.durationMs = 700,
    this.reason = '',
    this.raw = const {},
  });

  bool get isTerminal => type == AiActionType.finishSuccess || type == AiActionType.finishBug;

  factory AiAction.fromJson(Map<String, dynamic> map) {
    final actionRaw = (map['action'] ?? map['type'] ?? '').toString();
    final type = _parseType(actionRaw);

    final durationAny = map['duration_ms'];
    int duration = 700;
    if (durationAny is num) duration = durationAny.toInt();
    if (durationAny is String) duration = int.tryParse(durationAny) ?? duration;
    duration = duration.clamp(50, 15000);

    var direction = (map['direction'] ?? 'down').toString().toLowerCase().trim();
    if (direction.isEmpty) direction = 'down';

    final legacyTargetId = _asNullableTrimmed(map['target_id']);
    final input = _asNullableTrimmed(map['input_text']);
    final fallback = _asNullableTrimmed(map['fallback_strategy'])?.toLowerCase();

    AiActionTarget? target;
    final dynamic rawTarget = map['target'];
    if (rawTarget is Map<String, dynamic>) {
      target = AiActionTarget.fromJson(Map<String, dynamic>.from(rawTarget));
    } else if (rawTarget is Map) {
      target = AiActionTarget.fromJson(Map<String, dynamic>.from(rawTarget));
    }

    // Backward compatibility bridge: no target object but legacy target_id exists.
    if (target == null && (legacyTargetId ?? '').isNotEmpty) {
      target = AiActionTarget(
        strategy: AiTargetStrategy.semanticId,
        value: legacyTargetId,
      );
    }

    // Keep target_id mirror populated when semantic target is available.
    final normalizedTargetId = (() {
      if ((legacyTargetId ?? '').isNotEmpty) return legacyTargetId;
      final semantic = target?.semanticId;
      return (semantic ?? '').isEmpty ? null : semantic;
    })();

    final action = AiAction(
      type: type,
      target: target,
      targetId: normalizedTargetId,
      inputText: input,
      fallbackStrategy: fallback,
      direction: direction,
      durationMs: duration,
      reason: (map['reason'] ?? '').toString(),
      raw: Map<String, dynamic>.from(map),
    );

    final validationError = action._validateStrict();
    if (validationError != null) {
      throw FormatException(validationError);
    }

    return action;
  }

  factory AiAction.safeFallback({String reason = 'Malformed action. Falling back to bounded wait.'}) {
    return AiAction(
      type: AiActionType.wait,
      durationMs: 700,
      reason: reason,
      raw: const {},
    );
  }

  String? _validateStrict() {
    final hasTargetLocator = target != null;
    final hasLegacyTarget = (targetId ?? '').trim().isNotEmpty;
    final hasInputText = (inputText ?? '').trim().isNotEmpty;
    final hasFallback = (fallbackStrategy ?? '').trim().isNotEmpty;

    if (hasFallback && type != AiActionType.enterText) {
      return 'fallback_strategy is only valid for enter_text';
    }

    if (type == AiActionType.scroll && !_allowedScrollDirections.contains(direction)) {
      return 'scroll direction must be one of ${_allowedScrollDirections.join(', ')}';
    }

    switch (type) {
      case AiActionType.tap:
      case AiActionType.assertVisible:
        if (!hasTargetLocator && !hasLegacyTarget) {
          return '${_actionTypeToWire(type)} requires target or target_id';
        }
        if (hasInputText) {
          return '${_actionTypeToWire(type)} must not include input_text';
        }
        return null;

      case AiActionType.enterText:
        if (!hasInputText) return 'enter_text requires non-empty input_text';
        if (!hasTargetLocator && !hasLegacyTarget && !hasFallback) {
          return 'enter_text requires target/target_id or fallback_strategy';
        }
        if (hasFallback && !_allowedEnterTextFallbackStrategies.contains(fallbackStrategy)) {
          return 'Unsupported fallback_strategy for enter_text: $fallbackStrategy';
        }
        return null;

      case AiActionType.scroll:
        if (hasTargetLocator || hasLegacyTarget || hasInputText) {
          return 'scroll must not include target/target_id/input_text';
        }
        return null;

      case AiActionType.back:
      case AiActionType.wait:
      case AiActionType.finishSuccess:
      case AiActionType.finishBug:
        if (hasTargetLocator || hasLegacyTarget || hasInputText) {
          return '${_actionTypeToWire(type)} must not include target/target_id/input_text';
        }
        return null;

      case AiActionType.unknown:
        return 'Unknown action type';
    }
  }

  Map<String, dynamic> toJson() => {
        'action': _actionTypeToWire(type),
        'target': target?.toJson(),
        'target_id': targetId,
        'input_text': inputText,
        'fallback_strategy': fallbackStrategy,
        'direction': direction,
        'duration_ms': durationMs,
        'reason': reason,
      };
}

class AiActionDecision {
  final String thoughtProcess;
  final AiAction action;
  final bool parseError;
  final String? parseMessage;
  final Map<String, dynamic>? parseDiagnostics;

  const AiActionDecision({
    required this.thoughtProcess,
    required this.action,
    this.parseError = false,
    this.parseMessage,
    this.parseDiagnostics,
  });

  factory AiActionDecision.fromPlannerResponse(String plannerResponse) {
    final candidate = _extractFirstJsonObject(plannerResponse);
    if (candidate == null) {
      return AiActionDecision(
        thoughtProcess: 'Planner response did not contain JSON.',
        action: AiAction.safeFallback(),
        parseError: true,
        parseMessage: 'No JSON object found in planner response.',
        parseDiagnostics: {
          'stage': 'extract_json',
          'response_excerpt': _truncate(plannerResponse),
        },
      );
    }

    try {
      final decoded = jsonDecode(candidate);
      if (decoded is! Map<String, dynamic>) {
        return AiActionDecision(
          thoughtProcess: 'Planner JSON root is not an object.',
          action: AiAction.safeFallback(),
          parseError: true,
          parseMessage: 'Planner JSON root is not an object.',
          parseDiagnostics: {
            'stage': 'validate_root',
            'response_excerpt': _truncate(candidate),
          },
        );
      }

      final thought = (decoded['thought_process'] ?? decoded['thought'] ?? '').toString();
      final actionMap = decoded['action'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(decoded['action'])
          : Map<String, dynamic>.from(decoded);

      final action = AiAction.fromJson(actionMap);

      return AiActionDecision(
        thoughtProcess: thought,
        action: action,
      );
    } catch (e) {
      return AiActionDecision(
        thoughtProcess: 'Failed to parse planner response.',
        action: AiAction.safeFallback(),
        parseError: true,
        parseMessage: e.toString(),
        parseDiagnostics: {
          'stage': 'decode_or_validate_action',
          'error': e.toString(),
          'response_excerpt': _truncate(candidate),
        },
      );
    }
  }

  Map<String, dynamic> toJson() => {
        'thought_process': thoughtProcess,
        'action': action.toJson(),
        'parse_error': parseError,
        'parse_message': parseMessage,
        if (parseDiagnostics != null) 'parse_diagnostics': parseDiagnostics,
      };
}

String? _extractFirstJsonObject(String text) {
  final start = text.indexOf('{');
  final end = text.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  return text.substring(start, end + 1);
}

String _truncate(String value, {int maxChars = 1200}) {
  final trimmed = value.trim();
  if (trimmed.length <= maxChars) return trimmed;
  return '${trimmed.substring(0, maxChars)}...';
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

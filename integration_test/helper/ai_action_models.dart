import 'dart:convert';

const Set<String> _allowedScrollDirections = {'up', 'down', 'left', 'right'};
const Set<String> _allowedEnterTextFallbackStrategies = {'first_text_input'};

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

class AiAction {
  final AiActionType type;
  final String? targetId;
  final String? inputText;
  final String? fallbackStrategy;
  final String direction;
  final int durationMs;
  final String reason;
  final Map<String, dynamic> raw;

  const AiAction({
    required this.type,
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

    final target = (map['target_id'] ?? '').toString().trim();
    final input = (map['input_text'] ?? '').toString();
    final fallback = (map['fallback_strategy'] ?? '').toString().toLowerCase().trim();

    final action = AiAction(
      type: type,
      targetId: target.isEmpty ? null : target,
      inputText: input.trim().isEmpty ? null : input,
      fallbackStrategy: fallback.isEmpty ? null : fallback,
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
    final hasTarget = (targetId ?? '').trim().isNotEmpty;
    final hasText = (inputText ?? '').trim().isNotEmpty;
    final hasFallback = (fallbackStrategy ?? '').trim().isNotEmpty;

    switch (type) {
      case AiActionType.tap:
        if (!hasTarget) return 'tap requires non-empty target_id';
        if (hasText) return 'tap must not include input_text';
        return null;

      case AiActionType.enterText:
        if (!hasText) return 'enter_text requires non-empty input_text';
        if (!hasTarget && !hasFallback) {
          return 'enter_text requires target_id or fallback_strategy';
        }
        if (hasFallback && !_allowedEnterTextFallbackStrategies.contains(fallbackStrategy)) {
          return 'Unsupported fallback_strategy for enter_text: $fallbackStrategy';
        }
        return null;

      case AiActionType.scroll:
        if (!_allowedScrollDirections.contains(direction)) {
          return 'scroll direction must be one of ${_allowedScrollDirections.join(', ')}';
        }
        if (hasText) return 'scroll must not include input_text';
        return null;

      case AiActionType.back:
        if (hasTarget || hasText) return 'back must not include target_id/input_text';
        return null;

      case AiActionType.wait:
        if (hasTarget || hasText) return 'wait must not include target_id/input_text';
        if (durationMs < 50 || durationMs > 15000) {
          return 'wait duration_ms must be within [50, 15000]';
        }
        return null;

      case AiActionType.assertVisible:
        if (!hasTarget) return 'assert_visible requires non-empty target_id';
        if (hasText) return 'assert_visible must not include input_text';
        return null;

      case AiActionType.finishSuccess:
      case AiActionType.finishBug:
        if (hasTarget || hasText) {
          return '${type.name} must not include target_id/input_text';
        }
        return null;

      case AiActionType.unknown:
        return 'Unknown action type';
    }
  }

  Map<String, dynamic> toJson() => {
        'action': type.name,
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
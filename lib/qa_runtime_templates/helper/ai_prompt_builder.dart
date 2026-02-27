import 'dart:convert';

class AiPromptBuilder {
  AiPromptBuilder._();

  static String buildPlannerInput({
    required String scenario,
    required String goal,
    required List<Map<String, dynamic>> semanticNodes,
    required List<Map<String, dynamic>> actionHistory,
    required int stepIndex,
  }) {
    final compactNodes = _compactNodes(semanticNodes);
    final compactHistory = _compactHistory(actionHistory);

    final sb = StringBuffer()
      ..writeln('You are controlling a mobile app exploratory QA run.')
      ..writeln('Return EXACTLY ONE action decision in strict JSON.')
      ..writeln('Do NOT return markdown, prose wrappers, code fences, arrays, or multiple action objects.')
      ..writeln('The top-level response MUST be a single JSON object with exactly:')
      ..writeln('- thought_process (string)')
      ..writeln('- action (object)')
      ..writeln()
      ..writeln('## Scenario')
      ..writeln(scenario.trim().isEmpty ? 'General exploratory run.' : scenario.trim())
      ..writeln()
      ..writeln('## Goal')
      ..writeln(goal.trim().isEmpty ? 'Find critical UX/functionality defects.' : goal.trim())
      ..writeln()
      ..writeln('## Current Step')
      ..writeln(stepIndex)
      ..writeln()
      ..writeln('## Actionable Semantic Nodes (compact JSON)')
      ..writeln('```json')
      ..writeln(const JsonEncoder.withIndent('  ').convert(compactNodes))
      ..writeln('```')
      ..writeln()
      ..writeln('## Recent Action History (compact JSON)')
      ..writeln('```json')
      ..writeln(const JsonEncoder.withIndent('  ').convert(compactHistory))
      ..writeln('```')
      ..writeln()
      ..writeln('## Target Locator Contract (STRICT)')
      ..writeln('- action.target.strategy MUST be one of exactly:')
      ..writeln('  semantic_id, by_key, by_type, by_text, by_tooltip, coordinates')
      ..writeln('- For semantic_id/by_key/by_type/by_text/by_tooltip:')
      ..writeln('  - action.target.value is REQUIRED and non-empty')
      ..writeln('  - action.target.x/y should be omitted or null')
      ..writeln('- For coordinates:')
      ..writeln('  - action.target.x and action.target.y are REQUIRED numbers')
      ..writeln('  - action.target.value should be omitted or empty')
      ..writeln('- Backward compatibility: when strategy=semantic_id, also set action.target_id to same semantic id.')
      ..writeln('- Preferred strategy order when multiple are possible:')
      ..writeln('  semantic_id -> by_key -> by_type -> by_text -> by_tooltip -> coordinates')
      ..writeln()
      ..writeln('## Required Output JSON Shape')
      ..writeln('```json')
      ..writeln('{')
      ..writeln('  "thought_process": "short reasoning",')
      ..writeln('  "action": {')
      ..writeln('    "action": "tap|enter_text|scroll|back|wait|assert_visible|finish_success|finish_bug",')
      ..writeln('    "target": {')
      ..writeln('      "strategy": "semantic_id|by_key|by_type|by_text|by_tooltip|coordinates",')
      ..writeln('      "value": "string when non-coordinate",')
      ..writeln('      "x": 120.0,')
      ..writeln('      "y": 460.0')
      ..writeln('    },')
      ..writeln('    "target_id": "legacy optional semantic id",')
      ..writeln('    "input_text": "optional for enter_text",')
      ..writeln('    "fallback_strategy": "optional first_text_input",')
      ..writeln('    "direction": "optional up|down|left|right",')
      ..writeln('    "duration_ms": 800,')
      ..writeln('    "reason": "short reason"')
      ..writeln('  }')
      ..writeln('}')
      ..writeln('```')
      ..writeln()
      ..writeln('Rules:')
      ..writeln('- Return ONE action only per response.')
      ..writeln('- Prefer stable semantic IDs from provided nodes when available.')
      ..writeln('- enter_text requires input_text and either target or fallback_strategy=first_text_input.')
      ..writeln('- Use finish_bug for critical blockers.')
      ..writeln('- Use finish_success only when exploration goal is sufficiently completed.')
      ..writeln('- Keep thought_process concise (< 300 chars).')
      ..writeln()
      ..writeln('Examples:')
      ..writeln('1) Tap by semantic id:')
      ..writeln('```json')
      ..writeln('{')
      ..writeln('  "thought_process": "Open details from visible CTA.",')
      ..writeln('  "action": {')
      ..writeln('    "action": "tap",')
      ..writeln('    "target": {"strategy": "semantic_id", "value": "node_42"},')
      ..writeln('    "target_id": "node_42",')
      ..writeln('    "input_text": "",')
      ..writeln('    "fallback_strategy": "",')
      ..writeln('    "direction": "down",')
      ..writeln('    "duration_ms": 700,')
      ..writeln('    "reason": "Primary CTA appears tappable."')
      ..writeln('  }')
      ..writeln('}')
      ..writeln('```')
      ..writeln('2) Enter text with fallback:')
      ..writeln('```json')
      ..writeln('{')
      ..writeln('  "thought_process": "No stable target id, use first text input fallback.",')
      ..writeln('  "action": {')
      ..writeln('    "action": "enter_text",')
      ..writeln('    "target": {"strategy": "by_text", "value": "Search"},')
      ..writeln('    "target_id": "",')
      ..writeln('    "input_text": "brake inspection",')
      ..writeln('    "fallback_strategy": "first_text_input",')
      ..writeln('    "direction": "down",')
      ..writeln('    "duration_ms": 700,')
      ..writeln('    "reason": "Populate search query for the next branch."')
      ..writeln('  }')
      ..writeln('}')
      ..writeln('```');

    return sb.toString();
  }

  static List<Map<String, dynamic>> _compactNodes(List<Map<String, dynamic>> nodes) {
    final capped = nodes.take(80).toList(growable: false);
    return capped
        .map((n) => {
              'id': n['id'],
              'type': n['type'] ?? '',
              'text': n['text'] ?? '',
              'enabled': n['enabled'] == true,
              'tappable': n['tappable'] == true,
              'textInput': n['textInput'] == true,
            })
        .toList(growable: false);
  }

  static List<Map<String, dynamic>> _compactHistory(List<Map<String, dynamic>> history) {
    final tail = history.length <= 20 ? history : history.sublist(history.length - 20);
    return tail
        .map((h) => {
              'step': h['step'],
              'action': h['action'],
              'target_id': h['target_id'],
              'success': h['success'],
              'summary': h['summary'] ?? '',
            })
        .toList(growable: false);
  }
}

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
      ..writeln('Return ONLY a strict JSON object for the next action.')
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
      ..writeln('## Required Output JSON Schema')
      ..writeln('```json')
      ..writeln('{')
      ..writeln('  "thought_process": "short reasoning",')
      ..writeln(
          '  "action": "tap|enter_text|scroll|back|wait|assert_visible|finish_success|finish_bug",')
      ..writeln('  "target_id": "optional semantic node id",')
      ..writeln('  "input_text": "optional text for enter_text",')
      ..writeln('  "fallback_strategy": "optional first_text_input for enter_text without target_id",')
      ..writeln('  "direction": "optional up|down|left|right for scroll",')
      ..writeln('  "duration_ms": 800,')
      ..writeln('  "reason": "short reason"')
      ..writeln('}')
      ..writeln('```')
      ..writeln()
      ..writeln('Rules:')
      ..writeln('- Prefer stable semantic target_id from the provided node list.')
      ..writeln('- Use finish_bug when a critical issue is found.')
      ..writeln('- Use finish_success only when exploration goal is sufficiently completed.')
      ..writeln('- enter_text must include target_id or fallback_strategy=first_text_input.')
      ..writeln('- Keep thought_process concise (< 300 chars).');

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
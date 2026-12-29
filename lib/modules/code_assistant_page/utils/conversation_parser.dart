import 'dart:convert';

/// Shared builder used by provider data-sources to assemble deterministic,
/// null-safe structured payload pieces.
class ConversationParser {
  ConversationParser._();

  static List<Map<String, dynamic>>? parseConversationHistory(String? conversationHistoryJson) {
    final raw = (conversationHistoryJson ?? '').trim();
    if (raw.isEmpty) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;

      final out = <Map<String, dynamic>>[];

      for (final entry in decoded) {
        if (entry is! Map) continue;
        final map = Map<String, dynamic>.from(entry);

        final text = _extractText(map);
        if (text.isEmpty) continue;

        final role = _extractRole(map);
        final timestamp = map['timestamp']; // <-- NEW: extract timestamp

        out.add({
          'role': role,
          'timestamp': timestamp, // <-- NEW: pass it down
          'content': [
            {
              'type': 'input_text',
              'text': text,
            }
          ],
        });
      }

      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  static String _extractText(Map<String, dynamic> map) {
    final content = map['content'];
    if (content is String) return content.trim();
    if (content is Map) {
      final text = (content['text'] ?? '').toString().trim();
      if (text.isNotEmpty) return text;
    }
    if (content is List) {
      final buffer = StringBuffer();
      for (final item in content) {
        if (item is String) {
          final t = item.trim();
          if (t.isNotEmpty) {
            if (buffer.isNotEmpty) buffer.writeln();
            buffer.write(t);
          }
          continue;
        }

        if (item is Map) {
          final t = (item['text'] ?? '').toString().trim();
          if (t.isNotEmpty) {
            if (buffer.isNotEmpty) buffer.writeln();
            buffer.write(t);
          }
        }
      }
      return buffer.toString().trim();
    }

    return (map['text'] ?? '').toString().trim();
  }

  static String _extractRole(Map<String, dynamic> map) {
    final roleRaw = (map['role'] ?? '').toString().toLowerCase().trim();
    if (roleRaw == 'assistant' || roleRaw == 'model') return 'assistant';

    final label = (map['label'] ?? '').toString().toLowerCase();
    if (label.contains('assistant') || label.contains('ai') || label.contains('model')) {
      return 'assistant';
    }

    return 'user';
  }
}

import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';

/// Provider-ready structured context parts derived from [ProjectSnapshotContext].
///
/// This normalized structure is intentionally shared between OpenAI and Gemini
/// data sources so both providers receive the same deterministic input layout:
/// - one discrete entry per core file
/// - separate section entries for note/tests/assets/coreSnapshot fallback
/// - optional normalized conversation history messages
class StructuredPayloadContextParts {
  final List<ProjectFile>? projectFiles;
  final List<String>? contextSections;
  final List<Map<String, dynamic>>? conversationHistory;

  const StructuredPayloadContextParts({
    this.projectFiles,
    this.contextSections,
    this.conversationHistory,
  });

  bool get hasAnyProjectContext =>
      (projectFiles != null && projectFiles!.isNotEmpty) || (contextSections != null && contextSections!.isNotEmpty);
}

/// Shared builder used by provider data-sources to assemble deterministic,
/// null-safe structured payload pieces.
class StructuredPayloadContextBuilder {
  StructuredPayloadContextBuilder._();

  static StructuredPayloadContextParts build({
    required ProjectSnapshotContext? projectSnapshotContext,
    String? conversationHistoryJson,
    bool allowConversationHistory = false,
  }) {
    final files = _normalizeFiles(projectSnapshotContext?.coreFiles);
    final sections = _buildSections(projectSnapshotContext, files);
    final history = allowConversationHistory ? _parseConversationHistory(conversationHistoryJson) : null;

    return StructuredPayloadContextParts(
      projectFiles: files,
      contextSections: sections,
      conversationHistory: history,
    );
  }

  static List<ProjectFile>? _normalizeFiles(List<ProjectFile>? files) {
    if (files == null || files.isEmpty) return null;

    final copy = List<ProjectFile>.from(files);
    copy.sort((a, b) => a.filePath.toLowerCase().compareTo(b.filePath.toLowerCase()));

    return copy;
  }

  static List<String>? _buildSections(ProjectSnapshotContext? context, List<ProjectFile>? normalizedFiles) {
    if (context == null) return null;

    final sections = <String>[];

    final note = (context.note ?? '').trim();
    if (note.isNotEmpty) {
      sections.add('## PROJECT SNAPSHOT NOTE\n$note');
    }

    final tests = (context.testsSnapshot ?? '').trim();
    if (tests.isNotEmpty) {
      sections.add('## TESTS SNAPSHOT\n$tests');
    }

    final assets = (context.assetsSnapshot ?? '').trim();
    if (assets.isNotEmpty) {
      sections.add('## ASSETS LIST\n$assets');
    }

    final coreSnapshot = (context.coreSnapshot ?? '').trim();
    if ((normalizedFiles == null || normalizedFiles.isEmpty) && coreSnapshot.isNotEmpty) {
      sections.add('## PROJECT SNAPSHOT\n$coreSnapshot');
    }

    return sections.isEmpty ? null : sections;
  }

  static List<Map<String, dynamic>>? _parseConversationHistory(String? conversationHistoryJson) {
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

        out.add({
          'role': role,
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

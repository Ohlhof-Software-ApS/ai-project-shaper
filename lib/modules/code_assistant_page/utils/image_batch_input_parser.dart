// lib/modules/code_assistant_page/utils/image_batch_input_parser.dart

import 'dart:convert';

/// One item in a batch of prompts to generate images for.
class PromptBatchItem {
  final String prompt;
  final String? name;
  final int n;

  const PromptBatchItem({required this.prompt, this.name, this.n = 1});

  PromptBatchItem copyWith({String? prompt, String? name, int? n}) => PromptBatchItem(
        prompt: prompt ?? this.prompt,
        name: name ?? this.name,
        n: n ?? this.n,
      );
}

/// Utility to parse user input into a list of [PromptBatchItem]s.
///
/// Supported formats:
/// - JSON array of strings: ["cat", "robot monk"]
/// - JSON array of objects: [{"prompt":"cat","name":"kitty","n":2}, ...]
/// - Delimited text: semicolons or newlines separate prompts
class ImageBatchInputParser {
  ImageBatchInputParser._();

  /// Maximum number of items to process in one batch. Items beyond this cap
  /// are ignored and reported to the user.
  static const int maxBatch = 25;

  /// Parse [raw] into a list of PromptBatchItem. On malformed JSON, falls back
  /// to delimiter parsing.
  static List<PromptBatchItem> parse(String raw) {
    final input = raw.trim();
    if (input.isEmpty) return const <PromptBatchItem>[];

    if (input.startsWith('[')) {
      try {
        final dynamic decoded = jsonDecode(input);
        final items = fromJson(decoded);
        return items;
      } catch (_) {
        // fall back to delimiter parsing below
      }
    }

    return _parseDelimited(input);
  }

  /// Parses a JSON value that is either List<String> or List<Map> into items.
  static List<PromptBatchItem> fromJson(dynamic jsonValue) {
    if (jsonValue is List) {
      final List<PromptBatchItem> out = [];
      for (final e in jsonValue) {
        if (e is String) {
          final p = e.trim();
          if (p.isNotEmpty) out.add(PromptBatchItem(prompt: p));
        } else if (e is Map) {
          final map = Map<String, dynamic>.from(e);
          final prompt = (map['prompt'] ?? map['text'] ?? '').toString().trim();
          if (prompt.isEmpty) continue;
          final String? name = (map['name']?.toString().trim().isEmpty ?? true)
              ? null
              : map['name'].toString().trim();
          int n = 1;
          if (map.containsKey('n')) {
            final v = map['n'];
            if (v is num) n = v.toInt();
            if (v is String) n = int.tryParse(v) ?? 1;
          }
          if (n <= 0) n = 1;
          out.add(PromptBatchItem(prompt: prompt, name: name, n: n));
        }
      }
      return out;
    }
    return const <PromptBatchItem>[];
  }

  /// Split by semicolons and/or newlines.
  static List<PromptBatchItem> _parseDelimited(String input) {
    // Replace semicolons with newlines so both act as separators
    final normalized = input.replaceAll(';', '\n');
    final parts = normalized
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    return parts.map((p) => PromptBatchItem(prompt: p)).toList(growable: false);
  }

  /// Returns capped list and how many were truncated due to [maxBatch].
  static ({List<PromptBatchItem> items, int truncatedCount}) splitAndCap(String raw) {
    final items = parse(raw);
    if (items.length <= maxBatch) return (items: items, truncatedCount: 0);
    return (items: items.sublist(0, maxBatch), truncatedCount: items.length - maxBatch);
  }

  /// Returns a preview list of up to [max] items' prompts for UI.
  static List<String> truncatePreview(List<PromptBatchItem> items, {int max = 10}) {
    final n = items.length < max ? items.length : max;
    return List<String>.generate(n, (i) {
      final name = (items[i].name ?? '').trim();
      final head = items[i].prompt.trim();
      final short = head.length > 80 ? head.substring(0, 80) + '…' : head;
      if (name.isNotEmpty) return '$name: $short';
      return short;
    }, growable: false);
  }
}

import 'dart:convert';

/// Micro Shaper v2: tolerant JSON helpers shared by the v2 models — the same
/// forgiving style as the private helpers in `models/work_plan.dart`
/// (`_str`, `_intOf`, `_enumByName`), made public here so every v2 artifact
/// parses AI output and persisted files identically.
///
/// List helpers return GROWABLE lists on every path (also the empty one): a
/// caller may `..sort()` or `..add()` the result. Callers that want an
/// immutable list wrap it in `List.unmodifiable` themselves.
const JsonEncoder v2Pretty = JsonEncoder.withIndent('  ');

/// Trimmed string of anything (null → '').
String v2Str(dynamic raw) => (raw ?? '').toString().trim();

/// Integer of a number or numeric string, [fallback] otherwise.
int v2IntOf(dynamic raw, int fallback) {
  if (raw is num) return raw.toInt();
  return int.tryParse(v2Str(raw)) ?? fallback;
}

/// Boolean of bool / num / "true" / "1" / "yes", [fallback] otherwise.
bool v2Bool(dynamic raw, bool fallback) {
  if (raw == null) return fallback;
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  final s = v2Str(raw).toLowerCase();
  if (s == 'true' || s == '1' || s == 'yes') return true;
  if (s == 'false' || s == '0' || s == 'no') return false;
  return fallback;
}

/// Growable list of non-empty trimmed strings; a single string becomes a
/// one-item list, anything else an empty list.
List<String> v2StringList(dynamic raw) {
  if (raw is String) {
    final t = raw.trim();
    return t.isEmpty ? <String>[] : <String>[t];
  }
  if (raw is! List) return <String>[];
  return raw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
}

/// Growable list of ints; numbers and numeric strings accepted, garbage
/// dropped.
List<int> v2IntList(dynamic raw) {
  if (raw is num) return <int>[raw.toInt()];
  if (raw is String) {
    final v = int.tryParse(raw.trim());
    return v == null ? <int>[] : <int>[v];
  }
  if (raw is! List) return <int>[];
  final out = <int>[];
  for (final e in raw) {
    if (e is num) {
      out.add(e.toInt());
    } else {
      final v = int.tryParse(e.toString().trim());
      if (v != null) out.add(v);
    }
  }
  return out;
}

/// ISO-8601 date or null.
DateTime? v2DateOf(dynamic raw) {
  final s = v2Str(raw);
  if (s.isEmpty) return null;
  return DateTime.tryParse(s);
}

/// Enum by (case-insensitive) name, [fallback] when unknown.
T v2EnumByName<T extends Enum>(List<T> values, dynamic raw, T fallback) {
  final s = v2Str(raw).toLowerCase();
  for (final v in values) {
    if (v.name.toLowerCase() == s) return v;
  }
  return fallback;
}

/// Effective-root relative path normalization: backslashes → `/`, no `./`,
/// no leading or trailing slash.
String v2NormRel(String v) {
  var s = v.replaceAll('\\', '/').trim();
  while (s.startsWith('./')) {
    s = s.substring(2);
  }
  while (s.startsWith('/')) {
    s = s.substring(1);
  }
  while (s.endsWith('/') && s.length > 1) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

/// Splits large combined prompt text into logical discrete text entries.
///
/// This is primarily used to migrate legacy "single big string" project inputs
/// to the newer multi-entry payload style expected by AI providers.
///
/// Recognized file entry marker format:
///   //beginning of new file. file name: <path>
///
/// Behavior:
/// - If no marker is found, returns a single trimmed entry (or empty list).
/// - If markers are found:
///   - optional leading text before the first marker becomes its own entry
///   - each file block from one marker up to the next marker becomes one entry
class InputEntrySplitter {
  InputEntrySplitter._();

  static final RegExp _fileMarkerExp = RegExp(
    r'^[ \t]*//beginning of new file\. file name: .*$',
    multiLine: true,
  );

  static List<String> splitToEntries(String raw) {
    final source = raw;
    if (source.trim().isEmpty) return const <String>[];

    final matches = _fileMarkerExp.allMatches(source).toList(growable: false);
    if (matches.isEmpty) {
      final only = source.trim();
      return only.isEmpty ? const <String>[] : <String>[only];
    }

    final result = <String>[];

    // Prefix (free-form instructions/prompts) before first file marker.
    final firstStart = matches.first.start;
    if (firstStart > 0) {
      final prefix = source.substring(0, firstStart).trim();
      if (prefix.isNotEmpty) result.add(prefix);
    }

    // Each marker + following content until next marker.
    for (int i = 0; i < matches.length; i++) {
      final start = matches[i].start;
      final end = (i + 1 < matches.length) ? matches[i + 1].start : source.length;
      final chunk = source.substring(start, end).trim();
      if (chunk.isNotEmpty) result.add(chunk);
    }

    return result;
  }
}

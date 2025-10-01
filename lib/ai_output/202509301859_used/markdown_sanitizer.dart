// markdown_sanitizer.dart

class MarkdownSanitizer {
  String stripMarkdown(String input) {
    var text = input
        .replaceAll(RegExp(r"```[\s\S]*?```", multiLine: true), ' ')
        .replaceAll(RegExp(r"`([^`]*)`"), r"$1")
        .replaceAll(RegExp(r"^\s{0,3}#{1,6}\s+", multiLine: true), '')
        .replaceAll(RegExp(r"\*\*|__|\*|_"), '')
        .replaceAll(RegExp(r"^>\s?", multiLine: true), '')
        .replaceAll(RegExp(r"^\s*[-+*]\s+", multiLine: true), '• ')
        .replaceAll(RegExp(r"^\s*\d+\.\s+", multiLine: true), '• ')
        .replaceAll(RegExp(r"\[([^\]]+)\]\([^\)]+\)"), r"$1");
    text = text.replaceAll(RegExp(r"\n{3,}"), '\n\n');
    return collapseWhitespace(text.trim());
  }

  String collapseWhitespace(String input) => input.replaceAll(RegExp(r"\s+"), ' ').trim();

  String sanitizeText(String input, {int? maxLen}) {
    final stripped = stripMarkdown(input);
    if (maxLen == null) return stripped;
    return stripped.substring(0, stripped.length < maxLen ? stripped.length : maxLen);
  }
}

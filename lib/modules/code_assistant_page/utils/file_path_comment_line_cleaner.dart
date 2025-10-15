import 'dart:core';

//TODO update the logic to check for outdated file path comments as well. An outdated path still ends with .dart and has a bunch of folders being separated by /. For example assuming this file was one named differently and had this written as old filepath in a comment // lib/old_output/features/example/comment_cleaner.dart and should be removed, as well as (actual relative path of this file) lib/modules/code_assistant_page/utils/file_path_comment_line_cleaner.dart. Add a debug print call to print all the lines being identified and removed by the logic.

/// Utility to remove comment lines that embed a file path reference.
///
/// It focuses on lines that:
/// - are comment lines starting with '//' (allowing any leading spaces or tabs), and
/// - contain the provided file path in any of these forms:
///   - absolute path using forward slashes
///   - absolute path using backslashes
///   - lib-relative path (e.g. 'lib/...') using forward slashes
///   - lib-relative path using backslashes
class FilePathCommentLineCleaner {
  const FilePathCommentLineCleaner._();

  /// Removes lines from [content] that both start with '//' (after trimming left whitespace)
  /// and contain [filePath] (absolute) or its lib-relative form.
  static String removeLinesWithFilePathComments(String content, String filePath) {
    final absFwd = _toForwardSlashes(filePath);
    final absBack = _toBackslashes(filePath);

    final relLibFwd = _extractLibRelativePath(absFwd);
    final relLibBack = relLibFwd != null ? _toBackslashes(relLibFwd) : null;

    final lines = content.split(RegExp(r'\r?\n'));

    final filtered = lines.where((line) {
      final trimmedLeft = line.replaceFirst(RegExp(r'^[ \t]*'), '');
      final isCommentLine = trimmedLeft.startsWith('//');
      if (!isCommentLine) return true; // Only remove comment lines

      bool containsPath = false;
      if (absFwd.isNotEmpty && trimmedLeft.contains(absFwd)) containsPath = true;
      if (!containsPath && absBack.isNotEmpty && trimmedLeft.contains(absBack)) containsPath = true;
      if (!containsPath && relLibFwd != null && trimmedLeft.contains(relLibFwd)) containsPath = true;
      if (!containsPath && relLibBack != null && trimmedLeft.contains(relLibBack)) containsPath = true;

      return !containsPath; // keep the line when it doesn't contain a path
    }).join('\n');

    return filtered;
  }

  static String _toForwardSlashes(String p) => p.replaceAll('\\', '/');
  static String _toBackslashes(String p) => p.replaceAll('/', '\\');

  /// Extracts the lib-relative path from [forwardPath] if present.
  /// Expects [forwardPath] to use forward slashes.
  /// Returns something like 'lib/dir/file.dart' or null if not found.
  static String? _extractLibRelativePath(String forwardPath) {
    final match = RegExp(r'(?:^|/)(lib/.*)$').firstMatch(forwardPath);
    return match?.group(1);
  }
}

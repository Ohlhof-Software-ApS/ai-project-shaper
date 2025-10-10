// file name: lib/modules/editor_browser/data/utils/todo_detector.dart

/// Utility to detect TODO comments in source files.
///
/// Rules:
/// - The line must start with a single-line comment: //, /// or more slashes.
/// - Arbitrary leading spaces or tabs are allowed before the slashes.
/// - Arbitrary spaces/tabs are allowed between the slashes and TODO.
/// - TODO must be uppercase and followed by at least one non-whitespace character
///   (so just "// TODO" without a message does not count).
class TodoDetector {
  TodoDetector._();

  // Matches lines like:
  //   //TODO fix this
  //   //  TODO: fix this
  //   	//   TODO fix
  //   /// TODO something
  static final RegExp _todoLineStartExp = RegExp(r'^[ \t]*\/\/+[ \t]*TODO\b[ \t]*\S');

  /// Returns true if the given [line] is a TODO comment line as defined above.
  static bool isTodoLine(String line) {
    if (line.isEmpty) return false;
    return _todoLineStartExp.hasMatch(line);
    }
}

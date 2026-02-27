/// Utility to detect QUESTION comments in source files.
///
/// Rules:
/// - The line must start with a single-line comment: //, /// or more slashes.
/// - Arbitrary leading spaces or tabs are allowed before the slashes.
/// - Arbitrary spaces/tabs are allowed between the slashes and QUESTION.
/// - QUESTION must be uppercase and followed by at least one non-whitespace character
///   (so just "// QUESTION" without a message does not count).
class QuestionDetector {
  QuestionDetector._();

  // Matches lines like:
  //   //QUESTION why is this like that?
  //   //  QUESTION: investigate
  //   /// QUESTION something
  static final RegExp _questionLineStartExp = RegExp(r'^[ \t]*\/\/+[ \t]*QUESTION\b[ \t]*\S');

  /// Returns true if the given [line] is a QUESTION comment line as defined above.
  static bool isQuestionLine(String line) {
    if (line.isEmpty) return false;
    return _questionLineStartExp.hasMatch(line);
  }
}

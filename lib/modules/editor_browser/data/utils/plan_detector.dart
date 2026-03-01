/// Utility to detect PLAN comments in source files.
///
/// Rules:
/// - The line must start with a single-line comment: //, /// or more slashes.
/// - Arbitrary leading spaces or tabs are allowed before the slashes.
/// - Arbitrary spaces/tabs are allowed between the slashes and PLAN.
/// - PLAN must be uppercase and followed by at least one non-whitespace character
///   (so just "// PLAN" without a message does not count).
class PlanDetector {
  PlanDetector._();

  // Matches lines like:
  //   //PLAN roadmap
  //   //  PLAN: steps
  //   /// PLAN something
  static final RegExp _planLineStartExp = RegExp(r'^[ \t]*\/\/+[ \t]*PLAN\b[ \t]*\S');

  /// Returns true if the given [line] is a PLAN comment line as defined above.
  static bool isPlanLine(String line) {
    if (line.isEmpty) return false;
    return _planLineStartExp.hasMatch(line);
  }
}

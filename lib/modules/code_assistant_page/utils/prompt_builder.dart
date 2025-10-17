import '../models/image_context_settings.dart';

class PromptBuilder {
  static String _normalizeSubject(String input) {
    final i = input.trim();
    if (i.isEmpty) return 'an image';
    // Make sure we don't start with verbs that contradict structure
    return i;
  }

  /// Composes a single, structured prompt string for image generation.
  /// Incorporates subject + context sections for better controllability.
  static String composeImagePrompt(String userInput, ImageContextSettings? settings) {
    final subject = _normalizeSubject(userInput);
    final sb = StringBuffer()
      ..writeln('Create an image of: $subject')
      ..writeln('Requirements:');

    if (settings != null && !settings.isNeutral) {
      final sections = settings.toPromptSections();
      for (final entry in sections.entries) {
        if (entry.value.isEmpty) continue;
        sb.writeln('- ${entry.key}: ${entry.value.join(', ')}');
      }
    }

    // Universal guidance for many models
    sb
      ..writeln('- Output: high-resolution PNG, sharp details, coherent anatomy/structure')
      ..writeln('- Composition policy: prioritize subject clarity, avoid busy backgrounds unless specified');

    return sb.toString().trim();
  }

  /// For rating we want a requirement text that includes the desired properties
  static String composeImageRequirementsForRating(String userInput, ImageContextSettings? settings) {
    final subject = _normalizeSubject(userInput);
    final sb = StringBuffer()
      ..writeln('Subject: $subject')
      ..writeln('Desired properties to rate against:');

    if (settings != null && !settings.isNeutral) {
      final sections = settings.toPromptSections();
      for (final entry in sections.entries) {
        if (entry.value.isEmpty) continue;
        sb.writeln('- ${entry.key}: ${entry.value.join(', ')}');
      }
    }

    return sb.toString().trim();
  }
}

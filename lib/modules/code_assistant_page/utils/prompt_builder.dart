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
    final sb = StringBuffer()..writeln(subject);

    // if (settings != null && !settings.isNeutral) {
    //   final sections = settings.toPromptSections();
    //   for (final entry in sections.entries) {
    //     if (entry.value.isEmpty) continue;
    //     sb.writeln('- ${entry.key}: ${entry.value.join(', ')}');
    //   }
    // }

    // Universal guidance for many models
    // sb.writeln(
    //     'HD cel-shaded, hand-painted look with a somber, moody atmosphere; painterly brush textures; crisp silhouettes; shallow depth of field; soft rim-light background; subject must be high-contrast vs background;');
    sb.writeln(
        'Character-focused portrait (waist-up or ¾; subject ~75% of frame). Bright key light, soft fill, subtle warm rim for edge separation; lifted midtones and readable facial lines. Muted, desaturated, defocused background with light mist; environment hints only. Crisp silhouette, painterly brush texture; no border.');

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

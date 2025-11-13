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
    // sb.writeln(
    //     'Character-focused portrait (waist-up or ¾; subject ~75% of frame). Bright key light, soft fill, subtle warm rim for edge separation; lifted midtones and readable facial lines. Muted, desaturated, defocused background with light mist; environment hints only. Crisp silhouette, painterly brush texture; no border.');
    // sb.writeln(
    //     'Graphic cel-shade planes with firm ink-like edges; readable highlights on face/hands. Background reduced to soft vignette + haze, low-contrast color wash; minimal props; tight crop; strong subject separation; painterly texture retained; no border.');
    // sb.writeln(
    //     'Stage-lit subject: frontal spotlight, gentle bounce fill, cool back rim; micro-texture intact. Background abstracted to soft bokeh shapes and subdued palette; strong negative space around silhouette; clean outline; painterly finish; no border.');
    // sb.writeln(
    //     'Character-first portrait (waist-up or ¾; ~75% frame). Bright key + soft fill, warm rim; lifted midtones, crisp speculars. Background muted, desaturated, shallow DOF and light mist; clear negative space; crisp silhouette; painterly brushes; no border.');
    // sb.writeln(
    //     'Graphic cel-shade planes with firm ink-like edges; Bright key + soft fill, warm rim; lifted midtones, crisp speculars. Background muted, desaturated, shallow DOF and light mist; clear negative space; crisp silhouette; painterly brushes; no border.');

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

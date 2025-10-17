class ImageContextSettings {
  final String id;
  final String name;
  final String description;

  // Split prompt fields for better control
  final String style;
  final String palette;
  final String mood;
  final String composition;
  final String lighting;
  final String camera;
  final String texture;
  final String quality;
  final String negative;

  const ImageContextSettings({
    required this.id,
    required this.name,
    required this.description,
    this.style = '',
    this.palette = '',
    this.mood = '',
    this.composition = '',
    this.lighting = '',
    this.camera = '',
    this.texture = '',
    this.quality = '',
    this.negative = '',
  });

  bool get isNeutral => id == 'none';

  Map<String, List<String>> toPromptSections() {
    final Map<String, List<String>> sections = {};

    void add(String title, String value) {
      final v = value.trim();
      if (v.isEmpty) return;
      sections[title] = v.split(';').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    }

    add('Style', style);
    add('Palette', palette);
    add('Mood', mood);
    add('Composition', composition);
    add('Lighting', lighting);
    add('Camera', camera);
    add('Texture', texture);
    add('Quality', quality);
    if (negative.trim().isNotEmpty) {
      sections['Avoid'] = negative
          .split(';')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    return sections;
  }
}

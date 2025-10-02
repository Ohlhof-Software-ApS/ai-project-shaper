/// Represents an AI project located under the projects root folder.
///
/// Fields:
/// - [name]: folder name of the project (usually snake_case)
/// - [path]: absolute path to the project folder
/// - [summaryMarkdown]: content of summary.md in the project root (may be empty)
class ProjectInfo {
  const ProjectInfo({
    required this.name,
    required this.path,
    this.summaryMarkdown = '',
  });

  final String name;
  final String path;
  final String summaryMarkdown;

  /// A convenience preview snippet extracted from [summaryMarkdown].
  String get summaryPreview {
    final text = summaryMarkdown.trim();
    if (text.isEmpty) return 'No summary provided';
    // Return first paragraph up to ~200 chars.
    final firstParagraph = text.split(RegExp(r"\n\s*\n")).first.trim();
    if (firstParagraph.length <= 200) return firstParagraph;
    return '${firstParagraph.substring(0, 200).trimRight()}…';
  }

  ProjectInfo copyWith({String? name, String? path, String? summaryMarkdown}) {
    return ProjectInfo(
      name: name ?? this.name,
      path: path ?? this.path,
      summaryMarkdown: summaryMarkdown ?? this.summaryMarkdown,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ProjectInfo &&
        other.name == name &&
        other.path == path &&
        other.summaryMarkdown == summaryMarkdown;
  }

  @override
  int get hashCode => Object.hash(name, path, summaryMarkdown);
}

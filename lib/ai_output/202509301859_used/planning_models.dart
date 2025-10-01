// planning_models.dart

enum ProposalType { updateProject, autoComplete }

class FeatureItem {
  final String id;
  final String name;
  final String description;
  final bool isCore;
  const FeatureItem({
    required this.id,
    required this.name,
    required this.description,
    required this.isCore,
  });

  FeatureItem copyWith({
    String? id,
    String? name,
    String? description,
    bool? isCore,
  }) {
    return FeatureItem(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      isCore: isCore ?? this.isCore,
    );
  }
}

class Proposal {
  final String id;
  final ProposalType type;
  final String proposedDescription;
  final List<FeatureItem> proposedFeatures;
  final DateTime createdAt;
  final String? fromPrompt;

  Proposal({
    required this.id,
    required this.type,
    required this.proposedDescription,
    required this.proposedFeatures,
    required this.createdAt,
    this.fromPrompt,
  });
}

class RatingResult {
  final double score;
  final String reasoning;
  final String guidance;
  final DateTime timestamp;

  RatingResult({
    required this.score,
    required this.reasoning,
    required this.guidance,
    required this.timestamp,
  });
}

class UpdateResult {
  final String updatedDescription;
  final List<FeatureItem> updatedFeatures;
  UpdateResult({
    required this.updatedDescription,
    required this.updatedFeatures,
  });
}

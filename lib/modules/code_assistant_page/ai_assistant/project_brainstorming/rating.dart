class Rating {
  final double score; // 0.0 .. 10.0
  final String reasoning; // short justification
  final List<String> feedback; // actionable improvement items
  final List<String> questions; // clarifying questions

  Rating({
    required this.score,
    required this.reasoning,
    required this.feedback,
    List<String>? questions,
  }) : questions = questions ?? const [];

  factory Rating.fromJson(Map<String, dynamic> json) {
    return Rating(
      score: (json['score'] as num).toDouble(),
      reasoning: json['reasoning'] as String,
      feedback: (json['feedback'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      questions: (json['questions'] as List?)?.map((e) => e.toString()).toList() ?? const [],
    );
  }

  Map<String, dynamic> toJson() => {
    'score': score,
    'reasoning': reasoning,
    'feedback': feedback,
    'questions': questions,
  };
}

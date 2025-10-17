import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';

enum ProjectInitiationStep {
  input, // name + description input
  feedback, // show rating < 4.0 and ask for update
  summaryReview, // show summary + modules, ask confirm or revise
  creating, // file operations
  success, // done
  error, // show error
}

class ProjectInitiationState {
  final ProjectInitiationStep step;
  final String name;
  final String description;
  final Rating? rating;
  final Summary? summary;
  final bool isBusy;
  final String? errorMessage;

  const ProjectInitiationState({
    required this.step,
    required this.name,
    required this.description,
    this.rating,
    this.summary,
    this.isBusy = false,
    this.errorMessage,
  });

  ProjectInitiationState copyWith({
    ProjectInitiationStep? step,
    String? name,
    String? description,
    Rating? rating,
    Summary? summary,
    bool? isBusy,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ProjectInitiationState(
      step: step ?? this.step,
      name: name ?? this.name,
      description: description ?? this.description,
      rating: rating ?? this.rating,
      summary: summary ?? this.summary,
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  factory ProjectInitiationState.initial() => const ProjectInitiationState(
        step: ProjectInitiationStep.input,
        name: '',
        description: '',
        rating: null,
        summary: null,
        isBusy: false,
        errorMessage: null,
      );
}

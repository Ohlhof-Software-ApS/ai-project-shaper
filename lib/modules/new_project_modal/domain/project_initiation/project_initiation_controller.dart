import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:flutter/foundation.dart';

import 'project_file_system.dart';
import 'project_initiation_state.dart';

class ProjectInitiationController extends ChangeNotifier {
  final AiDataSource _ai;
  final ProjectFileSystem _fs;
  final String _projectsFolderPath;
  final String _templateFolderName;

  ProjectInitiationState _state = ProjectInitiationState.initial();
  ProjectInitiationState get state => _state;

  static final RegExp _nameRegex = RegExp(r'^[a-z0-9_]+$');

  ProjectInitiationController({
    required AiDataSource ai,
    required ProjectFileSystem fs,
    required String projectsFolderPath,
    String templateFolderName = '_example',
  })  : _ai = ai,
        _fs = fs,
        _projectsFolderPath = projectsFolderPath,
        _templateFolderName = templateFolderName;

  void updateName(String name) {
    _state = _state.copyWith(name: name, clearError: true);
    notifyListeners();
  }

  void updateDescription(String description) {
    _state = _state.copyWith(description: description, clearError: true);
    notifyListeners();
  }

  Future<void> submitInitialInput() async {
    // Validate name
    final name = state.name.trim();
    if (name.isEmpty || !_nameRegex.hasMatch(name)) {
      _setError('Project name must contain only lowercase letters, numbers, and underscores.');
      return;
    }

    final description = state.description.trim();
    if (description.isEmpty) {
      _setError('Please provide a short project description.');
      return;
    }

    _setBusy(step: ProjectInitiationStep.input);

    try {
      final rating = await _ai.rateInput(description);
      if (rating.score < 4.0) {
        _state = _state.copyWith(
          step: ProjectInitiationStep.feedback,
          rating: rating,
          isBusy: false,
        );
        notifyListeners();
        return;
      }

      // Good enough, create summary
      final summary = await _ai.createSummary(newPrompt: description);
      _state = _state.copyWith(
        step: ProjectInitiationStep.summaryReview,
        summary: summary,
        rating: rating,
        isBusy: false,
      );
      notifyListeners();
    } catch (e) {
      _setError('Failed to contact AI service: $e');
    }
  }

  Future<void> reRateAndMaybeSummarize() async {
    final description = state.description.trim();
    if (description.isEmpty) {
      _setError('Please update the description before re-rating.');
      return;
    }

    _setBusy(step: ProjectInitiationStep.feedback);

    try {
      final rating = await _ai.rateInput(description);
      if (rating.score < 4.0) {
        _state = _state.copyWith(
          step: ProjectInitiationStep.feedback,
          rating: rating,
          isBusy: false,
        );
        notifyListeners();
        return;
      }

      final summary = await _ai.createSummary(
        newPrompt: description,
        existingSummary: state.summary?.optimizedDescription,
      );
      _state = _state.copyWith(
        step: ProjectInitiationStep.summaryReview,
        rating: rating,
        summary: summary,
        isBusy: false,
      );
      notifyListeners();
    } catch (e) {
      _setError('Failed to re-rate or create summary: $e');
    }
  }

  Future<void> regenerateSummaryOnly() async {
    final description = state.description.trim();
    if (description.isEmpty) {
      _setError('Description cannot be empty.');
      return;
    }

    _setBusy(step: ProjectInitiationStep.summaryReview);
    try {
      final summary = await _ai.createSummary(
        newPrompt: description,
        existingSummary: state.summary?.optimizedDescription,
      );
      _state = _state.copyWith(summary: summary, isBusy: false);
      notifyListeners();
    } catch (e) {
      _setError('Failed to regenerate summary: $e');
    }
  }

  void reviseFromSummary() {
    // Go back to feedback editor, keeping last rating (as guidance) if present.
    _state = _state.copyWith(
        step: ProjectInitiationStep.feedback,
        clearError: true,
        description: _state.summary!.optimizedDescription);
    notifyListeners();
  }

  Future<void> approveAndCreateProject() async {
    final summary = state.summary;
    if (summary == null) {
      _setError('No approved summary to create project from.');
      return;
    }

    _setBusy(step: ProjectInitiationStep.creating);

    try {
      final createdPath = await _fs.createProjectFromTemplate(
        projectsFolderPath: _projectsFolderPath,
        templateFolderName: _templateFolderName,
        projectName: state.name.trim(),
        readmeMarkdown: summary.markdownDescription,
        modules: summary.modules,
      );

      _state = _state.copyWith(
        step: ProjectInitiationStep.success,
        isBusy: false,
        errorMessage: 'Created at: ' + createdPath,
      );
      notifyListeners();
    } catch (e) {
      _setError('Failed to create project: $e');
    }
  }

  void _setBusy({required ProjectInitiationStep step}) {
    _state = _state.copyWith(step: step, isBusy: true, clearError: true);
    notifyListeners();
  }

  void _setError(String message) {
    _state = _state.copyWith(step: ProjectInitiationStep.error, isBusy: false, errorMessage: message);
    notifyListeners();
  }
}

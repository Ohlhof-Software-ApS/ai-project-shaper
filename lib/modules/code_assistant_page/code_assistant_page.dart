//file name: code_assistant_page.dart

import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/project_planning/code_results_new/code_evaluation_result.dart';
import 'package:ai_project_shaper/random_widgets/module_modal_button/modal_presentation.dart';
import 'package:ai_project_shaper/random_widgets/project_modal_button/project_picker_model_button.dart';
import 'package:ai_project_shaper/modules/editor_browser/presentation/widgets/editor_file_picker_button.dart';

// import 'package:ai_project_shaper/modules/editor_browser/presentation/widgets/editor_file_picker_button.dart';
import 'package:ai_project_shaper/main.dart';
import 'package:ai_project_shaper/project_planning/code_results_new/code_result.dart';
import 'package:ai_project_shaper/project_planning/code_results_new/code_update_result.dart';
import 'package:ai_project_shaper/project_planning/generated/ai_data_source.dart';
import 'package:ai_project_shaper/project_planning/generated/openai_data_source.dart';
import 'package:ai_project_shaper/random_widgets/module_modal_button/show_modules_button.dart';
import 'package:flutter/material.dart';

import 'ui/code_assistant/growing_multiline_field.dart';
import 'ui/code_assistant/job_list.dart';
import 'ui/code_assistant/job_manager.dart';
import 'ui/code_assistant/job_models.dart';

/// Page: prompt input + multiple generation buttons; supports parallel jobs with a job list.
class AiCodeAssistantPage extends StatefulWidget {
  /// Provide your async code generator. It receives the prompt and returns a CodeResult or CodeUpdateResult.
  const AiCodeAssistantPage({
    super.key,
    this.onGenerateUi = _uiGenerator,
    this.onGenerateFunctionality = _functionalityGenerator,
    this.onGenerateRefactoring = _refactoringGenerator,
    this.onGenerateUpdatedCode = _updateCodeGenerator,
    this.onGenerateAllInOne = _allInOneCodeGenerator,
    this.onGenerateAllInOneGame = _allInOneGameCodeGenerator,
    this.onGenerateCodeEvaluation = _codeEvaluationGenerator,
  });

  final Future<CodeResult> Function(String prompt) onGenerateUi;
  final Future<CodeResult> Function(String prompt) onGenerateFunctionality;
  final Future<CodeUpdateResult> Function(String prompt) onGenerateRefactoring;
  final Future<CodeUpdateResult> Function(String prompt) onGenerateUpdatedCode;
  final Future<CodeUpdateResult> Function(String prompt) onGenerateAllInOne;
  final Future<CodeUpdateResult> Function(String prompt) onGenerateAllInOneGame;
  final Future<CodeEvaluationResult> Function(String prompt) onGenerateCodeEvaluation;

  static Future<CodeResult> _uiGenerator(String prompt) async {
    final AiDataSource ds = OpenAiDataSource(apiKey: kOpenAiApiKey);
    final result = await ds.codeUi(prompt);
    return result;
  }

  static Future<CodeResult> _functionalityGenerator(String prompt) async {
    final AiDataSource ds = OpenAiDataSource(apiKey: kOpenAiApiKey);
    final result = await ds.codeFunctionality(prompt);
    return result;
  }

  static Future<CodeUpdateResult> _refactoringGenerator(String prompt) async {
    final AiDataSource ds = OpenAiDataSource(apiKey: kOpenAiApiKey);
    final result = await ds.askForRefactoring(prompt);
    return result;
  }

  static Future<CodeUpdateResult> _updateCodeGenerator(String prompt) async {
    final AiDataSource ds = OpenAiDataSource(apiKey: kOpenAiApiKey);
    final result = await ds.continueCode(prompt);
    return result;
  }

  static Future<CodeUpdateResult> _allInOneCodeGenerator(String prompt) async {
    final AiDataSource ds = OpenAiDataSource(apiKey: kOpenAiApiKey);
    final result = await ds.codeAllInOne(prompt);
    return result;
  }

  static Future<CodeUpdateResult> _allInOneGameCodeGenerator(String prompt) async {
    final AiDataSource ds = OpenAiDataSource(apiKey: kOpenAiApiKey);
    final result = await ds.codeAllInOneGame(prompt);
    return result;
  }

  static Future<CodeEvaluationResult> _codeEvaluationGenerator(String prompt) async {
    final AiDataSource ds = OpenAiDataSource(apiKey: kOpenAiApiKey);
    final result = await ds.evaluateCode(prompt);
    return result;
  }

  @override
  State<AiCodeAssistantPage> createState() => _AiCodeAssistantPageState();
}

class _AiCodeAssistantPageState extends State<AiCodeAssistantPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  late final AiCodeJobManager _jobManager;

  @override
  void initState() {
    super.initState();
    _jobManager = AiCodeJobManager();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _jobManager.dispose();
    super.dispose();
  }

  void _startJob(JobType type, String prompt) {
    if (prompt.trim().isEmpty) return;

    // Snapshot current path at the time the job starts.
    final basePath = '$currentGlobalEditorRootPath/ai_output';

    Future<dynamic> Function(String) generator;
    switch (type) {
      case JobType.ui:
        generator = (p) => widget.onGenerateUi(p);
        break;
      case JobType.functionality:
        generator = (p) => widget.onGenerateFunctionality(p);
        break;
      case JobType.refactor:
        generator = (p) => widget.onGenerateRefactoring(p);
        break;
      case JobType.update:
        generator = (p) => widget.onGenerateUpdatedCode(p);
        break;
      case JobType.allInOne:
        generator = (p) => widget.onGenerateAllInOne(p);
        break;
      case JobType.allInOneGame:
        generator = (p) => widget.onGenerateAllInOneGame(p);
        break;
      case JobType.evaluate:
        generator = (p) => widget.onGenerateCodeEvaluation(p);
    }

    _jobManager.startJob(
      type: type,
      prompt: prompt,
      generator: generator,
      basePathSnapshot: basePath,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
        title: ProjectPickerButton(
          presentation: ModalPresentation.fullScreen,
          onProjectSelected: (value) {
            currentGlobalEditorRootPath = '${value.path}/lib';
          },
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Expanded(
              child: Card(
                elevation: 2,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: GrowingMultilineField(
                          controller: _controller,
                          focusNode: _focusNode,
                          hintText: 'Describe the Flutter page/class/widget you want generated…',
                          minLines: 8,
                          maxHeight: 380,
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 220,
                        child: Column(
                          children: [
                            const Spacer(),
                            _actionButton(
                              icon: Icons.all_inclusive,
                              label: 'Generate All in One',
                              onPressed: () => _startJob(JobType.allInOneGame, _controller.text.trim()),
                              isBusy: _jobManager.isBusy,
                            ),
                            const SizedBox(height: 8),
                            // _actionButton(
                            //   icon: Icons.all_inclusive,
                            //   label: 'Generate All in One',
                            //   onPressed: () => _startJob(JobType.allInOne, _controller.text.trim()),
                            //   isBusy: _jobManager.isBusy,
                            // ),
                            // const SizedBox(height: 8),
                            // _actionButton(
                            //   icon: Icons.auto_awesome,
                            //   label: 'Generate UI',
                            //   onPressed: () => _startJob(JobType.ui, _controller.text.trim()),
                            //   isBusy: _jobManager.isBusy,
                            // ),
                            // const SizedBox(height: 8),
                            // _actionButton(
                            //   icon: Icons.extension,
                            //   label: 'Generate functionality',
                            //   onPressed: () => _startJob(JobType.functionality, _controller.text.trim()),
                            //   isBusy: _jobManager.isBusy,
                            // ),
                            // const SizedBox(height: 8),
                            // _actionButton(
                            //   icon: Icons.build_circle,
                            //   label: 'Ask for Refactoring',
                            //   onPressed: () => _startJob(JobType.refactor, _controller.text.trim()),
                            //   isBusy: _jobManager.isBusy,
                            // ),
                            // const SizedBox(height: 8),
                            // _actionButton(
                            //   icon: Icons.playlist_add,
                            //   label: 'Continue implementation',
                            //   onPressed: () => _startJob(JobType.update, _controller.text.trim()),
                            //   isBusy: _jobManager.isBusy,
                            // ),
                            const SizedBox(height: 8),
                            EditorFilePickerButton(
                              onFilesPicked: (List<String> filePaths) async {
                                String generatedPrompt = '';
                                for (final filePath in filePaths) {
                                  final file = File(filePath);
                                  final fileName = filePath.split('/').last;
                                  final content = await file.readAsString();
                                  generatedPrompt +=
                                      '//BEGINNING OF NEW FILE :\n//file name: $filePath\n\n$content\n\n//END OF FILE\n\n';
                                }
                                //
                                _startJob(JobType.update, generatedPrompt);
                              },
                              // Multiple jobs are allowed; keep UI responsive. We'll show busy state but don't disable.
                              isGenerating: _jobManager.isBusy,
                            ),
                            const SizedBox(height: 8),
                            EditorFilePickerButton(
                              label: 'Pick files to evaluate',
                              onFilesPicked: (List<String> filePaths) async {
                                String generatedPrompt = '';
                                for (final filePath in filePaths) {
                                  final file = File(filePath);
                                  final fileName = filePath.split('/').last;
                                  final content = await file.readAsString();
                                  generatedPrompt +=
                                      '//BEGINNING OF NEW FILE :\n//file name: $filePath\n\n$content\n\n//END OF FILE\n\n';
                                }
                                //
                                _startJob(JobType.evaluate, generatedPrompt);
                              },
                              // Multiple jobs are allowed; keep UI responsive. We'll show busy state but don't disable.
                              isGenerating: _jobManager.isBusy,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            JobList(manager: _jobManager),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (cotext) => Scaffold(
                        appBar: AppBar(),
                        body: Container(),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.arrow_forward_ios),
                  label: const Text('To test page'),
                ),
                const SizedBox(width: 16),
                const ShowModulesButton(
                  presentation: ModalPresentation.fullScreen,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    required bool isBusy,
  }) {
    // Buttons remain enabled to allow parallel jobs; we just show an inline progress when any job is running.
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        icon: isBusy
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(icon),
        label: Text(label),
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}

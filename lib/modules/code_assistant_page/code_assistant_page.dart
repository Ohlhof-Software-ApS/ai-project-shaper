import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/conversation.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/qa_agentic_settings.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/code_file_import_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/structured_input_normalizer.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/conversations_selector.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/visual_review_dialog.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/marker_comment_cleaner.dart';
import 'package:ai_project_shaper/modules/editor_browser/presentation/widgets/editor_file_picker_button.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';
import 'package:ai_project_shaper/modules/git/ui/git_tool_page.dart';
import 'package:ai_project_shaper/random_widgets/module_modal_button/modal_presentation.dart';
import 'package:flutter/material.dart';

import 'widgets/growing_multiline_field.dart';
import 'widgets/job_list.dart';
import 'utils/job_manager.dart';
import 'utils/job_models.dart';
import 'widgets/artwork_context_button.dart';
import 'data/artwork_presets.dart';
import 'models/image_context_settings.dart';
import 'utils/prompt_builder.dart';
import 'utils/global_job_starter.dart';
import 'widgets/image_mask_editor_page.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/random_widgets/project_modal_button/project_picker_model_button.dart';
import 'widgets/job_result_viewer.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'utils/image_batch_input_parser.dart';
import 'ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'widgets/assets_image_viewer_page.dart';
import 'utils/project_config.dart';
import 'ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/context_images_selector.dart';
import 'utils/qa_workflow_orchestrator.dart';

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
    this.onGenerateAllInOneWeb = _allInOneWebCodeGenerator,
    this.onGenerateCodeEvaluation = _codeEvaluationGenerator,
    this.onCreateImage = _createImageGenerator,
    this.onRateImage = _rateImageGenerator,
    this.onGenerateGeneric = _genericGenerator,
  });

  final Future<CodeResult> Function(String prompt, List<ContextImage>? contextImages) onGenerateUi;
  final Future<CodeResult> Function(String prompt, List<ContextImage>? contextImages) onGenerateFunctionality;
  final Future<CodeUpdateResult> Function(String prompt, List<ContextImage>? contextImages)
      onGenerateRefactoring;
  final Future<CodeUpdateResult> Function(String prompt, List<ContextImage>? contextImages)
      onGenerateUpdatedCode;
  final Future<CodeUpdateResult> Function(String prompt, List<ContextImage>? contextImages)
      onGenerateAllInOne;
  final Future<CodeUpdateResult> Function(String prompt, List<ContextImage>? contextImages)
      onGenerateAllInOneGame;
  final Future<CodeUpdateResult> Function(String prompt, List<ContextImage>? contextImages)
      onGenerateAllInOneWeb;
  final Future<CodeEvaluationResult> Function(String prompt, List<ContextImage>? contextImages)
      onGenerateCodeEvaluation;

  // New: image generation
  final Future<ImageResult> Function(String prompt, List<ContextImage>? contextImages) onCreateImage;
  // New: image rating
  final Future<ImageRatingResult> Function(
      String imageBase64, String requirements, List<ContextImage>? contextImages) onRateImage;
  // New: generic prompt
  final Future<SimpleTextResult> Function(String prompt, List<ContextImage>? contextImages) onGenerateGeneric;

  static Future<CodeResult> _uiGenerator(String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.codeUi(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeResult> _functionalityGenerator(String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.codeFunctionality(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeUpdateResult> _refactoringGenerator(
      String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.askForRefactoring(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeUpdateResult> _updateCodeGenerator(
      String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.continueCode(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeUpdateResult> _allInOneCodeGenerator(
      String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.codeAllInOne(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeUpdateResult> _allInOneGameCodeGenerator(
      String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.codeAllInOneGame(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeUpdateResult> _allInOneWebCodeGenerator(
      String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.codeAllInOneWeb(prompt, contextImages: contextImages);
    return result;
  }

  static Future<CodeEvaluationResult> _codeEvaluationGenerator(
      String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.evaluateCode(prompt, contextImages: contextImages);
    return result;
  }

  static Future<ImageResult> _createImageGenerator(String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferredImageGenerator();
    try {
      return await ds.createImage(prompt, contextImages: contextImages);
    } catch (e) {
      return await ds.createImage(
          'generate a visual image response to this user input (might be in other languages, then stay in the language the following text is in regarding potential text in the image): $prompt',
          contextImages: contextImages);
    }
  }

  static Future<ImageRatingResult> _rateImageGenerator(
      String imageBase64, String requirements, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.rateImage(
        imageBase64: imageBase64, requirements: requirements, contextImages: contextImages);
    return result;
  }

  static Future<SimpleTextResult> _genericGenerator(String prompt, List<ContextImage>? contextImages) async {
    final AiDataSource ds = AiSourceFactory.preferred();
    final result = await ds.genericPrompt(prompt, contextImages: contextImages);
    return result;
  }

  @override
  State<AiCodeAssistantPage> createState() => _AiCodeAssistantPageState();
}

enum _CleanChoice { todo, question, plan, all }

class _AiCodeAssistantPageState extends State<AiCodeAssistantPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  late final AiCodeJobManager _jobManager;
  final ConversationManager _conversationManager = ConversationManager.instance;
  ImageContextSettings _selectedArtworkContext = kArtworkPresets.first;

  bool _cleanupBusy = false;
  bool _alwaysAutoRun = true;
  bool _visualReviewEnabled = true;
  bool _grantProjectAccess = false;
  bool _useGoogleSearch = false;
  bool _agenticQaAutoFix = false;
  String? _agenticQaStatus;

  int _imagesPerScene = 3;
  int _numberOfScenes = 20;

  List<ContextImage> _contextImages = [];
  List<ConversationSummary> _conversationRefs = [];

  QaAgenticSettings _agenticQaSettings =
      const QaAgenticSettings(providerOverride: QaAgenticProviderOverride.openai);

  @override
  void initState() {
    super.initState();
    _jobManager = AiCodeJobManager();
    GlobalJobStarter.instance.attach(_jobManager);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _jobManager.dispose();
    GlobalJobStarter.instance.detach(_jobManager);
    super.dispose();
  }

  Future<void> _openAgenticRuntimeSettingsDialog() async {
    const providerLocked = QaAgenticProviderOverride.openai;

    final normalized = _agenticQaSettings.normalized();
    var verbosity = normalized.verbosity;
    var thinking = normalized.thinkingLevel;

    final modelCtrl = TextEditingController(text: normalized.model);
    final maxTokensCtrl = TextEditingController(text: normalized.maxOutputTokens.toString());
    final openAiEndpointCtrl = TextEditingController(text: normalized.openAiEndpointOverride ?? '');

    // Keep dormant Gemini endpoint value untouched while Gemini UI wiring is hidden in temporary mode.
    final dormantGeminiEndpoint = _agenticQaSettings.geminiEndpointOverride;

    final result = await showDialog<QaAgenticSettings>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setLocalState) {
            return AlertDialog(
              title: const Text('Agentic QA Runtime Settings'),
              content: SizedBox(
                width: 620,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.45),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.primary.withOpacity(0.25),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.lock_outline, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Temporary runtime mode: Agentic QA settings are locked to OpenAI. '
                                'Gemini options remain in code for future re-enable but are hidden in this dialog.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        initialValue: providerLocked.label,
                        readOnly: true,
                        decoration: const InputDecoration(
                          labelText: 'Provider',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: modelCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Model (optional, leave empty for runtime default)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<QaAgenticVerbosity>(
                              value: verbosity,
                              decoration: const InputDecoration(
                                labelText: 'Verbosity',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: QaAgenticVerbosity.values
                                  .map(
                                    (v) => DropdownMenuItem(
                                      value: v,
                                      child: Text(v.label),
                                    ),
                                  )
                                  .toList(growable: false),
                              onChanged: (v) {
                                if (v == null) return;
                                setLocalState(() => verbosity = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<QaAgenticThinkingLevel>(
                              value: thinking,
                              decoration: const InputDecoration(
                                labelText: 'Thinking level',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: QaAgenticThinkingLevel.values
                                  .map(
                                    (t) => DropdownMenuItem(
                                      value: t,
                                      child: Text(t.label),
                                    ),
                                  )
                                  .toList(growable: false),
                              onChanged: (v) {
                                if (v == null) return;
                                setLocalState(() => thinking = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: maxTokensCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Max output tokens',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: openAiEndpointCtrl,
                        decoration: const InputDecoration(
                          labelText: 'OpenAI endpoint override (optional)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final parsedTokens = int.tryParse(maxTokensCtrl.text.trim());
                    final next = QaAgenticSettings(
                      providerOverride: providerLocked,
                      model: modelCtrl.text,
                      verbosity: verbosity,
                      maxOutputTokens: parsedTokens ?? normalized.maxOutputTokens,
                      thinkingLevel: thinking,
                      openAiEndpointOverride: openAiEndpointCtrl.text,
                      geminiEndpointOverride: dormantGeminiEndpoint,
                    ).normalized();
                    Navigator.of(ctx).pop(next);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    modelCtrl.dispose();
    maxTokensCtrl.dispose();
    openAiEndpointCtrl.dispose();

    if (result != null && mounted) {
      setState(() {
        _agenticQaSettings = result;
      });
    }
  }

  void _addContextImages(List<String> paths) async {
    for (var p in paths) {
      if (_contextImages.length >= 10) break;

      try {
        final file = File(p);
        if (await file.exists()) {
          final id = DateTime.now().microsecondsSinceEpoch.toString();
          String mime = 'image/png';
          final lower = p.toLowerCase();
          if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) mime = 'image/jpeg';
          if (lower.endsWith('.webp')) mime = 'image/webp';

          setState(() {
            _contextImages.add(ContextImage(
              id: id,
              path: p,
              base64: null,
              mimeType: mime,
            ));
          });
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to check image $p: $e')));
        }
      }
    }
  }

  void _removeContextImage(int index) {
    setState(() {
      _contextImages.removeAt(index);
    });
  }

  void _clearContextImages() {
    setState(() {
      _contextImages.clear();
    });
  }

  Future<void> _addConversationReference(String conversationId) async {
    final summary = await _conversationManager.loadSummary(
      conversationId,
      rootPath: currentGlobalEditorRootPath,
    );
    if (summary == null) return;
    setState(() {
      final exists = _conversationRefs.any((c) => c.id == summary.id);
      if (!exists) {
        _conversationRefs.add(summary);
      }
    });
  }

  void _removeConversationReference(String id) {
    setState(() {
      _conversationRefs.removeWhere((c) => c.id == id);
    });
  }

  void _clearConversationReferences() {
    setState(() => _conversationRefs.clear());
  }

  Future<void> _refreshConversationSummary(String id) async {
    final summary = await _conversationManager.loadSummary(id, rootPath: currentGlobalEditorRootPath);
    if (summary == null) return;
    setState(() {
      final idx = _conversationRefs.indexWhere((c) => c.id == id);
      if (idx >= 0) {
        _conversationRefs[idx] = summary;
      }
    });
  }

  Future<String?> _buildSelectedConversationHistoryJsonForPlan() async {
    if (_conversationRefs.isEmpty) return null;
    final history = await _conversationManager.buildHistoryJsonForIds(
      _conversationRefs.map((c) => c.id).toList(growable: false),
      currentGlobalEditorRootPath,
    );
    final trimmed = history.trim();
    if (trimmed.isEmpty || trimmed == '[]') return null;
    return trimmed;
  }

  GenerationJob _startJob(
    JobType type,
    String prompt, {
    Future<PersistableResult> Function(String)? overrideGenerator,
    String? titleSuffix,
    String? conversationId,
    String? conversationAnswerId,
  }) {
    final currentContext = List<ContextImage>.from(_contextImages);

    if (prompt.trim().isEmpty &&
        type != JobType.update &&
        type != JobType.evaluate &&
        type != JobType.plan &&
        type != JobType.qaFlow &&
        type != JobType.qaUpdate &&
        type != JobType.qaRun) {
      return _jobManager.startJob(
        type: type,
        prompt: prompt,
        generator: (_) async => SimpleTextResult(fileName: 'noop.md', content: '', commitMessage: 'noop.md'),
        basePathSnapshot: currentGlobalEditorRootPath,
        conversationId: conversationId,
        conversationAnswerId: conversationAnswerId,
      );
    }

    final basePath = currentGlobalEditorRootPath;
    ProjectConfigProvider.setCurrentForRoot(basePath);

    Future<PersistableResult> Function(String) generator;
    if (overrideGenerator != null) {
      generator = overrideGenerator;
    } else {
      switch (type) {
        case JobType.ui:
          generator = (p) => widget.onGenerateUi(p, currentContext);
          break;
        case JobType.functionality:
          generator = (p) => widget.onGenerateFunctionality(p, currentContext);
          break;
        case JobType.refactor:
          generator = (p) => widget.onGenerateRefactoring(p, currentContext);
          break;
        case JobType.update:
          generator = (p) => widget.onGenerateUpdatedCode(p, currentContext);
          break;
        case JobType.allInOne:
          generator = (p) => widget.onGenerateAllInOne(p, currentContext);
          break;
        case JobType.allInOneGame:
          generator = (p) => widget.onGenerateAllInOneGame(p, currentContext);
          break;
        case JobType.allInOneWeb:
          generator = (p) => widget.onGenerateAllInOneWeb(p, currentContext);
          break;
        case JobType.evaluate:
          generator = (p) => widget.onGenerateCodeEvaluation(p, currentContext);
          break;
        case JobType.imageCreate:
          generator = (p) => widget.onCreateImage(p, currentContext);
          break;
        case JobType.generic:
          generator = (p) => widget.onGenerateGeneric(p, currentContext);
          break;
        case JobType.imageRate:
          throw StateError('imageRate requires generator override with selected image.');
        case JobType.imageFinetune:
          throw StateError('imageFinetune should use overrideGenerator to provide image and strength.');
        case JobType.plan:
          throw StateError('Plan implementation requires generator override.');
        case JobType.review:
          throw StateError('Review implementation requires generator override.');
        case JobType.taskApply:
          throw StateError('TaskApply implementation requires generator override.');
        case JobType.artworkPipeline:
        case JobType.artworkPrompt:
        case JobType.artworkImagine:
          throw StateError('Artwork pipeline/prompt/imagine should be started via dedicated orchestrator.');
        case JobType.imageBatch:
          throw StateError('ImageBatch should be started with explicit generator to write a summary.');
        case JobType.gitSummary:
          throw StateError('gitSummary is scheduled by the orchestrator and requires an explicit generator.');
        case JobType.visualReview:
          throw StateError(
              'visualReview is scheduled by the orchestrator and requires an explicit generator.');
        case JobType.qaFlow:
        case JobType.qaUpdate:
        case JobType.qaRun:
          generator = (_) async => SimpleTextResult(
              fileName: 'qa_started.md', content: 'QA Flow Started', commitMessage: 'Qa Flow started');
          break;
      }
    }

    return _jobManager.startJob(
      type: type,
      prompt: prompt,
      generator: generator,
      basePathSnapshot: basePath,
      titleSuffix: titleSuffix,
      conversationId: conversationId,
      conversationAnswerId: conversationAnswerId,
    );
  }

  Future<void> _awaitJob(GenerationJob job) async {
    while (true) {
      if (job.status == JobStatus.success ||
          job.status == JobStatus.error ||
          job.status == JobStatus.cancelled) break;
      await Future.delayed(const Duration(milliseconds: 250));
    }
  }

  Future<void> _openArtworkContextSelector() async {
    final selected = await ArtworkContextButton.showSelector(
      context: context,
      current: _selectedArtworkContext,
    );
    if (selected != null && mounted) {
      setState(() => _selectedArtworkContext = selected);
    }
  }

  String _composeArtworkPresetInstructions(ImageContextSettings settings) {
    if (settings.isNeutral) {
      return 'Always avoid copyrighted characters.';
    }
    final sections = settings.toPromptSections();
    final sb = StringBuffer()
      ..writeln('Preset: ${settings.name}')
      ..writeln('Use these constraints and cues:');
    for (final e in sections.entries) {
      if (e.value.isEmpty) continue;
      sb.writeln('- ${e.key}: ${e.value.join(', ')}');
    }
    return sb.toString();
  }

  Future<void> _runArtworkPipeline() async {
    String promptInput = _controller.text.trim();
    String fileName = 'image';
    if (promptInput.contains('::')) {
      var split = promptInput.split('::');
      promptInput = split.last;
      fileName = split.first;
      print('split prompt: $promptInput');
      print('split name: $fileName');
    }
    if (promptInput.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a subject/description for the artwork pipeline.')),
      );
    }

    final styleFolderName = _selectedArtworkContext.isNeutral ? 'generic' : _selectedArtworkContext.name;
    final titleSuffix = _selectedArtworkContext.isNeutral ? null : _selectedArtworkContext.name;

    final currentContext = List<ContextImage>.from(_contextImages);

    final summary = StringBuffer()
      ..writeln('# Artwork Pipeline Run')
      ..writeln('- preset: $styleFolderName')
      ..writeln('- images per scene: $_imagesPerScene')
      ..writeln('- scenes: $_numberOfScenes')
      ..writeln('- started: ${DateTime.now()}');

    final parentJob = _jobManager.startJob(
      type: JobType.artworkPipeline,
      prompt: promptInput,
      generator: (_) async => SimpleTextResult(
          fileName: 'artwork_pipeline_summary.md',
          content: summary.toString(),
          commitMessage: 'added artwork summary pipeline files'),
      basePathSnapshot: currentGlobalEditorRootPath,
      titleSuffix: titleSuffix,
    );

    for (int i = 1; i <= _numberOfScenes; i++) {
      GlobalJobStarter.instance.startSubJob(
        type: JobType.artworkImagine,
        prompt: 'Imagine artwork for scene $i',
        generator: (_) async {
          final ds = AiSourceFactory.preferred();
          final imagineRes = await ds.imagineArtwork(input: promptInput, contextImages: currentContext);

          for (int j = 1; j <= _imagesPerScene; j++) {
            final batchIndex = j;
            GlobalJobStarter.instance.startSubJob(
              type: JobType.imageCreate,
              prompt: imagineRes.description,
              generator: (p) async {
                final dsImage = AiSourceFactory.preferredImageGenerator();
                final res = await dsImage.createImage(p, contextImages: currentContext);
                res.styleFolderName = styleFolderName;
                res.baseFileName = fileName;
                res.batchIndex = batchIndex;
                res.batchSize = _imagesPerScene;
                res.pairedText = imagineRes.description;
                return res;
              },
              titleSuffix: 'scene $i • image $j',
              parentId: parentJob.id,
              groupId: parentJob.id,
              iteration: i,
            );
          }

          return imagineRes;
        },
        titleSuffix: 'scene $i',
        parentId: parentJob.id,
        groupId: parentJob.id,
        iteration: i,
      );
    }
  }

  Future<void> _confirmAndRunCleanup(Set<MarkerKind> kinds, String label) async {
    if (_cleanupBusy) return;

    final root = currentGlobalEditorRootPath.trim();
    if (root.isEmpty || !Directory(root).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick a project first from the top-left project picker.')),
      );
      return;
    }

    final kindsText = kinds.isEmpty ? '' : kinds.map((k) => k.name.toUpperCase()).toList().join(', ');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove $label comments?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text(
                'This will remove full-line marker comments that begin with // or /// and start with the selected marker(s).'),
            SizedBox(height: 8),
            Text('Markers affected: TODO / QUESTION / PLAN (based on your choice).'),
            SizedBox(height: 8),
            Text(
              'File types: .dart, .md, .markdown, .mdown, .yaml, .yml, .json, .js, .ts, .html, .jsx, .tsx, .css',
            ),
            SizedBox(height: 8),
            Text(
                'Excluded: dev/metadata like .git, .dart_tool, build, node_modules, Pods, DerivedData, *.lock'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text('Clean $kindsText')),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _cleanupBusy = true);

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Dialog(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: 12),
              Text('Cleaning comments...'),
            ],
          ),
        ),
      ),
    );

    try {
      final report = await MarkerCommentCleaner.cleanProject(rootPath: root, kinds: kinds);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(report.summary())),
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cleanup failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _cleanupBusy = false);
    }
  }

  Future<void> _openMaskEditorForFile(String imagePath) async {
    if (!await File(imagePath).exists()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Image not found: $imagePath')),
      );
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ImageMaskEditorPage(
          imageFilePath: imagePath,
        ),
        fullscreenDialog: true,
      ),
    );
  }

  String _firstWords(String text, int maxWords) {
    return text.split(RegExp("\\s+")).where((s) => s.trim().isNotEmpty).take(maxWords).join(' ');
  }

  String _slugFromText(String text) => PersistantFileHelper.toSnakeSlug(text);

  Future<void> _runQaUpdateLoop() async {
    final git = const GitClient();
    try {
      final b =
          await git.run(['rev-parse', '--abbrev-ref', 'HEAD'], workingDirectory: currentGlobalEditorRootPath);
      if (b.isSuccess) {
        final currentBranch = b.stdout.trim();
        if (currentBranch.isNotEmpty && currentBranch != 'dev') {
          try {
            await _handleDevBranchLogic(git, currentBranch);
            await git.run(['checkout', 'dev'], workingDirectory: currentGlobalEditorRootPath);
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('QA aborted: $e')));
            }
            return;
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error checking git: $e')));
      }
      return;
    }

    final qaJob = _startJob(JobType.qaUpdate, 'Starting QA update loop...');
    final orch = QaWorkflowOrchestrator(
        manager: _jobManager,
        aiDataSource: AiSourceFactory.preferred(),
        rootPath: currentGlobalEditorRootPath);
    await orch.runUpdateLoop(qaJob);
  }

  Future<void> _runQaExecutionLoop() async {
    final git = const GitClient();
    try {
      final b =
          await git.run(['rev-parse', '--abbrev-ref', 'HEAD'], workingDirectory: currentGlobalEditorRootPath);
      if (b.isSuccess) {
        final currentBranch = b.stdout.trim();
        if (currentBranch.isNotEmpty && currentBranch != 'dev') {
          try {
            await _handleDevBranchLogic(git, currentBranch);
            await git.run(['checkout', 'dev'], workingDirectory: currentGlobalEditorRootPath);
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('QA aborted: $e')));
            }
            return;
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error checking git: $e')));
      }
      return;
    }

    final qaJob = _startJob(JobType.qaRun, 'Starting QA execution loop...');
    final orch = QaWorkflowOrchestrator(
        manager: _jobManager,
        aiDataSource: AiSourceFactory.preferred(),
        rootPath: currentGlobalEditorRootPath);
    await orch.runExecutionLoop(qaJob);
  }

  Future<void> _runAgenticQaFlow() async {
    final git = const GitClient();
    final runtimeSettings = _agenticQaSettings.normalized();

    setState(() {
      _agenticQaStatus =
          'Preparing agentic QA run (${runtimeSettings.providerOverride.label}, ${runtimeSettings.verbosity.label})...';
    });

    try {
      final b =
          await git.run(['rev-parse', '--abbrev-ref', 'HEAD'], workingDirectory: currentGlobalEditorRootPath);
      if (b.isSuccess) {
        final currentBranch = b.stdout.trim();
        if (currentBranch.isNotEmpty && currentBranch != 'dev') {
          try {
            await _handleDevBranchLogic(git, currentBranch);
            await git.run(['checkout', 'dev'], workingDirectory: currentGlobalEditorRootPath);
          } catch (e) {
            if (mounted) {
              setState(() => _agenticQaStatus = 'Aborted: $e');
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('QA aborted: $e')));
            }
            return;
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _agenticQaStatus = 'Git pre-check failed: $e');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error checking git: $e')));
      }
      return;
    }

    final qaJob = _startJob(JobType.qaRun, 'Starting Agentic QA flow...');
    final orch = QaWorkflowOrchestrator(
      manager: _jobManager,
      aiDataSource: AiSourceFactory.preferred(),
      rootPath: currentGlobalEditorRootPath,
    );

    final parsed = _parseAgenticQaInput(_controller.text);

    await orch.runAgenticQaFlow(
      qaJob,
      autoFix: _agenticQaAutoFix,
      scenario: parsed.scenario,
      goal: parsed.goal,
      runtimeSettings: runtimeSettings,
      onPhaseUpdate: (phase, message) {
        if (!mounted) return;
        setState(() {
          _agenticQaStatus = '[${phase.toUpperCase()}] $message';
        });
      },
    );

    if (mounted) {
      setState(() {
        _agenticQaStatus = 'Agentic QA flow finished.';
      });
    }
  }

  String _buildDetachedPlanRequestSection(String rawInput) {
    return StructuredInputNormalizer.asDetachedPlanRequestSection(rawInput);
  }

  ({String scenario, String goal}) _parseAgenticQaInput(String raw) {
    final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');

    final scenarioLines = <String>[];
    String goal = '';

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.toLowerCase().startsWith('goal:')) {
        final g = trimmed.substring('goal:'.length).trim();
        if (g.isNotEmpty) {
          goal = g;
        }
        continue;
      }
      scenarioLines.add(line);
    }

    var scenario = scenarioLines.join('\n').trim();
    if (scenario.isEmpty) {
      scenario = 'Explore the app end-to-end and capture critical visual/functional issues.';
    }

    if (goal.isEmpty) {
      goal = 'Detect blocking defects and finish when exploration coverage is sufficient.';
    }

    return (scenario: scenario, goal: goal);
  }

  Future<void> _planFromPrompt() async {
    final promptRaw = _controller.text;
    if (promptRaw.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a plan prompt.')),
      );
      return;
    }

    final detachedPlanRequest = _buildDetachedPlanRequestSection(promptRaw);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('Preparing structured project context...'), duration: Duration(seconds: 1)),
    );

    try {
      ProjectSnapshotContext? snapshotContext;

      try {
        final candidate = await ProjectSnapshotBuilder.buildProjectSnapshotContext(
          rootPath: currentGlobalEditorRootPath,
        );
        if (candidate.hasSnapshotContent || candidate.hasNote) {
          snapshotContext = candidate;
        }
      } catch (e) {
        snapshotContext = null;
        print('Structured snapshot unavailable for planning. Falling back to prompt-only mode: $e');
      }

      if (snapshotContext == null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Structured snapshot unavailable. Planning will run with detached PLAN REQUEST only.'),
            duration: Duration(seconds: 2),
          ),
        );
      }

      final conversationHistoryJson = await _buildSelectedConversationHistoryJsonForPlan();

      final branch = _sanitizeAiBranchName('plan-${_firstWords(promptRaw.trim(), 3).replaceAll(' ', '-')}');
      final git = const GitClient();
      String? baseBranch;
      String? baseCommit;
      String? integrationBranch;

      try {
        final b = await git
            .run(['rev-parse', '--abbrev-ref', 'HEAD'], workingDirectory: currentGlobalEditorRootPath);
        if (b.isSuccess) baseBranch = b.stdout.trim();
        final c = await git.run(['rev-parse', 'HEAD'], workingDirectory: currentGlobalEditorRootPath);
        if (c.isSuccess) baseCommit = c.stdout.trim();

        if ((baseBranch ?? '').isNotEmpty) {
          if (baseBranch == 'dev') {
            integrationBranch = 'dev';
          } else {
            await _handleDevBranchLogic(git, baseBranch!);
            integrationBranch = 'dev';
          }
        }

        final co = await git.run(['checkout', '-b', branch], workingDirectory: currentGlobalEditorRootPath);
        if (co.isSuccess) {
          GitWorkflowContext.instance.setAllForRoot(
            currentGlobalEditorRootPath,
            workingBranch: branch,
            baseBranch: baseBranch ?? '',
            baseCommit: baseCommit ?? '',
            integrationBranch: integrationBranch,
          );
        } else {
          if ((baseBranch ?? '').isNotEmpty && (baseCommit ?? '').isNotEmpty) {
            GitWorkflowContext.instance.setPlanBaseForRoot(
              currentGlobalEditorRootPath,
              baseBranch: baseBranch!,
              baseCommit: baseCommit!,
            );
          }
        }
      } catch (_) {}

      await ProjectConfigProvider.setCurrentForRoot(currentGlobalEditorRootPath);

      final currentContext = List<ContextImage>.from(_contextImages);

      final job = _startJob(
        JobType.plan,
        detachedPlanRequest,
        overrideGenerator: (_) async {
          final AiDataSource ds = AiSourceFactory.preferred();
          return ds.planImplementation(
            detachedPlanRequest,
            contextImages: currentContext,
            projectSnapshotContext: snapshotContext,
            conversationHistoryJson: conversationHistoryJson,
          );
        },
      );

      await _awaitJob(job);
      if (!mounted) return;

      if (job.status == JobStatus.success && job.result is CodePlanResult && _alwaysAutoRun) {
        await GlobalJobStarter.instance.runPlanWorkflowAuto(
          job,
          maxIterations: 10,
          globalContextImages: _contextImages,
          onVisualReview: _onVisualReviewRequest,
          isVisualReviewEnabled: () => _visualReviewEnabled,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to start plan: $e')),
        );
      }
    }
  }

  Future<void> _handleRespondToResult(GenerationJob job) async {
    if (job.conversationId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No conversation id attached to this result.')),
      );
      return;
    }

    await _addConversationReference(job.conversationId!);
  }

  Future<void> _scheduleConversationSummaryRefresh(GenerationJob job, String conversationId) async {
    await _awaitJob(job);
    if (!mounted) return;
    await _refreshConversationSummary(conversationId);
  }

  @override
  Widget build(BuildContext context) {
    final normalizedRuntimeSettings = _agenticQaSettings.normalized();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
        title: ProjectPickerButton(
          presentation: ModalPresentation.fullScreen,
          onProjectSelected: (value) {
            currentGlobalEditorRootPath = value.path;
          },
        ),
        actions: [
          ValueListenableBuilder<AiProvider>(
            valueListenable: AiSourceFactory.providerNotifier,
            builder: (context, provider, _) {
              final label = AiSourceFactory.providerLabel(provider);
              return PopupMenuButton<AiProvider>(
                tooltip: 'AI Provider ($label)'.trim(),
                onSelected: (choice) {
                  if (!AiSourceFactory.isAvailable(choice)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('${AiSourceFactory.providerLabel(choice)} key not configured.')),
                    );
                    return;
                  }
                  AiSourceFactory.setPreferredProvider(choice);
                },
                itemBuilder: (ctx) => [
                  for (final p in AiProvider.values)
                    PopupMenuItem<AiProvider>(
                      value: p,
                      child: Row(
                        children: [
                          Icon(p == AiProvider.gemini ? Icons.auto_awesome : Icons.psychology),
                          const SizedBox(width: 8),
                          Text(AiSourceFactory.providerLabel(p)),
                          const Spacer(),
                          if (provider == p) const Icon(Icons.check, size: 16),
                          if (!AiSourceFactory.isAvailable(p)) ...[
                            const SizedBox(width: 8),
                            const Icon(Icons.lock, size: 14),
                          ]
                        ],
                      ),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Row(
                    children: [
                      Icon(provider == AiProvider.gemini ? Icons.auto_awesome : Icons.psychology),
                      const SizedBox(width: 6),
                      Text(label),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 6),
          PopupMenuButton<_CleanChoice>(
            enabled: !_cleanupBusy,
            tooltip: 'Clean comments',
            icon: const Icon(Icons.cleaning_services),
            onSelected: (choice) {
              switch (choice) {
                case _CleanChoice.todo:
                  _confirmAndRunCleanup({MarkerKind.todo}, 'TODO');
                  break;
                case _CleanChoice.question:
                  _confirmAndRunCleanup({MarkerKind.question}, 'QUESTION');
                  break;
                case _CleanChoice.plan:
                  _confirmAndRunCleanup({MarkerKind.plan}, 'PLAN');
                  break;
                case _CleanChoice.all:
                  _confirmAndRunCleanup(
                      {MarkerKind.todo, MarkerKind.question, MarkerKind.plan}, 'TODO, QUESTION, PLAN');
                  break;
              }
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: _CleanChoice.todo, child: Text('Remove TODO comments')),
              PopupMenuItem(value: _CleanChoice.question, child: Text('Remove QUESTION comments')),
              PopupMenuItem(value: _CleanChoice.plan, child: Text('Remove PLAN comments')),
              PopupMenuItem(value: _CleanChoice.all, child: Text('Remove all (TODO, QUESTION, PLAN)')),
            ],
          ),
          IconButton(
            tooltip: 'Git Tool',
            icon: const Icon(Icons.source),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => GitToolPage(rootPath: currentGlobalEditorRootPath),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Assets Viewer',
            icon: const Icon(Icons.photo_library_outlined),
            onPressed: () {
              final assetsPath = '${currentGlobalEditorRootPath.trim()}/assets';
              Navigator.of(context).push(
                MaterialPageRoute(
                  fullscreenDialog: true,
                  builder: (_) => AssetsImageViewerPage(rootAssetsPath: assetsPath),
                ),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Expanded(
              flex: 5,
              child: Card(
                elevation: 2,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 2,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Expanded(
                              flex: 2,
                              child: GrowingMultilineField(
                                controller: _controller,
                                focusNode: _focusNode,
                                hintText:
                                    'Describe what you want (code or image). For images, this will be combined with the selected artwork context…',
                                minLines: 8,
                                maxHeight: 380,
                              ),
                            ),
                            ValueListenableBuilder<AiProvider>(
                              valueListenable: AiSourceFactory.providerNotifier,
                              builder: (context, provider, _) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                                  child: ContextImagesSelector(
                                    images: _contextImages,
                                    onAddImages: _addContextImages,
                                    onRemoveImage: _removeContextImage,
                                    onClearAll: _clearContextImages,
                                    onDescriptionChanged: (index, val) {
                                      setState(() {
                                        _contextImages[index].description = val;
                                      });
                                    },
                                  ),
                                );
                              },
                            ),
                            ValueListenableBuilder<AiProvider>(
                              valueListenable: AiSourceFactory.providerNotifier,
                              builder: (context, provider, _) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8.0),
                                  child: ConversationsSelector(
                                    conversations: _conversationRefs,
                                    onRemove: _removeConversationReference,
                                    onClearAll: _clearConversationReferences,
                                  ),
                                );
                              },
                            ),
                            Expanded(
                              flex: 1,
                              child: Column(
                                children: [
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Checkbox(
                                          value: _grantProjectAccess,
                                          onChanged: (v) => setState(() => _grantProjectAccess = v ?? false)),
                                      Flexible(
                                          child: const Text('Grant access to project',
                                              overflow: TextOverflow.ellipsis)),
                                      ValueListenableBuilder<AiProvider>(
                                        valueListenable: AiSourceFactory.providerNotifier,
                                        builder: (context, provider, _) {
                                          if (provider != AiProvider.gemini) return const SizedBox.shrink();
                                          return Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const SizedBox(width: 16),
                                              Checkbox(
                                                value: _useGoogleSearch,
                                                onChanged: (v) =>
                                                    setState(() => _useGoogleSearch = v ?? false),
                                              ),
                                              const Text('Use Google Search'),
                                            ],
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _actionButton(
                                          icon: Icons.assistant,
                                          label: 'Ask Generic Assistant',
                                          onPressed: () async {
                                            final provider = AiSourceFactory.effectiveProvider();
                                            final prompt = _controller.text.trim();
                                            if (prompt.isEmpty) return;

                                            final selectedConversationId = _conversationRefs.isNotEmpty
                                                ? _conversationRefs.first.id
                                                : null;

                                            final conversation = selectedConversationId != null
                                                ? await _conversationManager.loadConversation(
                                                    selectedConversationId,
                                                    rootPath: currentGlobalEditorRootPath,
                                                  )
                                                : await _conversationManager.createConversation(
                                                    rootPath: currentGlobalEditorRootPath,
                                                  );

                                            final conversationId = conversation?.id ??
                                                (await _conversationManager.createConversation(
                                                        rootPath: currentGlobalEditorRootPath))
                                                    .id;

                                            final historyJson =
                                                await _conversationManager.buildHistoryJsonForIds(
                                              _conversationRefs.map((c) => c.id).toList(),
                                              currentGlobalEditorRootPath,
                                            );

                                            ProjectSnapshotContext? snapshotContext;
                                            if (_grantProjectAccess) {
                                              snapshotContext =
                                                  await ProjectSnapshotBuilder.buildProjectSnapshotContext(
                                                      rootPath: currentGlobalEditorRootPath);
                                            }

                                            await _conversationManager.addPrompt(
                                              conversationId: conversationId,
                                              prompt: prompt,
                                              rootPath: currentGlobalEditorRootPath,
                                            );

                                            await _addConversationReference(conversationId);
                                            await _refreshConversationSummary(conversationId);

                                            final answerId = _conversationManager.newAnswerId();
                                            final currentContext = List<ContextImage>.from(_contextImages);

                                            final job = _startJob(
                                              JobType.generic,
                                              prompt,
                                              conversationId: conversationId,
                                              conversationAnswerId: answerId,
                                              overrideGenerator: (p) async {
                                                final ds = AiSourceFactory.preferred();
                                                final res = await ds.genericPrompt(
                                                  p,
                                                  contextImages: currentContext,
                                                  useGoogleSearch: _useGoogleSearch,
                                                  conversationHistoryJson: historyJson,
                                                  projectSnapshotContext: snapshotContext,
                                                );

                                                final fileName =
                                                    '$kPlanningMetaDir/conversation_$conversationId/answer_${conversationId}_$answerId.md';
                                                final updated = SimpleTextResult(
                                                  fileName: fileName,
                                                  content: res.content,
                                                  commitMessage: res.commitMessage,
                                                  rawJson: res.rawJson,
                                                );

                                                await _conversationManager.addAnswer(
                                                  conversationId: conversationId,
                                                  answer: res.content,
                                                  rootPath: currentGlobalEditorRootPath,
                                                  modelLabel: AiSourceFactory.providerLabel(provider),
                                                  answerId: answerId,
                                                );

                                                return updated;
                                              },
                                            );

                                            _scheduleConversationSummaryRefresh(job, conversationId);
                                          },
                                          isBusy: false,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: _actionButton(
                                          icon: Icons.lightbulb_outline,
                                          label: 'Plan implementation from prompt',
                                          onPressed: _planFromPrompt,
                                          isBusy: false,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 1,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    EditorFilePickerButton(
                                      label: 'Plan implementation',
                                      iconData: Icons.rule_folder_outlined,
                                      onFilesPicked: (List<String> filePaths) async {
                                        final result = await CodeFileImportService.buildPromptFromPickedFiles(
                                          context: context,
                                          initialFilePaths: filePaths,
                                        );

                                        final branch = _sanitizeAiBranchName(null);

                                        final git = const GitClient();
                                        String? baseBranch;
                                        String? baseCommit;
                                        try {
                                          final b = await git.run(['rev-parse', '--abbrev-ref', 'HEAD'],
                                              workingDirectory: currentGlobalEditorRootPath);
                                          if (b.isSuccess) baseBranch = b.stdout.trim();
                                          final c = await git.run(['rev-parse', 'HEAD'],
                                              workingDirectory: currentGlobalEditorRootPath);
                                          if (c.isSuccess) baseCommit = c.stdout.trim();
                                        } catch (_) {}

                                        String? integrationBranch;
                                        if ((baseBranch ?? '').isNotEmpty) {
                                          try {
                                            if (baseBranch == 'dev') {
                                              integrationBranch = 'dev';
                                            } else {
                                              await _handleDevBranchLogic(git, baseBranch!);
                                              integrationBranch = 'dev';
                                            }
                                          } catch (_) {}
                                        }

                                        try {
                                          final co = await git.run(['checkout', '-b', branch],
                                              workingDirectory: currentGlobalEditorRootPath);
                                          if (co.isSuccess) {
                                            GitWorkflowContext.instance.setAllForRoot(
                                              currentGlobalEditorRootPath,
                                              workingBranch: branch,
                                              baseBranch: baseBranch ?? '',
                                              baseCommit: baseCommit ?? '',
                                              integrationBranch: integrationBranch,
                                            );
                                          } else {
                                            if ((baseBranch ?? '').isNotEmpty &&
                                                (baseCommit ?? '').isNotEmpty) {
                                              GitWorkflowContext.instance.setPlanBaseForRoot(
                                                currentGlobalEditorRootPath,
                                                baseBranch: baseBranch!,
                                                baseCommit: baseCommit!,
                                              );
                                            }
                                          }
                                        } catch (_) {
                                          if ((baseBranch ?? '').isNotEmpty &&
                                              (baseCommit ?? '').isNotEmpty) {
                                            GitWorkflowContext.instance.setPlanBaseForRoot(
                                              currentGlobalEditorRootPath,
                                              baseBranch: baseBranch!,
                                              baseCommit: baseCommit!,
                                            );
                                          }
                                        }

                                        await ProjectConfigProvider.setCurrentForRoot(
                                            currentGlobalEditorRootPath);

                                        final currentContext = List<ContextImage>.from(_contextImages);

                                        final conversationHistoryJson =
                                            await _buildSelectedConversationHistoryJsonForPlan();

                                        final assetsSnapshot =
                                            await ProjectSnapshotBuilder.buildAssetListSnapshot(
                                          rootPath: currentGlobalEditorRootPath,
                                        );

                                        final selectedFilesContext = ProjectSnapshotContext(
                                          coreFiles:
                                              result.structuredFiles.isEmpty ? null : result.structuredFiles,
                                          coreSnapshot: result.structuredFiles.isEmpty &&
                                                  result.prompt.trim().isNotEmpty
                                              ? result.prompt
                                              : null,
                                          assetsSnapshot:
                                              assetsSnapshot.trim().isEmpty ? null : assetsSnapshot,
                                          note: 'Attached context contains files selected via file picker.',
                                        );

                                        final promptFromInput = _controller.text;
                                        final detachedPlanRequest = promptFromInput.trim().isEmpty
                                            ? '## PLAN REQUEST\nCreate an implementation plan from the attached selected files. Focus on pending //PLAN comments and implied implementation tasks.'
                                            : _buildDetachedPlanRequestSection(promptFromInput);

                                        final job = _startJob(
                                          JobType.plan,
                                          detachedPlanRequest,
                                          overrideGenerator: (_) async {
                                            final AiDataSource ds = AiSourceFactory.preferred();

                                            return ds.planImplementation(
                                              detachedPlanRequest,
                                              contextImages: currentContext,
                                              projectSnapshotContext: selectedFilesContext,
                                              conversationHistoryJson: conversationHistoryJson,
                                            );
                                          },
                                        );

                                        await _awaitJob(job);
                                        if (!mounted) return;

                                        if (job.status == JobStatus.success &&
                                            job.result is CodePlanResult &&
                                            _alwaysAutoRun) {
                                          await GlobalJobStarter.instance.runPlanWorkflowAuto(
                                            job,
                                            maxIterations: 10,
                                            globalContextImages: _contextImages,
                                            onVisualReview: _onVisualReviewRequest,
                                            isVisualReviewEnabled: () => _visualReviewEnabled,
                                          );
                                        }
                                      },
                                    ),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Row(
                                        children: [
                                          Checkbox(
                                            value: _alwaysAutoRun,
                                            onChanged: (v) =>
                                                setState(() => _alwaysAutoRun = v ?? _alwaysAutoRun),
                                          ),
                                          const Text('always auto-run'),
                                        ],
                                      ),
                                    ),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Row(
                                        children: [
                                          Checkbox(
                                            value: _visualReviewEnabled,
                                            onChanged: (v) => setState(
                                                () => _visualReviewEnabled = v ?? _visualReviewEnabled),
                                          ),
                                          const Text('human review'),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text('Artwork Pipeline',
                                          style: Theme.of(context).textTheme.titleSmall),
                                    ),
                                    Row(
                                      children: [
                                        Expanded(
                                            child: Text('Image Gen AI',
                                                style: Theme.of(context).textTheme.bodySmall)),
                                        ValueListenableBuilder<AiProvider>(
                                          valueListenable: AiSourceFactory.imageProviderNotifier,
                                          builder: (context, provider, _) {
                                            return DropdownButton<AiProvider>(
                                              value: provider,
                                              isDense: true,
                                              items: AiProvider.values.map((p) {
                                                final label = AiSourceFactory.providerLabel(p);
                                                final avail = AiSourceFactory.isAvailable(p);
                                                return DropdownMenuItem<AiProvider>(
                                                  value: p,
                                                  enabled: avail,
                                                  child: Text(avail ? label : '$label (N/A)'),
                                                );
                                              }).toList(),
                                              onChanged: (val) {
                                                if (val != null) {
                                                  AiSourceFactory.setImagePreferredProvider(val);
                                                }
                                              },
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Expanded(
                                            child: Text('Images/scene',
                                                style: Theme.of(context).textTheme.bodySmall)),
                                        DropdownButton<int>(
                                          value: _imagesPerScene,
                                          items: List.generate(5, (i) => i + 1)
                                              .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
                                              .toList(),
                                          onChanged: (v) =>
                                              setState(() => _imagesPerScene = v ?? _imagesPerScene),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'Scenes',
                                            style: Theme.of(context).textTheme.bodySmall,
                                          ),
                                        ),
                                        DropdownButton<int>(
                                          value: _numberOfScenes,
                                          items: List.generate(100, (i) => i + 1)
                                              .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
                                              .toList(),
                                          onChanged: (v) =>
                                              setState(() => _numberOfScenes = v ?? _numberOfScenes),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    _actionButton(
                                      icon: Icons.hub,
                                      label: 'Run Artwork Pipeline',
                                      onPressed: _runArtworkPipeline,
                                      isBusy: false,
                                    ),
                                    const SizedBox(height: 8),
                                    _actionButton(
                                      icon: Icons.image_outlined,
                                      label: 'Create Image(s)',
                                      onPressed: () async {
                                        final raw = _controller.text.trim();
                                        if (raw.isEmpty) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(content: Text('Please enter a prompt.')),
                                          );
                                          return;
                                        }

                                        final cap = ImageBatchInputParser.splitAndCap(raw);
                                        if (cap.items.isEmpty) return;

                                        final items = cap.items;
                                        final truncated = cap.truncatedCount;

                                        if (truncated > 0) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                                content: Text(
                                                    'Only the first ${ImageBatchInputParser.maxBatch} items will be processed; $truncated items were ignored.')),
                                          );
                                        }

                                        final styleFolderName = _selectedArtworkContext.isNeutral
                                            ? 'no specific style'
                                            : _selectedArtworkContext.name;
                                        final styleTitleSuffix = _selectedArtworkContext.isNeutral
                                            ? null
                                            : _selectedArtworkContext.name;

                                        final currentContext = List<ContextImage>.from(_contextImages);

                                        if (items.length <= 1) {
                                          final prompt = PromptBuilder.composeImagePrompt(
                                            raw,
                                            _selectedArtworkContext,
                                          );

                                          _startJob(
                                            JobType.imageCreate,
                                            raw,
                                            titleSuffix: styleTitleSuffix,
                                            overrideGenerator: (p) async {
                                              final res = await widget.onCreateImage(p, currentContext);
                                              res.styleFolderName = styleFolderName;
                                              final base = _slugFromText(_firstWords(raw, 6));
                                              if (base.trim().isNotEmpty) res.baseFileName = base;
                                              return res;
                                            },
                                          );
                                          return;
                                        }

                                        final started = DateTime.now();
                                        int totalJobs = 0;
                                        for (final it in items) totalJobs += (it.n <= 0 ? 1 : it.n);

                                        final summary = StringBuffer()
                                          ..writeln('# Image Batch Summary')
                                          ..writeln('- preset/style: $styleFolderName')
                                          ..writeln('- started: $started')
                                          ..writeln('- batch items: ${items.length}')
                                          ..writeln('- total image jobs: $totalJobs')
                                          ..writeln()
                                          ..writeln('## Items')
                                          ..writeln();

                                        for (int i = 0; i < items.length; i++) {
                                          final it = items[i];
                                          final preview = it.prompt.trim();
                                          final head =
                                              preview.length > 50 ? preview.substring(0, 50) + '…' : preview;
                                          final name = (it.name ?? '').trim();
                                          summary.writeln(
                                              '- ${i + 1}. ${name.isEmpty ? head : '$name - $head'} (n=${it.n})');
                                        }

                                        final parentJob = _jobManager.startJob(
                                          type: JobType.imageBatch,
                                          prompt: raw,
                                          generator: (_) async => SimpleTextResult(
                                              fileName: 'batch_summary.md',
                                              content: summary.toString(),
                                              commitMessage: 'added image batch files'),
                                          basePathSnapshot: currentGlobalEditorRootPath,
                                          titleSuffix: styleTitleSuffix,
                                        );

                                        for (int i = 0; i < items.length; i++) {
                                          final it = items[i];
                                          final composed = PromptBuilder.composeImagePrompt(
                                              it.prompt, _selectedArtworkContext);
                                          final n = it.n <= 0 ? 1 : it.n;
                                          for (int k = 1; k <= n; k++) {
                                            final runIndexWithinItem = k;
                                            GlobalJobStarter.instance.startSubJob(
                                              type: JobType.imageCreate,
                                              prompt: composed,
                                              generator: (p) async {
                                                final res = await widget.onCreateImage(p, currentContext);
                                                res.styleFolderName = styleFolderName;
                                                final baseName = (it.name ?? '').trim().isNotEmpty
                                                    ? it.name!.trim()
                                                    : _slugFromText(_firstWords(it.prompt, 6));
                                                if (baseName.isNotEmpty) res.baseFileName = baseName;
                                                res.batchIndex = runIndexWithinItem;
                                                res.batchSize = n;
                                                return res;
                                              },
                                              titleSuffix: styleTitleSuffix == null
                                                  ? 'item ${i + 1} • image $k'
                                                  : '${styleTitleSuffix!} • item ${i + 1} • image $k',
                                              parentId: parentJob.id,
                                              groupId: parentJob.id,
                                              iteration: i + 1,
                                            );
                                          }
                                        }

                                        if (!mounted) return;
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                              content: Text(
                                                  'Scheduled $totalJobs image jobs for ${items.length} prompts.')),
                                        );
                                      },
                                      isBusy: false,
                                    ),
                                    SizedBox(height: 8),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
                                        foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
                                      ),
                                      onPressed: _runQaUpdateLoop,
                                      child: Row(
                                        children: [
                                          const Icon(Icons.update),
                                          SizedBox(width: 8),
                                          Text('Run Update Tests')
                                        ],
                                      ),
                                    ),
                                    SizedBox(height: 8),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                                        foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
                                      ),
                                      onPressed: _runQaExecutionLoop,
                                      child: Row(
                                        children: [
                                          const Icon(Icons.play_arrow),
                                          SizedBox(width: 8),
                                          Text('Run Tests')
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Checkbox(
                                          value: _agenticQaAutoFix,
                                          onChanged: (v) => setState(() => _agenticQaAutoFix = v ?? false),
                                        ),
                                        const Expanded(child: Text('Agentic QA auto-fix')),
                                      ],
                                    ),
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                                        borderRadius: BorderRadius.circular(8),
                                        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.2),
                                      ),
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          Chip(
                                              label: Text(
                                                  'Provider: ${normalizedRuntimeSettings.providerOverride.label}')),
                                          Chip(
                                              label: Text(
                                                  'Model: ${normalizedRuntimeSettings.model.trim().isEmpty ? 'default' : normalizedRuntimeSettings.model.trim()}')),
                                          Chip(label: Text('Tokens: ${normalizedRuntimeSettings.maxOutputTokens}')),
                                          Chip(
                                              label: Text(
                                                  'Verbosity: ${normalizedRuntimeSettings.verbosity.label}')),
                                          Chip(
                                              label: Text(
                                                  'Thinking: ${normalizedRuntimeSettings.thinkingLevel.label}')),
                                          ActionChip(
                                            avatar: const Icon(Icons.tune, size: 16),
                                            label: const Text('Runtime settings'),
                                            onPressed: _openAgenticRuntimeSettingsDialog,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                        backgroundColor: Theme.of(context).colorScheme.tertiaryContainer,
                                        foregroundColor: Theme.of(context).colorScheme.onTertiaryContainer,
                                      ),
                                      onPressed: _runAgenticQaFlow,
                                      child: Row(
                                        children: [
                                          const Icon(Icons.science_outlined),
                                          SizedBox(width: 8),
                                          Text('Run Agentic QA')
                                        ],
                                      ),
                                    ),
                                    if ((_agenticQaStatus ?? '').trim().isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        _agenticQaStatus!,
                                        style: Theme.of(context).textTheme.bodySmall,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(width: 50),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 0),
            _PlanStatusBanner(
              jobManager: _jobManager,
              onEditStart: () {
                if (!_visualReviewEnabled) {
                  setState(() => _visualReviewEnabled = true);
                }
              },
            ),
            Expanded(
                flex: 3,
                child: JobList(
                  manager: _jobManager,
                  onRespondToResult: _handleRespondToResult,
                )),
          ],
        ),
      ),
    );
  }

  Future<List<ContextImage>?> _onVisualReviewRequest(List<ContextImage> currentImages) async {
    if (!mounted) return null;
    return VisualReviewDialog.show(context, initialImages: currentImages);
  }

  Future<void> _handleDevBranchLogic(GitClient git, String baseBranch) async {
    final branchesRes =
        await git.run(['branch', '--list', 'dev'], workingDirectory: currentGlobalEditorRootPath);
    final devExists = branchesRes.isSuccess && branchesRes.stdout.trim().isNotEmpty;

    bool shouldDelete = true;

    if (devExists) {
      final logRes = await git.run(
        ['log', '$baseBranch..dev', '--oneline'],
        workingDirectory: currentGlobalEditorRootPath,
      );
      final isAhead = logRes.isSuccess && logRes.stdout.trim().isNotEmpty;

      if (isAhead) {
        final choice = await showDialog<String>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Text('Warning: dev branch is ahead'),
            content: Text(
                'The "dev" branch exists and contains commits not in "$baseBranch".\nIt is about to be deleted and recreated from "$baseBranch".\n\nHow do you want to proceed?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop('cancel'),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop('delete'),
                child: const Text('Delete & Continue'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop('merge'),
                child: const Text('Merge & Continue'),
              ),
            ],
          ),
        );

        if (choice == 'merge') {
          await git.run(['checkout', baseBranch], workingDirectory: currentGlobalEditorRootPath);
          final mergeRes = await git.run(['merge', 'dev'], workingDirectory: currentGlobalEditorRootPath);
          if (!mergeRes.isSuccess) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Merge failed: ${mergeRes.stderr}')),
            );
            throw Exception('Merge failed');
          }
          shouldDelete = true;
        } else if (choice == 'delete') {
          shouldDelete = true;
        } else {
          throw Exception('User cancelled dev branch reset');
        }
      }
    }

    if (shouldDelete) {
      await git.run(['branch', '-D', 'dev'], workingDirectory: currentGlobalEditorRootPath);
      final createDev = await git.run(['branch', 'dev'], workingDirectory: currentGlobalEditorRootPath);
      if (!createDev.isSuccess) {
        throw Exception('Failed to create dev branch: ${createDev.stderr}');
      }
    }
  }

  String _timestampYmdHms(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year.toString().padLeft(4, '0')}'
        '${two(dt.month)}'
        '${two(dt.day)}'
        '${two(dt.hour)}'
        '${two(dt.minute)}'
        '${two(dt.second)}';
  }

  String _sanitizeAiBranchName(String? input) {
    final suffixRaw = (input ?? '').trim().toLowerCase();
    String suffix = suffixRaw.replaceAll(RegExp(r'[^a-z0-9-]+'), '-');
    suffix = suffix.replaceAll(RegExp(r'-+'), '-');
    suffix = suffix.replaceAll(RegExp(r'^-+'), '').replaceAll(RegExp(r'-+\$'), '');
    if (suffix.isEmpty) {
      final ts = _timestampYmdHms(DateTime.now());
      return 'ai/$ts';
    }
    return 'ai/$suffix';
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    required bool isBusy,
  }) {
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

class _PlanStatusBanner extends StatelessWidget {
  final AiCodeJobManager jobManager;
  final VoidCallback? onEditStart;

  const _PlanStatusBanner({required this.jobManager, this.onEditStart});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: jobManager,
      builder: (context, _) {
        GenerationJob? planJob;
        try {
          planJob = jobManager.jobs.firstWhere(
            (j) => j.type == JobType.plan && j.status == JobStatus.success && j.result is CodePlanResult,
          );
        } catch (_) {}

        if (planJob == null) return const SizedBox.shrink();

        final planResult = planJob.result as CodePlanResult;
        final promptPreview =
            planJob.prompt.length > 50 ? '${planJob.prompt.substring(0, 50)}...' : planJob.prompt;

        return Container(
          margin: const EdgeInsets.only(bottom: 0),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Theme.of(context).colorScheme.primary.withOpacity(0.3)),
          ),
          child: Row(
            children: [
              const Icon(Icons.rule_folder_outlined, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Current Plan: $promptPreview',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => _showCriteriaEditor(context, planJob!),
                icon: const Icon(Icons.edit_note),
                label: const Text('View/Edit Criteria'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showCriteriaEditor(BuildContext context, GenerationJob planJob) async {
    onEditStart?.call();

    final planResult = planJob.result as CodePlanResult;
    final initialText = planResult.acceptanceCriteria.join('\n');
    final controller = TextEditingController(text: initialText);

    final newCriteriaText = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Acceptance Criteria'),
        content: SizedBox(
          width: 900,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Update the criteria used for review in the automated loop.'),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 15,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'Enter one criterion per line...',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (newCriteriaText != null && newCriteriaText != initialText) {
      final newCriteria =
          newCriteriaText.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

      final newResult = CodePlanResult(
        result: planResult.result,
        fileNameToAddTheTaskTo: planResult.fileNameToAddTheTaskTo,
        tasks: planResult.tasks,
        acceptanceCriteria: newCriteria,
        commitMessage: planResult.commitMessage,
        rawJson: planResult.rawJson,
      );

      jobManager.updateJobResult(planJob.id, newResult);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Acceptance criteria updated.')),
      );
    }
  }
}

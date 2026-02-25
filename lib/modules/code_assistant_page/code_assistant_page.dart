//PLAN we recently updated the way we feed code files into AI (currently the OpenAiDataSource and it's payloads are more advanced than gemini counterpart) which is by having individual entries in the payload for each file instead of all in one big String. This runs successfully for the Ask Generic Assistant (and OpenAiDataSource, Gemini untested comes later) but needs to be rolled out to every other function, orchestration and data source function to work unified. Also some payload instructions need to be adjusted as well. The goal is to unify and make the project cleaner overall. The second part of the plan is to update the way 'Plan implementation from prompt' button function works by following the same pattern how we attach conversations and/or code text files to payloads by simply giving it it;s own entry in the payload.
//PLAN second plan: Make the conversation history also available for the plan job of the 'plan implementation' orchestrated flow which outputs the CodePlanResult (but make it not available for the subsequent job of continue code and reviews) if selected.
import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/conversation.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/code_file_import_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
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
import 'utils/qa_workflow_orchestrator.dart'; // Import QA orchestrator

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
    // Honor the global provider selection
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
  ImageContextSettings _selectedArtworkContext = kArtworkPresets.first; // default "None"

  bool _cleanupBusy = false;
  bool _alwaysAutoRun = true;
  bool _visualReviewEnabled = true;
  bool _grantProjectAccess = false;
  bool _useGoogleSearch = false;

  // Artwork pipeline controls
  int _imagesPerScene = 3;
  int _numberOfScenes = 20;

  // Global context images
  List<ContextImage> _contextImages = [];

  // Selected conversation references
  List<ConversationSummary> _conversationRefs = [];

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

  void _addContextImages(List<String> paths) async {
    for (var p in paths) {
      if (_contextImages.length >= 10) break;

      try {
        final file = File(p);
        if (await file.exists()) {
          // Only derive mime type and create object; loading base64 is deferred to usage.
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

  GenerationJob _startJob(
    JobType type,
    String prompt, {
    Future<PersistableResult> Function(String)? overrideGenerator,
    String? titleSuffix,
    String? conversationId,
    String? conversationAnswerId,
  }) {
    // Capture context images state at job start time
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

    // Snapshot current path at the time the job starts.
    final basePath = currentGlobalEditorRootPath;

    // Ensure project config is loaded for additional instructions
    // (best-effort; no need to await synchronously here)
    // ignore: unawaited_futures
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
          // QA flows are special, they start a job that is then orchestrated
          // We use a dummy generator here, the real work happens in the UI callback or side effect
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

    // Capture context images for the pipeline run
    final currentContext = List<ContextImage>.from(_contextImages);

    // 1) Create parent job summarizing the run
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

    // 2) For each scene: schedule an imagine job; inside it, schedule prompt crafting; inside that, schedule images
    // final presetInstructions = _composeArtworkPresetInstructions(_selectedArtworkContext);

    for (int i = 1; i <= _numberOfScenes; i++) {
      // All network actions are performed inside job generators to keep UI responsive and follow the job model
      GlobalJobStarter.instance.startSubJob(
        type: JobType.artworkImagine,
        prompt: 'Imagine artwork for scene $i',
        generator: (_) async {
          final ds = AiSourceFactory.preferred();
          final imagineRes = await ds.imagineArtwork(input: promptInput, contextImages: currentContext);

          // Once imagine is done, spawn prompt crafting as a child job

          for (int j = 1; j <= _imagesPerScene; j++) {
            final batchIndex = j; // capture loop var
            GlobalJobStarter.instance.startSubJob(
              type: JobType.imageCreate,
              prompt: imagineRes.description,
              generator: (p) async {
                // Use preferred image generator for image creation jobs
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

    // Progress dialog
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
      Navigator.of(context).pop(); // close progress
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
          // If we are not on dev, try to sync dev to current and checkout dev so QA loop starts fresh on dev.
          try {
            await _handleDevBranchLogic(git, currentBranch);
            await git.run(['checkout', 'dev'], workingDirectory: currentGlobalEditorRootPath);
          } catch (e) {
            if (mounted)
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('QA aborted: $e')));
            return;
          }
        }
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error checking git: $e')));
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
            if (mounted)
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('QA aborted: $e')));
            return;
          }
        }
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error checking git: $e')));
      return;
    }

    final qaJob = _startJob(JobType.qaRun, 'Starting QA execution loop...');
    final orch = QaWorkflowOrchestrator(
        manager: _jobManager,
        aiDataSource: AiSourceFactory.preferred(),
        rootPath: currentGlobalEditorRootPath);
    await orch.runExecutionLoop(qaJob);
  }

  Future<void> _planFromPrompt() async {
    final promptRaw = _controller.text.trim();
    if (promptRaw.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a plan prompt.')),
      );
      return;
    }

    // Normalize to single line
    final prompt = promptRaw.replaceAll('\n', ' ').trim();
    final fullInputPrompt = '//PLAN $prompt';

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Generating project snapshots...'), duration: Duration(seconds: 1)),
    );

    try {
      final snap = await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(
          rootPath: currentGlobalEditorRootPath);

      final assets =
          await ProjectSnapshotBuilder.buildAssetListSnapshot(rootPath: currentGlobalEditorRootPath);

      final fullContext = '$fullInputPrompt\n\n$snap\n\n// ASSETS LIST\n$assets';

      // Setup Git context similar to file picker flow
      final branch = _sanitizeAiBranchName('plan-${_firstWords(prompt, 3).replaceAll(' ', '-')}');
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

      // Ensure config
      await ProjectConfigProvider.setCurrentForRoot(currentGlobalEditorRootPath);

      final currentContext = List<ContextImage>.from(_contextImages);

      final job = _startJob(
        JobType.plan,
        fullInputPrompt,
        overrideGenerator: (_) async {
          final AiDataSource ds = AiSourceFactory.preferred();
          // Use fullContext instead of just the prompt string 'p' so the AI sees the code.
          return ds.planImplementation(fullContext, contextImages: currentContext);
        },
      );

      // Wait for job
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
          // Provider selector (Gemini/OpenAI). Defaults to Gemini when available.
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
          // Git Tool action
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
          // Assets Viewer action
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
            // Top card with a minimum height, remains usable even when job list grows.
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
                            // Context Images Selector (for all supported providers)
                            ValueListenableBuilder<AiProvider>(
                              valueListenable: AiSourceFactory.providerNotifier,
                              builder: (context, provider, _) {
                                // Condition removed to allow for all providers (e.g. OpenAI)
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
                                      // Google Search toggle (Gemini only for now)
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

                                      // No dialog prompts anymore; generate branch name automatically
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
                                            // New safe reset logic for dev branch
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
                                          // Store base info if available; working branch unknown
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
                                        // proceed without git context
                                        if ((baseBranch ?? '').isNotEmpty && (baseCommit ?? '').isNotEmpty) {
                                          GitWorkflowContext.instance.setPlanBaseForRoot(
                                            currentGlobalEditorRootPath,
                                            baseBranch: baseBranch!,
                                            baseCommit: baseCommit!,
                                          );
                                        }
                                      }

                                      // Ensure additional instructions provider is set
                                      await ProjectConfigProvider.setCurrentForRoot(
                                          currentGlobalEditorRootPath);

                                      final currentContext = List<ContextImage>.from(_contextImages);

                                      final job = _startJob(
                                        JobType.plan,
                                        result.prompt,
                                        overrideGenerator: (p) async {
                                          final AiDataSource ds = AiSourceFactory.preferred();
                                          return ds.planImplementation(p, contextImages: currentContext);
                                        },
                                      );

                                      await _awaitJob(job);
                                      if (!mounted) return;

                                      if (job.status == JobStatus.success &&
                                          job.result is CodePlanResult &&
                                          _alwaysAutoRun) {
                                        // Register auto-resume for this plan group implicitly via runPlanWorkflowAuto
                                        // Pass callback for visual review if enabled (this handles the job/ui registration internally)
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
                                        const Text('visual review'),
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

                                      // Early exit on empty/whitespace-only input
                                      if (raw.isEmpty) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Please enter a prompt.')),
                                        );
                                        return;
                                      }

                                      final cap = ImageBatchInputParser.splitAndCap(raw);

                                      // Guard against inputs that parse to zero items (e.g., only separators)
                                      if (cap.items.isEmpty) {
                                        return;
                                      }

                                      final items = cap.items;
                                      final truncated = cap.truncatedCount;

                                      if (truncated > 0) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                              content: Text(
                                                  'Only the first ${ImageBatchInputParser.maxBatch} items will be processed; $truncated items were ignored.')),
                                        );
                                      }

                                      // Common style/title suffix
                                      final styleFolderName = _selectedArtworkContext.isNeutral
                                          ? 'no specific style'
                                          : _selectedArtworkContext.name;
                                      final styleTitleSuffix = _selectedArtworkContext.isNeutral
                                          ? null
                                          : _selectedArtworkContext.name;

                                      final currentContext = List<ContextImage>.from(_contextImages);

                                      if (items.length <= 1) {
                                        // Single-image flow (existing behavior)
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
                                            // Optionally set a base name from prompt first words
                                            final base = _slugFromText(_firstWords(raw, 6));
                                            if (base.trim().isNotEmpty) res.baseFileName = base;
                                            return res;
                                          },
                                        );
                                        return;
                                      }

                                      // Batch flow: parent job + children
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
                                          final runIndexWithinItem = k; // 1-based
                                          GlobalJobStarter.instance.startSubJob(
                                            type: JobType.imageCreate,
                                            prompt: composed,
                                            generator: (p) async {
                                              final res = await widget.onCreateImage(p, currentContext);
                                              res.styleFolderName = styleFolderName;
                                              // Base file name preference: explicit name else slug of first words of prompt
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
                                  SizedBox(
                                    height: 8,
                                  ),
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
                                        SizedBox(
                                          width: 8,
                                        ),
                                        Text('Run Update Tests')
                                      ],
                                    ),
                                  ),
                                  SizedBox(
                                    height: 8,
                                  ),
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
                                        SizedBox(
                                          width: 8,
                                        ),
                                        Text('Run Tests')
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: 50,
                            ),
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

  // This callback is used by WorkflowOrchestrator internally now, but kept for type signature compatibility
  Future<List<ContextImage>?> _onVisualReviewRequest(List<ContextImage> currentImages) async {
    if (!mounted) return null;
    return VisualReviewDialog.show(context, initialImages: currentImages);
  }

  Future<void> _handleDevBranchLogic(GitClient git, String baseBranch) async {
    // Check if 'dev' exists
    final branchesRes =
        await git.run(['branch', '--list', 'dev'], workingDirectory: currentGlobalEditorRootPath);
    final devExists = branchesRes.isSuccess && branchesRes.stdout.trim().isNotEmpty;

    bool shouldDelete = true;

    if (devExists) {
      // Check if dev is ahead of baseBranch
      final logRes = await git.run(
        ['log', '$baseBranch..dev', '--oneline'],
        workingDirectory: currentGlobalEditorRootPath,
      );
      final isAhead = logRes.isSuccess && logRes.stdout.trim().isNotEmpty;

      if (isAhead) {
        // Prompt user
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
          // Attempt merge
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
          // Cancel
          throw Exception('User cancelled dev branch reset');
        }
      }
    }

    if (shouldDelete) {
      // Force delete 'dev' if it exists (ignore failure if it doesn't)
      await git.run(['branch', '-D', 'dev'], workingDirectory: currentGlobalEditorRootPath);
      // Create fresh 'dev' from current state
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
    // Fix trailing hyphen trimming regex (no newline in pattern)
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

/// Banner widget to show current plan status and allow editing Acceptance Criteria.
class _PlanStatusBanner extends StatelessWidget {
  final AiCodeJobManager jobManager;
  final VoidCallback? onEditStart;

  const _PlanStatusBanner({required this.jobManager, this.onEditStart});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: jobManager,
      builder: (context, _) {
        // Find the most recent successful plan job
        // We look for a Plan job that is either running or successful, but preferably successful to show criteria.
        // Actually, if an orchestration is running, we want the plan job that started it.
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
                    // Text(
                    //   '${planResult.tasks.length} tasks defined • ${planResult.acceptanceCriteria.length} acceptance criteria',
                    //   style: Theme.of(context).textTheme.bodySmall,
                    // ),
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

      // Update the job in manager
      // Accessing manager from closure captured in build
      // We need to find the job again or assume ID is stable
      // Ideally we'd call a method on the manager passed in.
      // Since we have `jobManager` as a field in this widget:
      jobManager.updateJobResult(planJob.id, newResult);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Acceptance criteria updated.')),
      );
    }
  }
}

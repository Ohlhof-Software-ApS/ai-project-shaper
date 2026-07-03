import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/conversation.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/structured_input_normalizer.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/conversations_selector.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/project_config_editor_page.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/visual_review_dialog.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/conversation_picker_modal.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/conversation_view_modal.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/marker_comment_cleaner.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/plan_detector.dart';
import 'package:ai_project_shaper/modules/editor_browser/presentation/pages/editor_file_picker_modal_page.dart';
import 'package:ai_project_shaper/modules/editor_browser/presentation/widgets/editor_file_picker_button.dart';
import 'package:ai_project_shaper/modules/git/git_client.dart';
import 'package:ai_project_shaper/modules/git/git_workflow_context.dart';
import 'package:ai_project_shaper/modules/git/ui/git_tool_page.dart';
import 'package:ai_project_shaper/modules/project_selection/project_picker_model_button.dart';
import 'package:flutter/material.dart';

import 'widgets/growing_multiline_field.dart';
import 'widgets/job_list.dart';
import 'utils/job_manager.dart';
import 'utils/job_models.dart';
import 'utils/global_job_starter.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'widgets/job_result_viewer.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'widgets/assets_image_viewer_page.dart';
import 'utils/project_config.dart';
import 'ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/context_images_selector.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/latest_screenshot_button.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/assistant_workflow_service.dart';

/// Page: prompt input + multiple generation buttons; supports parallel jobs with a job list.
class AiCodeAssistantPage extends StatefulWidget {
  /// Provide your async code generator. It receives the prompt and returns a CodeResult or CodeUpdateResult.
  const AiCodeAssistantPage({
    super.key,
    this.onCreateImage = _createImageGenerator,
    this.onGenerateGeneric = _genericGenerator,
  });
  // New: image generation
  final Future<ImageResult> Function(
          String prompt, List<ContextImage>? contextImages, String? aspectRatio, String? resolution)
      onCreateImage;
  // New: generic prompt
  final Future<SimpleTextResult> Function(String prompt, List<ContextImage>? contextImages) onGenerateGeneric;

  static Future<ImageResult> _createImageGenerator(
      String prompt, List<ContextImage>? contextImages, String? aspectRatio, String? resolution) async {
    final rootPath = currentGlobalEditorRootPath;
    final addIns = ProjectConfigProvider.currentAdditional;
    final AiDataSource ds = AiSourceFactory.createImageGenerator(projectRoot: rootPath, additionalInstructions: addIns);
    try {
      return await ds.createImage(prompt,
          contextImages: contextImages, aspectRatio: aspectRatio, resolution: resolution);
    } catch (e) {
      return await ds.createImage(
          'generate a visual image response to this user input (might be in other languages, then stay in the language the following text is in regarding potential text in the image): $prompt',
          contextImages: contextImages,
          aspectRatio: aspectRatio,
          resolution: resolution);
    }
  }

  static Future<SimpleTextResult> _genericGenerator(String prompt, List<ContextImage>? contextImages) async {
    final rootPath = currentGlobalEditorRootPath;
    final addIns = ProjectConfigProvider.currentAdditional;
    final AiDataSource ds = AiSourceFactory.create(projectRoot: rootPath, additionalInstructions: addIns);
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

  final ConversationManager _conversationManager = ConversationManager.instance;

  bool _cleanupBusy = false;
  bool _alwaysAutoRun = true;
  bool _usePersistantMarketingImages = false;
  bool _visualReviewEnabled = false;
  List<String> _pickedFolderPaths = [];
  String _displayCoreFolder = 'lib';
  bool _useGoogleSearch = true;
  int _imagesPerScene = 3;
  int _numberOfScenes = 3;

  String _imageResolution = '1K';
  String _imageAspectRatio = '1:1';

  final List<ContextImage> _contextImages = List<ContextImage>.empty(growable: true);
  ConversationSummary? _selectedConversation;

  @override
  void initState() {
    super.initState();
    _updateDisplayCoreFolder();
  }

  Future<void> _updateDisplayCoreFolder() async {
    final coreAbs = await ProjectConfigProvider.getCoreProjectFolderPath(currentGlobalEditorRootPath);
    final normRoot = currentGlobalEditorRootPath.replaceAll('\\', '/').trim();
    final normCore = coreAbs.replaceAll('\\', '/').trim();
    String display = normCore;
    if (normCore.startsWith(normRoot)) {
      display = normCore.substring(normRoot.length);
      if (display.startsWith('/')) display = display.substring(1);
    }
    if (mounted) {
      setState(() {
        _displayCoreFolder = display.isEmpty ? '/' : display;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _addContextImages(List<String> paths) async {
    for (var p in paths) {
      if (_contextImages.length >= 16) break;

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
    ScreenshotMover.moveBackIfScreenshot(_contextImages[index].path);
    setState(() {
      _contextImages.removeAt(index);
    });
  }

  void _clearContextImages({bool restoreScreenshots = true}) {
    if (restoreScreenshots) {
      for (var img in _contextImages) {
        ScreenshotMover.moveBackIfScreenshot(img.path);
      }
    }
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
    setState(() => _selectedConversation = summary);
  }

  void _removeConversationReference() {
    setState(() => _selectedConversation = null);
  }

  Future<void> _refreshConversationSummary(String id) async {
    if (_selectedConversation?.id == id) {
      final summary = await _conversationManager.loadSummary(id, rootPath: currentGlobalEditorRootPath);
      if (summary != null) {
        setState(() => _selectedConversation = summary);
      }
    }
  }

  Future<String?> _buildSelectedConversationHistoryJsonForPlan() async {
    if (_selectedConversation == null) return null;
    final history = await _conversationManager.buildHistoryJsonForIds(
      [_selectedConversation!.id],
      currentGlobalEditorRootPath,
    );
    final trimmed = history.trim();
    if (trimmed.isEmpty || trimmed == '[]') return null;
    return trimmed;
  }

  Future<String?> _resolveGenericScopeFolder(String root) async {
    if (_pickedFolderPaths.isNotEmpty) return _pickedFolderPaths.first;

    return await ProjectConfigProvider.getCoreProjectFolderPath(
      root,
      useOverrideCoreFolder: false,
    );
  }

  Future<String?> _prepareGenericScopeAndRefresh(String root) async {
    final scope = await _resolveGenericScopeFolder(root);
    await ProjectConfigProvider.setCurrentForRoot(root, scopeFolderPath: scope);
    return scope;
  }

  Future<void> _runArtworkPipeline() async {
    String promptInput = _controller.text.trim();
    if (promptInput.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a subject/description for the artwork pipeline.')),
      );
      return;
    }

    await AssistantWorkflowService.instance.runArtworkPipeline(
      promptInput: promptInput,
      contextImages: List.from(_contextImages),
      imageAspectRatio: _imageAspectRatio,
      imageResolution: _imageResolution,
      imagesPerScene: _imagesPerScene,
      numberOfScenes: _numberOfScenes,
      rootPath: currentGlobalEditorRootPath,
    );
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

  String _firstWords(String text, int maxWords) {
    return text.split(RegExp("\\s+")).where((s) => s.trim().isNotEmpty).take(maxWords).join(' ');
  }

  String _slugFromText(String text) => PersistantFileHelper.toSnakeSlug(text);

  Future<GenerationJob?> _askGenericAssistantWithParams({
    required String prompt,
    required bool attachCode,
    required List<String>? scopeFolderPaths,
    required bool useGoogleSearch,
    required List<ContextImage> contextImages,
    required String? overrideConversationId,
  }) async {
    final job = await AssistantWorkflowService.instance.askGenericAssistantWithParams(
      prompt: prompt,
      attachCode: attachCode,
      scopeFolderPaths: scopeFolderPaths,
      useGoogleSearch: useGoogleSearch,
      contextImages: contextImages,
      overrideConversationId: overrideConversationId,
      rootPath: currentGlobalEditorRootPath,
      selectedConversation: _selectedConversation,
    );

    if (overrideConversationId == null && job != null && job.conversationId != null) {
      await _addConversationReference(job.conversationId!);
      await _refreshConversationSummary(job.conversationId!);
      _scheduleConversationSummaryRefresh(job, job.conversationId!);
    }

    return job;
  }

  Future<void> _askGenericAssistant({required bool attachCode}) async {
    final job = await _askGenericAssistantWithParams(
      prompt: _controller.text.trim(),
      attachCode: attachCode,
      scopeFolderPaths: _pickedFolderPaths.isNotEmpty ? _pickedFolderPaths : null,
      useGoogleSearch: _useGoogleSearch,
      contextImages: List.from(_contextImages), // <-- FIX: Cloned list
      overrideConversationId: _selectedConversation?.id,
    );

    if (job != null) {
      _controller.clear();
      _clearContextImages(restoreScreenshots: false);
    }
  }

  Future<void> _askMarketingAssistant() async {
    final currentContext = List<ContextImage>.from(_contextImages);

    if (_usePersistantMarketingImages) {
      final persistantDir =
          Directory('$currentGlobalEditorRootPath/ai_marketing_assistant/persistent_images');
      if (await persistantDir.exists()) {
        try {
          await for (final entity in persistantDir.list()) {
            if (entity is File) {
              final path = entity.path;
              final lower = path.toLowerCase();
              if (lower.endsWith('.png') ||
                  lower.endsWith('.jpg') ||
                  lower.endsWith('.jpeg') ||
                  lower.endsWith('.webp')) {
                String mime = 'image/png';
                if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) mime = 'image/jpeg';
                if (lower.endsWith('.webp')) mime = 'image/webp';

                final fileName = path.split(Platform.pathSeparator).last;
                final nameWithoutExt = fileName.lastIndexOf('.') != -1
                    ? fileName.substring(0, fileName.lastIndexOf('.'))
                    : fileName;
                final description = nameWithoutExt.replaceAll('_', ' ');

                currentContext.add(ContextImage(
                  id: DateTime.now().microsecondsSinceEpoch.toString() + '_' + fileName,
                  path: path,
                  description: description,
                  mimeType: mime,
                ));
              }
            }
          }
        } catch (e) {
          print('Error reading persistant marketing images: $e');
        }
      }
    }

    if (currentContext.isEmpty) {
      AiCodeJobManager.instance.startJob(
        type: JobType.marketingAssistant,
        prompt: _controller.text.trim(),
        generator: (_) async => FailedJobResult(
          errorMessage:
              'Marketing Assistant requires at least one context image (e.g., a screenshot or persistent image).',
        ),
        basePathSnapshot: currentGlobalEditorRootPath,
      );
      return;
    }

    final prompt = _controller.text.trim();

    final job = AiCodeJobManager.instance.startJob(
      type: JobType.marketingAssistant,
      prompt: prompt,
      basePathSnapshot: currentGlobalEditorRootPath,
      generator: (p) async {
        final addIns = await ProjectConfigProvider.getAdditionalAiInstructions(currentGlobalEditorRootPath);
        final ds = AiSourceFactory.create(projectRoot: currentGlobalEditorRootPath, additionalInstructions: addIns);
        return await ds.marketingAssistant(p, contextImages: currentContext);
      },
    );

    if (job != null) {
      _controller.clear();
      _clearContextImages(restoreScreenshots: false);
    }
  }

  Future<void> _planFromPrompt() async {
    final promptRaw = _controller.text;
    if (promptRaw.trim().isEmpty) {
      _showErrorSnackBar('Please enter a plan prompt.');
      return;
    }

    final wrappedPrompt =
        '### PLAN PROMPT MULTILINE ###\n\n $promptRaw\n\n ### PLAN PROMPT MULTILINE END ###';

    await AssistantWorkflowService.instance.startPlanWorkflow(
      flowName: 'plan-from-prompt',
      jobPrompt: wrappedPrompt,
      planDataSourceInput: wrappedPrompt,
      rootPath: currentGlobalEditorRootPath,
      scopeFolderPaths: _pickedFolderPaths.isNotEmpty ? _pickedFolderPaths : null,
      applyOverrideSelection: true,
      contextImages: List.from(_contextImages),
      alwaysAutoRun: _alwaysAutoRun,
      visualReviewEnabled: _visualReviewEnabled,
      conversationHistoryJson: await _buildSelectedConversationHistoryJsonForPlan(),
      onVisualReviewRequest: _onVisualReviewRequest,
    );
  }

  Future<void> _planFromComments() async {
    final root = currentGlobalEditorRootPath.trim();
    if (root.isEmpty || !Directory(root).existsSync()) {
      _showErrorSnackBar('Pick a project first from the top-left project picker.');
      return;
    }

    await AssistantWorkflowService.instance.startPlanWorkflow(
      flowName: 'plan-from-comments',
      jobPrompt: 'Plan implementation from //PLAN comments',
      planDataSourceInput: '',
      rootPath: currentGlobalEditorRootPath,
      scopeFolderPaths: _pickedFolderPaths.isNotEmpty ? _pickedFolderPaths : null,
      applyOverrideSelection: false,
      contextImages: List.from(_contextImages),
      alwaysAutoRun: _alwaysAutoRun,
      visualReviewEnabled: _visualReviewEnabled,
      conversationHistoryJson: await _buildSelectedConversationHistoryJsonForPlan(),
      onVisualReviewRequest: _onVisualReviewRequest,
    );
  }

  Future<void> _savePlan() async {
    final singleLinePrompt = _controller.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLinePrompt.isEmpty) {
      _showErrorSnackBar('Please enter a plan prompt before saving.');
      return;
    }

    try {
      final primaryScope = _pickedFolderPaths.isNotEmpty ? _pickedFolderPaths.first : null;
      final scopeFolderPath = primaryScope ??
          await ProjectConfigProvider.getCoreProjectFolderPath(currentGlobalEditorRootPath,
              useOverrideCoreFolder: false);
      await ProjectConfigProvider.setCurrentForRoot(currentGlobalEditorRootPath,
          scopeFolderPath: scopeFolderPath);

      final allowedExtensions = await ProjectConfigProvider.getAllowedFileExtensions(
        currentGlobalEditorRootPath,
        scopeFolderPath: scopeFolderPath,
      );

      final normalizedAllowedExtensions = _normalizeExtensions(allowedExtensions);

      List<String>? picked = await EditorFilePickerModalPage.show(
        context,
        selectedProjectRoot: currentGlobalEditorRootPath,
        maxSelectableFiles: 1,
        onlyFromAllowedFileExtensions: true,
        allowedFileExtensions: normalizedAllowedExtensions.toList(growable: false),
      );

      if (picked == null || picked.isEmpty) {
        return;
      }

      final selectedFilePath = picked.first;
      final selectedExtension = _extensionOfPath(selectedFilePath);
      if (!normalizedAllowedExtensions.contains(selectedExtension)) {
        _showErrorSnackBar(
          'Selected file extension "$selectedExtension" is not allowed. Allowed: ${normalizedAllowedExtensions.join(', ')}',
        );
        return;
      }

      await AssistantWorkflowService.instance
          .savePlan(targetPath: selectedFilePath, prompt: singleLinePrompt);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved PLAN comment to ${_baseName(selectedFilePath)}'),
        ),
      );
    } catch (e) {
      _showErrorSnackBar('Failed to save PLAN comment: $e');
    }
  }

  Future<void> _openProjectConfigEditor() async {
    final root = currentGlobalEditorRootPath.trim();
    if (root.isEmpty) {
      _showErrorSnackBar('Pick a project first from the top-left project picker.');
      return;
    }

    final scopeFolderPath = await _resolveGenericScopeFolder(root);

    final saved = await ProjectConfigEditorPage.show(
      context,
      projectRootPath: root,
      scopeFolderPath: scopeFolderPath,
    );

    if (saved == true) {
      await ProjectConfigProvider.setCurrentForRoot(root, scopeFolderPath: scopeFolderPath);
      await _updateDisplayCoreFolder();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Project config saved and reloaded.')),
      );
    }
  }

  Set<String> _normalizeExtensions(List<String> extensions) {
    final normalized = <String>{};
    for (final raw in extensions) {
      var ext = raw.trim().toLowerCase();
      if (ext.isEmpty) continue;
      if (!ext.startsWith('.')) ext = '.$ext';
      normalized.add(ext);
    }
    return normalized;
  }

  String _extensionOfPath(String path) {
    final normalized = path.toLowerCase().replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    final name = slash == -1 ? normalized : normalized.substring(slash + 1);
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return '';
    return name.substring(dot);
  }

  String _baseName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    if (slash == -1) return normalized;
    return normalized.substring(slash + 1);
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    final cs = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: cs.error,
        content: Text(
          message,
          style: TextStyle(color: cs.onError),
        ),
      ),
    );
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
    while (true) {
      if (job.status == JobStatus.success ||
          job.status == JobStatus.error ||
          job.status == JobStatus.cancelled) break;
      await Future.delayed(const Duration(milliseconds: 250));
    }
    if (!mounted) return;
    await _refreshConversationSummary(conversationId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
        title: ProjectPickerButton(
          onProjectSelected: (value) {
            currentGlobalEditorRootPath = value.path;
            setState(() {
              _pickedFolderPaths = [];
            });
            ProjectConfigProvider.setOverrideCoreProjectFolder(value.path, null);
            _updateDisplayCoreFolder();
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
          IconButton(
            tooltip: 'Project Config',
            icon: const Icon(Icons.tune),
            onPressed: _openProjectConfigEditor,
          ),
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
              flex: 7,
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
                                    onClearAll: () => _clearContextImages(restoreScreenshots: true),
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
                                    conversation: _selectedConversation,
                                    onLoad: () async {
                                      final id = await ConversationPickerModal.show(
                                          context, currentGlobalEditorRootPath);
                                      if (id != null) {
                                        await _addConversationReference(id);
                                      }
                                    },
                                    onRename: (newName) async {
                                      if (_selectedConversation != null) {
                                        await _conversationManager.renameConversation(
                                            _selectedConversation!.id, newName,
                                            rootPath: currentGlobalEditorRootPath);
                                        await _refreshConversationSummary(_selectedConversation!.id);
                                      }
                                    },
                                    onView: () {
                                      if (_selectedConversation != null) {
                                        ConversationViewModal.show(
                                          context,
                                          conversationId: _selectedConversation!.id,
                                          rootPath: currentGlobalEditorRootPath,
                                          onAskAssistant: _askGenericAssistantWithParams,
                                          jobManager: AiCodeJobManager.instance,
                                          displayCoreFolder: _displayCoreFolder,
                                        );
                                      }
                                    },
                                    onRemove: _removeConversationReference,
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
                                      if (_pickedFolderPaths.isEmpty)
                                        EditorFilePickerButton(
                                          label: 'Pick Scope Folder',
                                          iconData: Icons.folder,
                                          pickDirectory: true,
                                          maxSelectableFiles: 1,
                                          onFilesPicked: (files) {
                                            if (files.isNotEmpty) {
                                              setState(() {
                                                _pickedFolderPaths.add(files.first);
                                              });
                                            }
                                          },
                                        )
                                      else
                                        Expanded(
                                          child: Wrap(
                                            spacing: 8,
                                            runSpacing: 4,
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            children: [
                                              ..._pickedFolderPaths.map((path) {
                                                final relPath = path
                                                    .replaceFirst(currentGlobalEditorRootPath, '')
                                                    .replaceFirst(RegExp(r'^[/\\]'), '');
                                                return Chip(
                                                  label: Text(relPath.isEmpty ? _displayCoreFolder : relPath,
                                                      overflow: TextOverflow.ellipsis),
                                                  onDeleted: () {
                                                    setState(() {
                                                      _pickedFolderPaths.remove(path);
                                                    });
                                                  },
                                                );
                                              }),
                                              EditorFilePickerButton(
                                                label: '+ Folder',
                                                iconData: Icons.add,
                                                pickDirectory: true,
                                                maxSelectableFiles: 1,
                                                onFilesPicked: (files) {
                                                  if (files.isNotEmpty &&
                                                      !_pickedFolderPaths.contains(files.first)) {
                                                    setState(() {
                                                      _pickedFolderPaths.add(files.first);
                                                    });
                                                  }
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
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
                                  SizedBox(
                                    height: 4,
                                  ),
                                  Row(
                                    children: [
                                      Expanded(
                                        flex: 2,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: _actionButton(
                                                    icon: Icons.campaign,
                                                    label: 'Marketing Assistant',
                                                    onPressed: _askMarketingAssistant,
                                                    isBusy: false,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: _actionButton(
                                                    icon: Icons.code,
                                                    label: 'Project Discussion',
                                                    onPressed: () => _askGenericAssistant(attachCode: true),
                                                    isBusy: false,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: _actionButton(
                                                    icon: Icons.chat_bubble_outline,
                                                    label: 'General Assistant',
                                                    onPressed: () => _askGenericAssistant(attachCode: false),
                                                    isBusy: false,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 38),
                                      Expanded(
                                          flex: 1,
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: _compactActionButton(
                                                  icon: Icons.lightbulb_outline,
                                                  label: 'Plan from Prompt',
                                                  onPressed: _planFromPrompt,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              _compactIconActionButton(
                                                icon: Icons.comment_bank_outlined,
                                                tooltip: 'Plan from Comments',
                                                onPressed: _planFromComments,
                                              ),
                                              const SizedBox(width: 6),
                                              _compactIconActionButton(
                                                icon: Icons.save_outlined,
                                                tooltip: 'Save Plan',
                                                onPressed: _savePlan,
                                              ),
                                            ],
                                          )),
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
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Row(
                                        children: [
                                          Checkbox(
                                            value: _usePersistantMarketingImages,
                                            onChanged: (v) => setState(() => _usePersistantMarketingImages =
                                                v ?? _usePersistantMarketingImages),
                                          ),
                                          const Text('use persistant marketing images'),
                                        ],
                                      ),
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
                                    ValueListenableBuilder<AiProvider>(
                                      valueListenable: AiSourceFactory.imageProviderNotifier,
                                      builder: (context, provider, _) {
                                        if (provider != AiProvider.gemini) return const SizedBox.shrink();
                                        return Column(
                                          children: [
                                            const SizedBox(height: 8),
                                            Row(
                                              children: [
                                                Expanded(
                                                    child: Text('Resolution',
                                                        style: Theme.of(context).textTheme.bodySmall)),
                                                DropdownButton<String>(
                                                  value: _imageResolution,
                                                  isDense: true,
                                                  items: ['1K', '2K', '4K']
                                                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                                                      .toList(),
                                                  onChanged: (v) => setState(
                                                      () => _imageResolution = v ?? _imageResolution),
                                                ),
                                              ],
                                            ),
                                            Row(
                                              children: [
                                                Expanded(
                                                    child: Text('Aspect Ratio',
                                                        style: Theme.of(context).textTheme.bodySmall)),
                                                DropdownButton<String>(
                                                  value: _imageAspectRatio,
                                                  isDense: true,
                                                  items: [
                                                    '1:1',
                                                    '2:3',
                                                    '3:2',
                                                    '3:4',
                                                    '4:3',
                                                    '4:5',
                                                    '5:4',
                                                    '9:16',
                                                    '16:9',
                                                    '21:9'
                                                  ]
                                                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                                                      .toList(),
                                                  onChanged: (v) => setState(
                                                      () => _imageAspectRatio = v ?? _imageAspectRatio),
                                                ),
                                              ],
                                            ),
                                          ],
                                        );
                                      },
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

                                        final scope =
                                            await _prepareGenericScopeAndRefresh(currentGlobalEditorRootPath);
                                        final currentContext = List<ContextImage>.from(_contextImages);
                                        final currentAspectRatio = _imageAspectRatio;
                                        final currentResolution = _imageResolution;
                                        AiCodeJobManager.instance.startJob(
                                          type: JobType.imageCreate,
                                          prompt: raw,
                                          titleSuffix: '',
                                          basePathSnapshot: currentGlobalEditorRootPath,
                                          generator: (p) async {
                                            final res = await widget.onCreateImage(
                                                p, currentContext, currentAspectRatio, currentResolution);
                                            res.styleFolderName = 'generated';
                                            final base = _slugFromText(_firstWords(raw, 6));
                                            if (base.trim().isNotEmpty) res.baseFileName = base;
                                            return res;
                                          },
                                        );
                                        return;
                                      },
                                      isBusy: false,
                                    ),
                                    SizedBox(height: 8),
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
              jobManager: AiCodeJobManager.instance,
              onEditStart: () {
                if (!_visualReviewEnabled) {
                  setState(() => _visualReviewEnabled = true);
                }
              },
            ),
            Expanded(
                flex: 3,
                child: JobList(
                  manager: AiCodeJobManager.instance,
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

  Widget _compactActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, height: 1.1),
            ),
          ],
        ),
      ),
    );
  }

  Widget _compactIconActionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.all(10),
            minimumSize: const Size(40, 40),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Icon(icon, size: 16),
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

        bool flowActive = jobManager.jobs.any((j) {
          return (j.groupId == planJob!.id || j.id == planJob.id) &&
              (j.status == JobStatus.queued ||
                  j.status == JobStatus.running ||
                  j.status == JobStatus.saving ||
                  j.status == JobStatus.waiting);
        });

        if (!flowActive) return const SizedBox.shrink();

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
//TODO Remove the manual pick-scope-folder feature from the main Mac UI and wire the active config instead. Delete `_pickedFolderPaths`, all “Pick Scope Folder”, “+ Folder”, scope chip UI, and all workflow call arguments derived from picked folders. Replace the app-bar config icon with a label-based button that opens the config editor and displays the current active config name; truncate labels longer than 6 characters as the first 6 characters plus `...`, while the editor shows the full name. On project selection, reset/initialize that project’s active config to default and refresh the label. Add a `_autoWarn` boolean checkbox next to the existing `always auto-run` checkbox in the same row/area. Implement an auto-warn modal helper that receives snapshot debug data and displays config name, full config file path, active core folder rel paths, allowed extensions (union and/or per-folder), and every project-relative file name in the code snapshot. The modal must have Cancel and Continue; Cancel must prevent the requested job from starting and surface a cancellation message. Pass `autoWarn` and the modal callback to project discussion, plan-from-prompt, and plan-from-comments workflows. Update Save Plan file picking so selectable files are restricted to the active config folder list and allowed extensions rather than any manually chosen scope.

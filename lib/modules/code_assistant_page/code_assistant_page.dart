import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/image_generation_options.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/lyceum_data_source/lyceum_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/conversation.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/work_plan.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/services/assistant_workflow_service.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_manager.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/work_plan_store.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/context_images_selector.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/conversation_picker_modal.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/conversation_view_modal.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/conversations_selector.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/growing_multiline_field.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/job_list.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/latest_screenshot_button.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/project_config_editor_page.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_panel.dart';
import 'package:ai_project_shaper/modules/project_selection/project_picker_model_button.dart';
import 'package:ai_project_shaper/v2/ui/micro_shaper_page.dart';
import 'package:flutter/material.dart';

/// Shaper 2.0: the page.
///
/// Three core functions:
/// - Ask:    General Assistant · Project Discussion · Discuss Build (left)
/// - Build:  WorkPlanPanel (left, below the ask row)
/// - Images: artwork pipeline + create image (right column)
class AiCodeAssistantPage extends StatefulWidget {
  const AiCodeAssistantPage({super.key});

  @override
  State<AiCodeAssistantPage> createState() => _AiCodeAssistantPageState();
}

class _AiCodeAssistantPageState extends State<AiCodeAssistantPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  final ConversationManager _conversationManager = ConversationManager.instance;

  bool _preflight = false;
  bool _useGoogleSearch = true;
  bool _attachPlanContext = false;

  int _imagesPerScene = 3;
  int _numberOfScenes = 3;
  ImageGenerationOptions _imageOptions = const ImageGenerationOptions();

  final List<ContextImage> _contextImages = List<ContextImage>.empty(growable: true);
  ConversationSummary? _selectedConversation;

  @override
  void initState() {
    super.initState();
    _loadActivePlan();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadActivePlan() async {
    try {
      await WorkPlanStore.instance.loadActive(currentGlobalEditorRootPath);
    } catch (e) {
      print('Failed to load active work plan: $e');
    }
  }

  void _onProjectSelected(String path) {
    setState(() {
      currentGlobalEditorRootPath = path;
      _selectedConversation = null;
      _attachPlanContext = false;
    });
    _loadActivePlan();
  }

  // ---------------------------------------------------------------------
  // Context images
  // ---------------------------------------------------------------------

  void _addContextImages(List<String> paths) async {
    for (var p in paths) {
      // if (_contextImages.length >= 16) break;

      try {
        final file = File(p);
        if (await file.exists()) {
          final id = DateTime.now().microsecondsSinceEpoch.toString();
          String mime = 'image/png';
          final lower = p.toLowerCase();
          if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) mime = 'image/jpeg';
          if (lower.endsWith('.webp')) mime = 'image/webp';

          setState(() {
            _contextImages.add(ContextImage(id: id, path: p, base64: null, mimeType: mime));
          });
        }
      } catch (e) {
        _showErrorSnackBar('Failed to check image $p: $e');
      }
    }
  }

  void _removeContextImage(int index) {
    ScreenshotMover.moveBackIfScreenshot(_contextImages[index].path);
    setState(() => _contextImages.removeAt(index));
  }

  void _clearContextImages({bool restoreScreenshots = true}) {
    if (restoreScreenshots) {
      for (var img in _contextImages) {
        ScreenshotMover.moveBackIfScreenshot(img.path);
      }
    }
    setState(() => _contextImages.clear());
  }

  // ---------------------------------------------------------------------
  // Conversations
  // ---------------------------------------------------------------------

  Future<void> _addConversationReference(String conversationId) async {
    final summary =
        await _conversationManager.loadSummary(conversationId, rootPath: currentGlobalEditorRootPath);
    if (summary == null || !mounted) return;
    setState(() => _selectedConversation = summary);
  }

  void _removeConversationReference() {
    setState(() => _selectedConversation = null);
  }

  Future<void> _refreshConversationSummary(String id) async {
    if (_selectedConversation?.id == id) {
      final summary = await _conversationManager.loadSummary(id, rootPath: currentGlobalEditorRootPath);
      if (summary != null && mounted) {
        setState(() => _selectedConversation = summary);
      }
    }
  }

  Future<void> _scheduleConversationSummaryRefresh(GenerationJob job, String conversationId) async {
    while (!job.isTerminal) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    if (!mounted) return;
    await _refreshConversationSummary(conversationId);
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

  // ---------------------------------------------------------------------
  // Ask
  // ---------------------------------------------------------------------

  Future<GenerationJob?> _askGenericAssistantWithParams({
    required String prompt,
    required bool attachCode,
    required bool useGoogleSearch,
    required List<ContextImage> contextImages,
    required String? overrideConversationId,
  }) {
    return _ask(
      prompt: prompt,
      attachCode: attachCode,
      useGoogleSearch: useGoogleSearch,
      contextImages: contextImages,
      overrideConversationId: overrideConversationId,
      discussBuild: false,
    );
  }

  Future<GenerationJob?> _ask({
    required String prompt,
    required bool attachCode,
    required bool useGoogleSearch,
    required List<ContextImage> contextImages,
    required String? overrideConversationId,
    required bool discussBuild,
  }) async {
    final WorkPlan? planContext = _attachPlanContext ? WorkPlanStore.instance.activePlan : null;

    final job = await AssistantWorkflowService.instance.askGenericAssistantWithParams(
      prompt: prompt,
      attachCode: attachCode,
      useGoogleSearch: useGoogleSearch,
      contextImages: contextImages,
      overrideConversationId: overrideConversationId,
      rootPath: currentGlobalEditorRootPath,
      selectedConversation: _selectedConversation,
      autoWarn: _preflight,
      onAutoWarnRequest: _onPreflightRequest,
      discussBuild: discussBuild,
      planContext: planContext,
    );

    if (overrideConversationId == null && job != null && job.conversationId != null) {
      await _addConversationReference(job.conversationId!);
      await _refreshConversationSummary(job.conversationId!);
      _scheduleConversationSummaryRefresh(job, job.conversationId!);
    }

    return job;
  }

  Future<void> _askFromPromptField({required bool attachCode, bool discussBuild = false}) async {
    final prompt = _controller.text.trim();
    if (prompt.isEmpty) {
      _showErrorSnackBar('Please enter a prompt.');
      return;
    }

    try {
      final job = await _ask(
        prompt: prompt,
        attachCode: attachCode,
        useGoogleSearch: _useGoogleSearch,
        contextImages: List.from(_contextImages),
        overrideConversationId: _selectedConversation?.id,
        discussBuild: discussBuild,
      );

      if (job != null) {
        _controller.clear();
        _clearContextImages(restoreScreenshots: false);
      }
    } catch (e) {
      _showErrorSnackBar('$e');
    }
  }

  Future<bool> _onPreflightRequest(String debugInfo) async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Preflight — attached context'),
            content: SizedBox(
              width: 700,
              child: SingleChildScrollView(child: SelectableText(debugInfo)),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
              ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Continue')),
            ],
          ),
        ) ??
        false;
  }

  void _consumePromptAndImages() {
    _controller.clear();
    _clearContextImages(restoreScreenshots: false);
  }

  // ---------------------------------------------------------------------
  // Images
  // ---------------------------------------------------------------------

  static Future<ImageResult> _createImage(
    String prompt,
    List<ContextImage> contextImages,
    ImageGenerationOptions options,
    String rootPath,
  ) async {
    final addIns = ProjectConfigProvider.currentAdditional;
    final ds = AiSourceFactory.createImageGenerator(projectRoot: rootPath, additionalInstructions: addIns);

    try {
      return await ds.createImage(prompt, options: options, contextImages: contextImages);
    } catch (e) {
      return await ds.createImage(
        'generate a visual image response to this user input (might be in other languages, then stay in the language the following text is in regarding potential text in the image): $prompt',
        options: options,
        contextImages: contextImages,
      );
    }
  }

  Future<void> _runArtworkPipeline() async {
    final promptInput = _controller.text.trim();
    if (promptInput.isEmpty) {
      _showErrorSnackBar('Please enter a subject/description for the artwork pipeline.');
      return;
    }

    try {
      await AssistantWorkflowService.instance.runArtworkPipeline(
        promptInput: promptInput,
        contextImages: List.from(_contextImages),
        imageOptions: _imageOptions,
        imagesPerScene: _imagesPerScene,
        numberOfScenes: _numberOfScenes,
        rootPath: currentGlobalEditorRootPath,
      );
    } catch (e) {
      _showErrorSnackBar('$e');
    }
  }

  void _startCreateImageJob() {
    final raw = _controller.text.trim();
    if (raw.isEmpty) {
      _showErrorSnackBar('Please enter a prompt.');
      return;
    }

    final currentContext = List<ContextImage>.from(_contextImages);
    final options = _imageOptions;
    final rootPathSnapshot = currentGlobalEditorRootPath;

    AiCodeJobManager.instance.startJob(
      type: JobType.imageCreate,
      prompt: raw,
      titleSuffix: '${options.aspectRatio} · ${options.resolution}',
      basePathSnapshot: rootPathSnapshot,
      generator: (p) async {
        final res = await _createImage(p, currentContext, options, rootPathSnapshot);
        res.styleFolderName = 'generated';
        final base = PersistantFileHelper.toSnakeSlug(_firstWords(raw, 6));
        if (base.trim().isNotEmpty) res.baseFileName = base;
        res.pairedText = 'Options: ${options.label}\n\nPrompt:\n$raw';
        return res;
      },
    );
  }

  String _firstWords(String text, int maxWords) {
    return text.split(RegExp(r'\s+')).where((s) => s.trim().isNotEmpty).take(maxWords).join(' ');
  }

  // ---------------------------------------------------------------------
  // Config
  // ---------------------------------------------------------------------

  Future<void> _openProjectConfigEditor() async {
    final root = currentGlobalEditorRootPath.trim();
    if (root.isEmpty) {
      _showErrorSnackBar('Pick a project first from the top-left project picker.');
      return;
    }

    final saved = await ProjectConfigEditorPage.show(context, projectRootPath: root);

    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Project config saved and reloaded.')),
      );
    }
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    final cs = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(backgroundColor: cs.error, content: Text(message, style: TextStyle(color: cs.onError))),
    );
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
        title: ProjectPickerButton(onProjectSelected: (value) => _onProjectSelected(value.path)),
        actions: [
          IconButton(
            icon: const Icon(Icons.hub_outlined),
            tooltip: 'Micro Shaper v2',
            onPressed: () async {
              final before = currentGlobalEditorRootPath;
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => MicroShaperPage(rootPath: currentGlobalEditorRootPath)),
              );
              if (mounted && currentGlobalEditorRootPath != before) {
                _onProjectSelected(currentGlobalEditorRootPath);
              }
            },
          ),
          _buildProviderMenu(),
          _buildLyceumModelMenu(),
          const SizedBox(width: 6),
          ValueListenableBuilder<int>(
            valueListenable: ProjectConfigProvider.activeConfigStateNotifier,
            builder: (context, _, __) {
              return FutureBuilder<String>(
                future: ProjectConfigProvider.getActiveConfigNameForRoot(currentGlobalEditorRootPath),
                builder: (context, snapshot) {
                  final name = snapshot.hasError ? 'no config' : (snapshot.data ?? '...');
                  return TextButton.icon(
                    onPressed: _openProjectConfigEditor,
                    icon: const Icon(Icons.tune),
                    label: Text(name),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).appBarTheme.iconTheme?.color ??
                          Theme.of(context).colorScheme.onSurface,
                    ),
                  );
                },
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
                      Expanded(flex: 2, child: _buildLeftColumn()),
                      const SizedBox(width: 12),
                      Expanded(flex: 1, child: _buildImageColumn()),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: JobList(
                manager: AiCodeJobManager.instance,
                onRespondToResult: _handleRespondToResult,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProviderMenu() {
    return ValueListenableBuilder<AiProvider>(
      valueListenable: AiSourceFactory.providerNotifier,
      builder: (context, provider, _) {
        final label = AiSourceFactory.providerLabel(provider);
        IconData iconData;
        switch (provider) {
          case AiProvider.gemini:
            iconData = Icons.auto_awesome;
            break;
          case AiProvider.openai:
          case AiProvider.claude:
            iconData = Icons.psychology;
            break;
          case AiProvider.lyceum:
            iconData = Icons.dns_outlined;
            break;
        }

        return PopupMenuButton<AiProvider>(
          tooltip: 'AI Provider ($label)',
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
                    Icon(_iconForProvider(p)),
                    const SizedBox(width: 8),
                    Text(AiSourceFactory.providerLabel(p)),
                    const Spacer(),
                    if (provider == p) const Icon(Icons.check, size: 16),
                    if (!AiSourceFactory.isAvailable(p)) ...[
                      const SizedBox(width: 8),
                      const Icon(Icons.lock, size: 14),
                    ],
                  ],
                ),
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: Row(
              children: [
                Icon(iconData),
                const SizedBox(width: 6),
                Text(label),
              ],
            ),
          ),
        );
      },
    );
  }

  IconData _iconForProvider(AiProvider p) {
    switch (p) {
      case AiProvider.gemini:
        return Icons.auto_awesome;
      case AiProvider.openai:
      case AiProvider.claude:
        return Icons.psychology;
      case AiProvider.lyceum:
        return Icons.dns_outlined;
    }
  }

  Widget _buildLyceumModelMenu() {
    return ValueListenableBuilder<AiProvider>(
      valueListenable: AiSourceFactory.providerNotifier,
      builder: (context, provider, _) {
        if (provider != AiProvider.lyceum) return const SizedBox.shrink();

        return ValueListenableBuilder<String>(
          valueListenable: AiSourceFactory.lyceumModelNotifier,
          builder: (context, currentModel, _) {
            final displayLabel = LyceumModels.label(currentModel);

            return PopupMenuButton<String>(
              tooltip: 'Lyceum Model: $displayLabel',
              onSelected: (model) => AiSourceFactory.setLyceumModel(model),
              itemBuilder: (ctx) => [
                for (final m in LyceumModels.all)
                  PopupMenuItem<String>(
                    value: m,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            LyceumModels.label(m),
                            style: TextStyle(
                              fontWeight: m == currentModel ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        ),
                        if (m == currentModel) const Icon(Icons.check, size: 16),
                      ],
                    ),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6.0),
                child: Chip(
                  avatar: const Icon(Icons.memory, size: 16),
                  label: Text(
                    _shortModelLabel(currentModel),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _shortModelLabel(String model) {
    if (model.contains('/')) {
      final sub = model.split('/').last;
      return sub.replaceAll('-', ' ');
    }
    return model;
  }

  Widget _buildLeftColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GrowingMultilineField(
          controller: _controller,
          focusNode: _focusNode,
          hintText:
              'Ask, discuss, or describe what to build. Build panel reads this field as intent / notes / WP hint / review focus…',
          minLines: 6,
          maxHeight: 250,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: ContextImagesSelector(
            images: _contextImages,
            onAddImages: _addContextImages,
            onRemoveImage: _removeContextImage,
            onClearAll: () => _clearContextImages(restoreScreenshots: true),
            onDescriptionChanged: (index, val) => setState(() => _contextImages[index].description = val),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8.0),
          child: ConversationsSelector(
            conversation: _selectedConversation,
            onLoad: () async {
              final id = await ConversationPickerModal.show(context, currentGlobalEditorRootPath);
              if (id != null) await _addConversationReference(id);
            },
            onRename: (newName) async {
              if (_selectedConversation != null) {
                await _conversationManager.renameConversation(
                  _selectedConversation!.id,
                  newName,
                  rootPath: currentGlobalEditorRootPath,
                );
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
                );
              }
            },
            onRemove: _removeConversationReference,
          ),
        ),
        _buildAskRow(),
        const SizedBox(height: 10),
        Expanded(
          child: SingleChildScrollView(
            child: WorkPlanPanel(
              rootPath: currentGlobalEditorRootPath,
              promptController: _controller,
              contextImagesProvider: () => List<ContextImage>.from(_contextImages),
              selectedConversationIdProvider: () => _selectedConversation?.id,
              preflight: _preflight,
              onPreflightRequest: _onPreflightRequest,
              onPromptConsumed: _consumePromptAndImages,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAskRow() {
    return ValueListenableBuilder<WorkPlan?>(
      valueListenable: WorkPlanStore.instance.activePlanNotifier,
      builder: (context, plan, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                ValueListenableBuilder<AiProvider>(
                  valueListenable: AiSourceFactory.providerNotifier,
                  builder: (context, provider, _) {
                    if (provider != AiProvider.gemini) return const SizedBox.shrink();
                    return _checkbox(
                        'Google Search', _useGoogleSearch, (v) => setState(() => _useGoogleSearch = v));
                  },
                ),
                _checkbox(
                    'preflight (show attached files)', _preflight, (v) => setState(() => _preflight = v)),
                if (plan != null)
                  _checkbox(
                    'attach active plan as context',
                    _attachPlanContext,
                    (v) => setState(() => _attachPlanContext = v),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: _actionButton(
                    icon: Icons.chat_bubble_outline,
                    label: 'General Assistant',
                    onPressed: () => _askFromPromptField(attachCode: false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _actionButton(
                    icon: Icons.code,
                    label: 'Project Discussion',
                    onPressed: () => _askFromPromptField(attachCode: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _actionButton(
                    icon: Icons.architecture,
                    label: 'Discuss Build',
                    onPressed: () => _askFromPromptField(attachCode: true, discussBuild: true),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _checkbox(String label, bool value, ValueChanged<bool> onChanged) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(width: 8),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // Image column
  // ---------------------------------------------------------------------

  Widget _buildImageColumn() {
    final small = Theme.of(context).textTheme.bodySmall;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Images', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: Text('Image Gen AI', style: small)),
              ValueListenableBuilder<AiProvider>(
                valueListenable: AiSourceFactory.imageProviderNotifier,
                builder: (context, provider, _) {
                  return DropdownButton<AiProvider>(
                    value: provider,
                    isDense: true,
                    items: AiProvider.values
                        .where((p) => p == AiProvider.gemini || p == AiProvider.openai)
                        .map((p) {
                      final label = AiSourceFactory.providerLabel(p);
                      final avail = AiSourceFactory.isAvailable(p);
                      return DropdownMenuItem<AiProvider>(
                        value: p,
                        enabled: avail,
                        child: Text(avail ? label : '$label (N/A)'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) AiSourceFactory.setImagePreferredProvider(val);
                    },
                  );
                },
              ),
            ],
          ),
          _optionDropdown(
            label: 'Resolution',
            value: _imageOptions.resolution,
            items: ImageResolutions.all,
            onChanged: (v) => setState(() => _imageOptions = _imageOptions.copyWith(resolution: v)),
          ),
          _optionDropdown(
            label: 'Aspect Ratio',
            value: _imageOptions.aspectRatio,
            items: ImageAspectRatios.all,
            onChanged: (v) => setState(() => _imageOptions = _imageOptions.copyWith(aspectRatio: v)),
          ),
          ValueListenableBuilder<AiProvider>(
            valueListenable: AiSourceFactory.imageProviderNotifier,
            builder: (context, provider, _) {
              if (provider != AiProvider.openai) return const SizedBox.shrink();
              final size = _imageOptions.openAiSize;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _optionDropdown(
                    label: 'OpenAI model',
                    value: _imageOptions.openAiModel,
                    items: OpenAiImageModels.all,
                    itemLabel: OpenAiImageModels.label,
                    onChanged: (v) => setState(() => _imageOptions = _imageOptions.copyWith(openAiModel: v)),
                  ),
                  _optionDropdown(
                    label: 'Quality',
                    value: _imageOptions.quality,
                    items: OpenAiImageQualities.all,
                    onChanged: (v) => setState(() => _imageOptions = _imageOptions.copyWith(quality: v)),
                  ),
                  _optionDropdown(
                    label: 'Background',
                    value: _imageOptions.background,
                    items: OpenAiImageBackgrounds.all,
                    onChanged: (v) => setState(() => _imageOptions = _imageOptions.copyWith(background: v)),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 2, bottom: 4),
                    child: Text(
                      '→ OpenAI size ${size.label}',
                      style: small?.copyWith(
                        color: size.isExperimental
                            ? Colors.amber.shade900
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          Row(
            children: [
              Expanded(child: Text('Images/scene', style: small)),
              DropdownButton<int>(
                value: _imagesPerScene,
                isDense: true,
                items: List.generate(5, (i) => i + 1)
                    .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
                    .toList(),
                onChanged: (v) => setState(() => _imagesPerScene = v ?? _imagesPerScene),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(child: Text('Scenes', style: small)),
              DropdownButton<int>(
                value: _numberOfScenes,
                isDense: true,
                items: List.generate(100, (i) => i + 1)
                    .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
                    .toList(),
                onChanged: (v) => setState(() => _numberOfScenes = v ?? _numberOfScenes),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _actionButton(icon: Icons.hub, label: 'Run Artwork Pipeline', onPressed: _runArtworkPipeline),
          const SizedBox(height: 8),
          _actionButton(icon: Icons.image_outlined, label: 'Create Image', onPressed: _startCreateImageJob),
        ],
      ),
    );
  }

  Widget _optionDropdown({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String> onChanged,
    String Function(String)? itemLabel,
  }) {
    final small = Theme.of(context).textTheme.bodySmall;
    final safeValue = items.contains(value) ? value : items.first;
    return Row(
      children: [
        Expanded(child: Text(label, style: small)),
        DropdownButton<String>(
          value: safeValue,
          isDense: true,
          items: items
              .map((v) => DropdownMenuItem(value: v, child: Text(itemLabel == null ? v : itemLabel(v))))
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ],
    );
  }

  Widget _actionButton({required IconData icon, required String label, required VoidCallback onPressed}) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        icon: Icon(icon),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}

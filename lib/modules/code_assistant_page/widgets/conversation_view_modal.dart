import 'package:flutter/material.dart';
import '../models/conversation.dart';
import '../models/context_image.dart';
import '../utils/conversation_manager.dart';
import '../utils/job_manager.dart';
import '../utils/job_models.dart';
import 'growing_multiline_field.dart';
import 'context_images_selector.dart';
import 'package:ai_project_shaper/modules/editor_browser/presentation/widgets/editor_file_picker_button.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/latest_screenshot_button.dart';
import 'markdown_util.dart';
import 'dart:io';

typedef AskAssistantCallback = Future<GenerationJob?> Function({
  required String prompt,
  required bool attachCode,
  required List<String>? scopeFolderPaths,
  required bool useGoogleSearch,
  required List<ContextImage> contextImages,
  required String? overrideConversationId,
});

class ConversationViewModal extends StatefulWidget {
  final String conversationId;
  final String rootPath;
  final AskAssistantCallback onAskAssistant;
  final AiCodeJobManager jobManager;
  final String displayCoreFolder;

  const ConversationViewModal({
    super.key,
    required this.conversationId,
    required this.rootPath,
    required this.onAskAssistant,
    required this.jobManager,
    required this.displayCoreFolder,
  });

  static Future<void> show(
    BuildContext context, {
    required String conversationId,
    required String rootPath,
    required AskAssistantCallback onAskAssistant,
    required AiCodeJobManager jobManager,
    required String displayCoreFolder,
  }) {
    return showDialog<void>(
      context: context,
      useSafeArea: false,
      builder: (_) => Dialog.fullscreen(
        child: ConversationViewModal(
          conversationId: conversationId,
          rootPath: rootPath,
          onAskAssistant: onAskAssistant,
          jobManager: jobManager,
          displayCoreFolder: displayCoreFolder,
        ),
      ),
    );
  }

  @override
  State<ConversationViewModal> createState() => _ConversationViewModalState();
}

class _ConversationViewModalState extends State<ConversationViewModal> {
  Conversation? _conversation;
  bool _loading = true;

  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final List<ContextImage> _contextImages = [];
  List<String> _pickedFolderPaths = [];
  bool _useGoogleSearch = false;

  String? _trackedJobId;
  bool _showNewAnswerBanner = false;

  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadConversation();
  }

  @override
  void dispose() {
    widget.jobManager.removeListener(_onJobChanged);
    _controller.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadConversation() async {
    final c =
        await ConversationManager.instance.loadConversation(widget.conversationId, rootPath: widget.rootPath);
    setState(() {
      _conversation = c;
      _loading = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _trackJob(GenerationJob job) {
    _trackedJobId = job.id;
    widget.jobManager.addListener(_onJobChanged);
  }

  void _onJobChanged() {
    if (_trackedJobId == null) return;
    final jobs = widget.jobManager.jobs;
    final idx = jobs.indexWhere((j) => j.id == _trackedJobId);
    if (idx == -1) {
      widget.jobManager.removeListener(_onJobChanged);
      _trackedJobId = null;
      return;
    }

    final job = jobs[idx];
    if (job.status == JobStatus.success) {
      widget.jobManager.removeListener(_onJobChanged);
      _trackedJobId = null;
      _onNewAnswerReady();
    } else if (job.status == JobStatus.error || job.status == JobStatus.cancelled) {
      widget.jobManager.removeListener(_onJobChanged);
      _trackedJobId = null;
    }
  }

  Future<void> _onNewAnswerReady() async {
    await _loadConversation();

    setState(() {
      _showNewAnswerBanner = true;
    });
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() {
          _showNewAnswerBanner = false;
        });
      }
    });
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
            _contextImages.add(ContextImage(id: id, path: p, base64: null, mimeType: mime));
          });
        }
      } catch (_) {}
    }
  }

  Future<void> _handleAsk(bool attachCode) async {
    final prompt = _controller.text.trim();
    if (prompt.isEmpty) return;

    final job = await widget.onAskAssistant(
      prompt: prompt,
      attachCode: attachCode,
      scopeFolderPaths: _pickedFolderPaths.isNotEmpty ? _pickedFolderPaths : null,
      useGoogleSearch: _useGoogleSearch,
      contextImages: List.from(_contextImages),
      overrideConversationId: widget.conversationId,
    );

    if (job != null) {
      _controller.clear();
      _contextImages.clear();
      setState(() {});
      _trackJob(job);
      Future.delayed(const Duration(milliseconds: 500), _loadConversation);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_conversation?.name ?? 'Conversation'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _conversation == null
                        ? const Center(child: Text('Conversation not found.'))
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.all(16),
                            itemCount: _conversation!.messages.length,
                            itemBuilder: (ctx, i) {
                              final m = _conversation!.messages[i];
                              final isPrompt = m.type == ConversationMessageType.prompt;

                              final isNewest = i == _conversation!.messages.length - 1;
                              final animate = isNewest && _showNewAnswerBanner;

                              Widget bubble = Align(
                                alignment: isPrompt ? Alignment.centerRight : Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.symmetric(vertical: 8),
                                  padding: const EdgeInsets.all(12),
                                  constraints:
                                      BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
                                  decoration: BoxDecoration(
                                    color: isPrompt
                                        ? Theme.of(context).colorScheme.primaryContainer
                                        : Theme.of(context).colorScheme.secondaryContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        m.label,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: isPrompt
                                              ? Theme.of(context).colorScheme.onPrimaryContainer
                                              : Theme.of(context).colorScheme.onSecondaryContainer,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      MarkdownRender(markdown: m.content),
                                    ],
                                  ),
                                ),
                              );

                              if (animate) {
                                return TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0.0, end: 1.0),
                                  duration: const Duration(milliseconds: 600),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, val, child) {
                                    return Opacity(
                                      opacity: val,
                                      child: Transform.translate(
                                        offset: Offset(0, 50 * (1 - val)),
                                        child: child,
                                      ),
                                    );
                                  },
                                  child: bubble,
                                );
                              }
                              return bubble;
                            },
                          ),
              ),
              const Divider(height: 1),
              Container(
                padding: const EdgeInsets.all(16),
                color: Theme.of(context).colorScheme.surface,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GrowingMultilineField(
                      controller: _controller,
                      focusNode: _focusNode,
                      hintText: 'Type your message...',
                      minLines: 3,
                      maxHeight: 200,
                    ),
                    const SizedBox(height: 8),
                    ValueListenableBuilder(
                      valueListenable: AiSourceFactory.providerNotifier,
                      builder: (context, provider, _) {
                        return ContextImagesSelector(
                          images: _contextImages,
                          onAddImages: _addContextImages,
                          onRemoveImage: (i) {
                            ScreenshotMover.moveBackIfScreenshot(_contextImages[i].path);
                            setState(() => _contextImages.removeAt(i));
                          },
                          onClearAll: () {
                            for (var img in _contextImages) {
                              ScreenshotMover.moveBackIfScreenshot(img.path);
                            }
                            setState(() => _contextImages.clear());
                          },
                          onDescriptionChanged: (i, v) => setState(() => _contextImages[i].description = v),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (_pickedFolderPaths.isEmpty)
                          EditorFilePickerButton(
                            label: 'Scope Folder',
                            iconData: Icons.folder,
                            pickDirectory: true,
                            maxSelectableFiles: 1,
                            onFilesPicked: (files) {
                              if (files.isNotEmpty) setState(() => _pickedFolderPaths = [files.first]);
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
                                      .replaceFirst(widget.rootPath, '')
                                      .replaceFirst(RegExp(r'^[/\\]'), '');
                                  return Chip(
                                    label: Text(relPath.isEmpty ? widget.displayCoreFolder : relPath,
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
                                    if (files.isNotEmpty && !_pickedFolderPaths.contains(files.first)) {
                                      setState(() {
                                        _pickedFolderPaths.add(files.first);
                                      });
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        ValueListenableBuilder(
                          valueListenable: AiSourceFactory.providerNotifier,
                          builder: (context, provider, _) {
                            if (provider != AiProvider.gemini) return const SizedBox.shrink();
                            return Row(
                              children: [
                                const SizedBox(width: 16),
                                Checkbox(
                                  value: _useGoogleSearch,
                                  onChanged: (v) => setState(() => _useGoogleSearch = v ?? false),
                                ),
                                const Text('Google Search'),
                              ],
                            );
                          },
                        ),
                        const Spacer(),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.code),
                          label: const Text('Project Discussion'),
                          onPressed: () => _handleAsk(true),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.chat_bubble_outline),
                          label: const Text('General Assistant'),
                          onPressed: () => _handleAsk(false),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_showNewAnswerBanner)
            Positioned(
              top: 40,
              left: 0,
              right: 0,
              child: Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.elasticOut,
                  builder: (context, val, child) {
                    return Transform.scale(
                      scale: val,
                      child: Opacity(
                        opacity: val > 1
                            ? 1.0
                            : val < 0
                                ? 0.0
                                : val,
                        child: child,
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Colors.purpleAccent, Colors.blueAccent]),
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.purpleAccent.withOpacity(0.5),
                          blurRadius: 20,
                          spreadRadius: 5,
                        ),
                      ],
                    ),
                    child: const Text(
                      'ACHIEVEMENT UNLOCKED: NEW ANSWER ADDED',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
//TODO Remove the manual scope folder picker from the conversation view modal. Delete `_pickedFolderPaths`, the “Scope Folder”/“+ Folder” UI, chips, and the `scopeFolderPaths` argument from `AskAssistantCallback`. Conversation project-discussion requests should use the current active project config via the parent/service. If auto-warn is enabled in the parent flow, ensure conversation project-discussion calls can still trigger the parent’s auto-warn callback before attaching code.

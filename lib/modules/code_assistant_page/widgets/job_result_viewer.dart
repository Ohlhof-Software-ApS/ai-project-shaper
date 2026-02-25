import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/code_text_view.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_path_resolver.dart';
import 'package:ai_project_shaper/modules/new_project_modal/ui/widgets/markdown_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'image_mask_editor_page.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/editor_browser/presentation/pages/editor_file_picker_modal_page.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/global_job_starter.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/plan_host_scope_guard.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/image_processing_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';

class JobResultViewer extends StatefulWidget {
  const JobResultViewer({
    super.key,
    required this.job,
    this.allJobs,
    this.viewerScrollController,
    this.leftListScrollController,
    this.fileViewerControllers,
    this.onRespondToResult,
  });

  final GenerationJob job;
  final List<GenerationJob>? allJobs;

  /// Optional external ScrollController for the right-hand viewer area.
  /// If provided, the viewer will not dispose it.
  final ScrollController? viewerScrollController;

  /// Optional external ScrollController for the left file list.
  /// If provided, the viewer will not dispose it.
  final ScrollController? leftListScrollController;

  /// Optional per-file controllers keyed by the displayed file name. When
  /// provided, the viewer will use the matching controller for the active file
  /// (Markdown/Dart/plain) and will not dispose any of these controllers.
  final Map<String, ScrollController>? fileViewerControllers;

  final ValueChanged<GenerationJob>? onRespondToResult;

  static Future<void> open({
    required BuildContext context,
    required GenerationJob job,
    List<GenerationJob>? allJobs,
    ValueChanged<GenerationJob>? onRespondToResult,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => JobResultViewer(
          job: job,
          allJobs: allJobs,
          onRespondToResult: onRespondToResult,
        ),
        fullscreenDialog: true,
      ),
    );
  }

  @override
  State<JobResultViewer> createState() => _JobResultViewerState();
}

class _JobResultViewerState extends State<JobResultViewer> {
  late List<GenerationJob> _allJobs;
  int _jobIndex = 0;
  late GenerationJob _currentJob;
  late JobPathResolver _pathResolver;

  Map<String, String> _files = const {};
  List<String> _orderedKeys = const [];
  int _selectedIndex = 0;

  // Viewer controllers (right pane)
  ScrollController? _viewerScrollController;
  bool _disposeViewerCtrl = false;

  // Optional per-file external controllers map
  Map<String, ScrollController>? get _fileControllers => widget.fileViewerControllers;

  // Left list controller
  ScrollController? _leftListController;
  bool _disposeLeftCtrl = false;

  // NEW: Assets list controller (left pane, Assets section)
  late final ScrollController _assetsListController;

  final Map<String, double> _scrollOffsets = <String, double>{};

  bool _isImageMode = false;
  List<Uint8List> _images = const [];
  List<String>? _savedFilePaths;

  // Plan/Eval metadata
  List<String> _planTasks = const [];
  List<String> _planFileNames = const [];
  List<String> _planAcceptanceCriteria = const [];
  List<String> _evaluationTasks = const [];

  final Map<String, Set<int>> _addedByJobId = {};

  final TextEditingController _iterCtrl = TextEditingController(text: '10');
  bool _autoLoopRunning = false;
  String? _autoLoopStatus;

  // NEW: Asset prompts state
  List<String> _assetNames = const [];
  List<String> _assetPrompts = const [];
  int _selectedAssetIndex = 0;
  bool _isAssetPromptMode = false;

  // Gate: only show assets UI for CodeUpdateResult
  bool _isCodeUpdateResult = false;

  @override
  void initState() {
    super.initState();

    // Wire viewer and left list controllers (use external if supplied)
    _viewerScrollController = widget.viewerScrollController ?? ScrollController();
    _disposeViewerCtrl = widget.viewerScrollController == null;

    _leftListController = widget.leftListScrollController ?? ScrollController();
    _disposeLeftCtrl = widget.leftListScrollController == null;

    _assetsListController = ScrollController();

    final provided = widget.allJobs;
    if (provided != null && provided.isNotEmpty) {
      _allJobs = List<GenerationJob>.from(provided);
      _jobIndex = _allJobs.indexWhere((j) => j.id == widget.job.id);
      if (_jobIndex < 0) _jobIndex = 0;
    } else {
      _allJobs = [widget.job];
      _jobIndex = 0;
    }

    _currentJob = _allJobs[_jobIndex];
    _pathResolver = JobPathResolver(_currentJob.basePathSnapshot);
    _refreshFromJob(_currentJob);
  }

  @override
  void dispose() {
    _iterCtrl.dispose();
    if (_disposeViewerCtrl) {
      _viewerScrollController?.dispose();
    }
    if (_disposeLeftCtrl) {
      _leftListController?.dispose();
    }
    _assetsListController.dispose();
    super.dispose();
  }

  ScrollController _activeViewerControllerForCurrent() {
    if (_orderedKeys.isNotEmpty && _fileControllers != null) {
      final key = _orderedKeys[_selectedIndex];
      final c = _fileControllers![key];
      if (c != null) return c;
    }
    return _viewerScrollController!;
  }

  void _refreshFromJob(GenerationJob job) {
    final res = job.result;
    _planTasks = const [];
    _planFileNames = const [];
    _planAcceptanceCriteria = const [];
    _evaluationTasks = const [];

    _scrollOffsets.clear();

    // Reset asset state for any new job
    _assetNames = const [];
    _assetPrompts = const [];
    _selectedAssetIndex = 0;
    _isAssetPromptMode = false;
    _isCodeUpdateResult = false;

    if (res is ImageResult) {
      _isImageMode = true;
      _images = List<Uint8List>.from(res.images);
      _savedFilePaths = res.savedFilePaths?.toList();
      _orderedKeys = List<String>.generate(
        _images.length,
        (i) => 'image_${(i + 1).toString().padLeft(2, '0')}.png',
      );
      _files = const {};
    } else if (res is PersistableResult) {
      _isImageMode = false;
      _files = Map<String, String>.from(res.filesToPersistWithRaw());
      _orderedKeys = _files.keys.toList()..sort();
      _images = const [];
      _savedFilePaths = null;

      if (res is CodePlanResult) {
        _planTasks = List<String>.from(res.tasks);
        _planFileNames = List<String>.from(res.fileNameToAddTheTaskTo);
        // _planAcceptanceCriteria = List<String>.from(res.acceptanceCriteria);
      } else if (res is CodeEvaluationResult) {
        _evaluationTasks = List<String>.from(res.tasks);
      }

      // If result is CodeUpdateResult, capture assets arrays and set gate flag
      if (res is CodeUpdateResult) {
        _isCodeUpdateResult = true;
        _assetNames = res.imageAssets.map((a) => a.name).toList();
        _assetPrompts = res.imageAssets.map((a) => a.prompt).toList();
        if (_assetNames.isNotEmpty) {
          _selectedAssetIndex = 0;
        }
      }
    } else {
      _isImageMode = false;
      _files = const {};
      _orderedKeys = const [];
      _images = const [];
      _savedFilePaths = null;
    }

    _selectedIndex = 0;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctrl = _activeViewerControllerForCurrent();
      if (ctrl.hasClients) {
        try {
          ctrl.jumpTo(0);
        } catch (_) {}
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AiProvider>(
      valueListenable: AiSourceFactory.providerNotifier,
      builder: (context, provider, _) {
        final isPlanJob = _currentJob.result is CodePlanResult;
        final showRespond = _currentJob.type == JobType.generic && _currentJob.conversationId != null;
        final canRespond = showRespond;

        return Scaffold(
          appBar: AppBar(
            title: Text('Results - ${_currentJob.type.label}'),
            actions: [
              if (showRespond)
                IconButton(
                  tooltip: 'Respond to result',
                  onPressed: canRespond && widget.onRespondToResult != null
                      ? () {
                          widget.onRespondToResult!(_currentJob);
                          Navigator.of(context).pop();
                        }
                      : null,
                  icon: const Icon(Icons.reply),
                ),
              if (_allJobs.length > 1) ...[
                IconButton(
                  tooltip: 'Previous result',
                  onPressed: _jobIndex > 0 ? () => _setJobIndex(_jobIndex - 1) : null,
                  icon: const Icon(Icons.skip_previous),
                ),
                Center(
                  child: Text(
                    '${_jobIndex + 1}/${_allJobs.length}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Next result',
                  onPressed: _jobIndex < _allJobs.length - 1 ? () => _setJobIndex(_jobIndex + 1) : null,
                  icon: const Icon(Icons.skip_next),
                ),
                const VerticalDivider(width: 1),
              ],
              if (_orderedKeys.isNotEmpty) ...[
                if (_orderedKeys.length > 1)
                  IconButton(
                    tooltip: 'Previous file',
                    onPressed: _selectedIndex > 0 ? () => _setIndex(_selectedIndex - 1) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                Center(
                  child: Text(
                    '${_selectedIndex + 1}/${_orderedKeys.length}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                if (_orderedKeys.length > 1)
                  IconButton(
                    tooltip: 'Next file',
                    onPressed:
                        _selectedIndex < _orderedKeys.length - 1 ? () => _setIndex(_selectedIndex + 1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                const SizedBox(width: 8),
                if (!_isImageMode && !_isAssetPromptMode)
                  IconButton(
                    tooltip: 'Copy current to clipboard',
                    onPressed: _orderedKeys.isEmpty ? null : _copyCurrent,
                    icon: const Icon(Icons.copy_all),
                  ),
                if (_isImageMode) ...[
                  IconButton(
                    tooltip: 'Remove background (auto)',
                    onPressed: _orderedKeys.isEmpty ? null : _removeBackgroundForSelected,
                    icon: const Icon(Icons.auto_fix_high),
                  ),
                  IconButton(
                    tooltip: 'Save As...',
                    onPressed: _orderedKeys.isEmpty ? null : _saveAsSelectedImage,
                    icon: const Icon(Icons.save_alt),
                  ),
                  IconButton(
                    tooltip: 'Finetune selected image (mask)',
                    onPressed: _canFinetuneSelected() ? _openMaskEditorForSelected : null,
                    icon: const Icon(Icons.brush_outlined),
                  ),
                ],
                const SizedBox(width: 8),
              ],
            ],
          ),
          body: _buildBody(isPlanJob),
        );
      },
    );
  }

  Widget _buildBody(bool isPlanJob) {
    final hasFilesOrImages = _orderedKeys.isNotEmpty || _isImageMode;
    final hasAssets = _assetNames.isNotEmpty;

    if (!hasFilesOrImages && !hasAssets && !_hasProposedTasks() && !isPlanJob) {
      return const Center(child: Text('No result files to display'));
    }

    final content = Row(
      children: [
        _buildLeftPane(context),
        const VerticalDivider(width: 1),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _buildViewer()),
              if (isPlanJob) _buildPlanWorkflowPanel(),
              if (_hasProposedTasks()) _buildProposedTasksPanel(),
            ],
          ),
        ),
      ],
    );

    return content;
  }

  Widget _buildRespondUnavailableBanner(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.error.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Respond to result is unavailable with the current provider. Switch to Gemini to continue this conversation.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }

  void _setJobIndex(int idx) {
    setState(() {
      _jobIndex = idx.clamp(0, _allJobs.length - 1);
      _currentJob = _allJobs[_jobIndex];
      _pathResolver = JobPathResolver(_currentJob.basePathSnapshot);
      _refreshFromJob(_currentJob);
    });
  }

  void _saveCurrentScrollOffset() {
    if (_isImageMode || _orderedKeys.isEmpty) return;
    // Only track offsets when using a single viewer controller (no per-file map)
    if (_fileControllers != null) return;
    final key = _orderedKeys[_selectedIndex];
    final ctrl = _viewerScrollController!;
    if (ctrl.hasClients) {
      _scrollOffsets[key] = ctrl.offset;
    }
  }

  void _restoreScrollOffsetFor(String key) {
    // Only needed when using a single controller
    if (_fileControllers != null) return;
    final ctrl = _viewerScrollController!;
    if (!ctrl.hasClients) return;
    final target = _scrollOffsets[key] ?? 0.0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!ctrl.hasClients) return;
      final max = ctrl.position.maxScrollExtent;
      final clamped = target.clamp(0.0, max);
      try {
        ctrl.jumpTo(clamped);
      } catch (_) {}
    });
  }

  void _setIndex(int idx) {
    setState(() {
      _selectedIndex = idx.clamp(0, _orderedKeys.length - 1);
      _isAssetPromptMode = false; // Switch back to file content mode
    });
    // Reset viewer scroll to top for newly selected file
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctrl = _activeViewerControllerForCurrent();
      if (ctrl.hasClients) {
        try {
          ctrl.jumpTo(0);
        } catch (_) {}
      }
    });
  }

  // NEW: Select asset prompt
  void _setAssetIndex(int idx) {
    setState(() {
      if (_assetNames.isEmpty) {
        _selectedAssetIndex = 0;
      } else {
        _selectedAssetIndex = idx.clamp(0, _assetNames.length - 1);
      }
      _isAssetPromptMode = true;
    });
    // Reset viewer scroll to top for prompt view
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctrl = _viewerScrollController;
      if (ctrl != null && ctrl.hasClients) {
        try {
          ctrl.jumpTo(0);
        } catch (_) {}
      }
    });
  }

  Future<void> _copyCurrent() async {
    if (_isImageMode) return;
    final name = _orderedKeys[_selectedIndex];
    final content = _files[name] ?? '';
    await Clipboard.setData(ClipboardData(text: content));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Copied "$name" to clipboard'), duration: const Duration(seconds: 1)),
      );
    }
  }

  bool _canFinetuneSelected() {
    if (!_isImageMode) return false;
    if (_savedFilePaths == null || _savedFilePaths!.isEmpty) return false;
    if (_selectedIndex < 0 || _selectedIndex >= _savedFilePaths!.length) return false;
    final p = _savedFilePaths![_selectedIndex];
    return p.isNotEmpty && File(p).existsSync();
  }

  Future<void> _openMaskEditorForSelected() async {
    if (!_canFinetuneSelected()) return;
    final p = _savedFilePaths![_selectedIndex];
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ImageMaskEditorPage(imageFilePath: p),
        fullscreenDialog: true,
      ),
    );
  }

  Future<void> _removeBackgroundForSelected() async {
    if (!_isImageMode || _orderedKeys.isNotEmpty == false) return;

    final bytes = _images[_selectedIndex];
    _showSnack('Removing background...');

    try {
      final newBytes = await compute(ImageProcessingHelper.removeSolidBackground, bytes);

      // Determine save path
      String savePath;
      if (_savedFilePaths != null && _savedFilePaths!.length > _selectedIndex) {
        final original = _savedFilePaths![_selectedIndex];
        final dir = File(original).parent.path;
        final name = File(original).uri.pathSegments.last;
        final base = name.lastIndexOf('.') != -1 ? name.substring(0, name.lastIndexOf('.')) : name;
        savePath = '$dir/${base}_transparent.png';
      } else {
        // fallback to assets/saved if not yet saved on disk
        final name = _orderedKeys[_selectedIndex];
        final base = name.lastIndexOf('.') != -1 ? name.substring(0, name.lastIndexOf('.')) : name;
        final safeBase = PersistantFileHelper.sanitizeFileName(base);
        final outDir = Directory('${_currentJob.basePathSnapshot}/assets/saved');
        await outDir.create(recursive: true);
        savePath = '${outDir.path}/${safeBase}_transparent.png';
      }

      final f = File(savePath);
      await f.writeAsBytes(newBytes);
      _showSnack('Saved background-removed image to ${f.path}');
    } catch (e) {
      _showSnack('Failed to remove background: $e');
    }
  }

  Future<void> _saveAsSelectedImage() async {
    // Should only operate in image mode when we actually have images
    if (!_isImageMode || _orderedKeys.isEmpty) return;
    await _saveAsSelectedImageInternal();
  }

  Future<void> _saveAsSelectedImageInternal() async {
    if (!_isImageMode || _orderedKeys.isEmpty) return;

    final suggested = _orderedKeys[_selectedIndex].replaceAll(RegExp(r'\.[^.]*'), '').trim();
    final name = await _promptForFileName(initial: suggested.isEmpty ? 'image' : suggested);
    if (name == null) return;

    final safeBase = PersistantFileHelper.sanitizeFileName(name);
    if (safeBase.trim().isEmpty) {
      _showSnack('Invalid name.');
      return;
    }

    final ext = _currentImageExtension();
    final outDir = Directory('${_currentJob.basePathSnapshot}/assets/saved');
    try {
      await outDir.create(recursive: true);
      final outPath = '${outDir.path}/$safeBase$ext';
      final f = File(outPath);
      if (await f.exists()) {
        _showSnack('File already exists: $outPath');
        return;
      }
      final bytes = _images[_selectedIndex];
      await f.writeAsBytes(bytes);
      _showSnack('Saved as ${f.path}');
    } catch (e) {
      _showSnack('Failed to save: $e');
    }
  }

  Future<String?> _promptForFileName({required String initial}) async {
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Save image as'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(
              labelText: 'File name (without extension)',
              border: OutlineInputBorder(),
            ),
            autofocus: true,
            onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(ctrl.text.trim()),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  String _currentImageExtension() {
    if (_savedFilePaths != null && _savedFilePaths!.length > _selectedIndex) {
      final p = _savedFilePaths![_selectedIndex];
      final idx = p.lastIndexOf('.');
      if (idx != -1) return p.substring(idx).toLowerCase();
    }
    final fn = _orderedKeys[_selectedIndex];
    final ext = _extensionOf(fn);
    return ext.isEmpty ? '.png' : ext;
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  bool _thumbVisibleForPlatform(BuildContext context) {
    if (kIsWeb) return true;
    final p = Theme.of(context).platform;
    return p == TargetPlatform.macOS || p == TargetPlatform.windows || p == TargetPlatform.linux;
  }

  Widget _buildViewer() {
    if (_isImageMode) {
      final fileName = _orderedKeys[_selectedIndex];
      final img = _images[_selectedIndex];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.6),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.image, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    fileName,
                    style: Theme.of(context).textTheme.titleSmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_savedFilePaths != null && _savedFilePaths!.length > _selectedIndex)
                  Text(
                    _savedFilePaths![_selectedIndex],
                    style: Theme.of(context).textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              color: Theme.of(context).colorScheme.surface,
              child: InteractiveViewer(
                minScale: 0.25,
                maxScale: 8,
                child: Center(
                  child: Container(
                    color: Colors.green,
                    child: Image.memory(
                      img,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    // NEW: Asset prompt viewer mode
    if (_isAssetPromptMode) {
      final hasAssets = _assetNames.isNotEmpty;
      final int safeIndex = hasAssets ? (_selectedAssetIndex.clamp(0, _assetNames.length - 1) as int) : 0;
      final name = hasAssets ? _assetNames[safeIndex] : '';
      String prompt = '';
      if (hasAssets) {
        if (safeIndex < _assetPrompts.length) {
          prompt = _assetPrompts[safeIndex];
        } else {
          prompt = '';
        }
      }

      final thumbVisibility = _thumbVisibleForPlatform(context);
      final viewCtrl = _viewerScrollController!;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.6),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.insert_photo_outlined, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    name,
                    style: Theme.of(context).textTheme.titleSmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Scrollbar(
              controller: viewCtrl,
              thumbVisibility: thumbVisibility,
              child: SingleChildScrollView(
                controller: viewCtrl,
                primary: false,
                padding: const EdgeInsets.all(16),
                child: SelectableText(
                  (prompt.trim().isEmpty) ? 'No prompt provided for this asset.' : prompt,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontFamily: 'monospace',
                        height: 1.35,
                      ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final fileName = _orderedKeys.isNotEmpty ? _orderedKeys[_selectedIndex] : '';
    final content = _files[fileName] ?? '';
    final ext = _extensionOf(fileName);
    final isMarkdown = ext == '.md' || ext == '.markdown' || ext == '.mdown';
    final isDart = ext == '.dart';
    final isImage = ext == '.png' || ext == '.jpg' || ext == '.jpeg';

    final thumbVisibility = _thumbVisibleForPlatform(context);
    final viewCtrl = _activeViewerControllerForCurrent();

    // Handle inline images in file list (e.g. from screenshot review result)
    if (isImage) {
      Uint8List? bytes;
      try {
        bytes = base64Decode(content);
      } catch (_) {
        // failed to decode
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.6),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.image, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    fileName,
                    style: Theme.of(context).textTheme.titleSmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              color: Theme.of(context).colorScheme.surface,
              child: bytes == null
                  ? const Center(child: Text('Invalid image data'))
                  : InteractiveViewer(
                      minScale: 0.25,
                      maxScale: 8,
                      child: Center(
                        child: Image.memory(
                          bytes,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_orderedKeys.isNotEmpty)
          Container(
            color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.6),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.insert_drive_file, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    fileName,
                    style: Theme.of(context).textTheme.titleSmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        if (_orderedKeys.isNotEmpty)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(50, 25, 50, 30),
              child: isMarkdown
                  ? Scrollbar(
                      controller: viewCtrl,
                      thumbVisibility: thumbVisibility,
                      child: SingleChildScrollView(
                        controller: viewCtrl,
                        primary: false,
                        child: MarkdownRender(markdown: content),
                      ),
                    )
                  : isDart
                      ? Scrollbar(
                          controller: viewCtrl,
                          thumbVisibility: thumbVisibility,
                          child: CodeTextView(
                            text: content,
                            controller: viewCtrl,
                            showScrollbar: false,
                          ),
                        )
                      : Scrollbar(
                          controller: viewCtrl,
                          thumbVisibility: thumbVisibility,
                          child: SingleChildScrollView(
                            controller: viewCtrl,
                            primary: false,
                            padding: const EdgeInsets.all(16),
                            child: SelectableText(
                              content,
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontFamily: 'monospace',
                                    height: 1.35,
                                  ),
                            ),
                          ),
                        ),
            ),
          )
        else
          const SizedBox.shrink(),
      ],
    );
  }

  bool _hasProposedTasks() {
    return _planTasks.isNotEmpty || _evaluationTasks.isNotEmpty;
  }

  Widget _buildPlanWorkflowPanel() {
    final cs = Theme.of(context).colorScheme;
    final hasTasks = _planTasks.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.25),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.rule_folder_outlined),
              const SizedBox(width: 8),
              Text('Plan workflow', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              if (_autoLoopRunning)
                Text(
                  'Auto-loop running',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.primary),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: _autoLoopRunning || !hasTasks ? null : _onApplyAllTasks,
                icon: const Icon(Icons.add_task),
                label: Text('Apply tasks (${_planTasks.length})'),
              ),
              ElevatedButton.icon(
                onPressed: _autoLoopRunning ? null : _onRunUpdateFromTodos,
                icon: const Icon(Icons.playlist_add),
                label: const Text('Run Update from TODOs'),
              ),
              ElevatedButton.icon(
                onPressed: _autoLoopRunning ? null : _onRunReview,
                icon: const Icon(Icons.rate_review_outlined),
                label: const Text('Run Review'),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 56,
                    child: TextField(
                      controller: _iterCtrl,
                      enabled: !_autoLoopRunning,
                      decoration: const InputDecoration(
                        labelText: 'Iter',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _autoLoopRunning ? null : _onRunAutoLoop,
                    icon: const Icon(Icons.loop),
                    label: const Text('Auto-loop'),
                  ),
                ],
              ),
            ],
          ),
          if (_autoLoopStatus != null) ...[
            const SizedBox(height: 8),
            Text(_autoLoopStatus!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }

  Future<void> _onApplyAllTasks() async {
    if (_planTasks.isEmpty) return;

    final root = _currentJob.basePathSnapshot;
    final guarded = PlanHostScopeGuard.filterPlanTasks(
      tasks: _planTasks,
      fileNames: _planFileNames,
      projectRoot: root,
    );

    final prompt = 'Apply ${_planTasks.length} tasks as //TODO comments to the project.';

    if (guarded.hasBlocked) {
      print(
          '[PlanGuard][manual-bulk] skipped ${guarded.blocked.length} task(s) targeting disallowed host-scope paths.');
      for (final b in guarded.blocked) {
        final raw = b.rawFileName.trim().isEmpty ? '(missing file label)' : b.rawFileName;
        print('  - #${b.index + 1}: $raw -> ${b.normalizedRelativePath} | ${b.reason}');
      }
    }

    GlobalJobStarter.instance.startSubJob(
      type: JobType.taskApply,
      prompt: prompt,
      generator: (_) async {
        final report = await TaskApplicator.apply(
          tasks: guarded.allowedTasks,
          fileNames: guarded.allowedFileNames,
          rootPath: root,
        );

        final md = StringBuffer()..writeln(report.toMarkdown());
        if (guarded.hasBlocked) {
          md
            ..writeln()
            ..writeln(guarded.blockedAsMarkdown(
              heading: 'Host-scope guard (manual apply from plan results)',
            ));
        }

        return SimpleTextResult(
          fileName: 'applied_tasks_plan.md',
          content: md.toString(),
          commitMessage: prompt,
        );
      },
      titleSuffix: 'apply manual',
      parentId: _currentJob.id,
      groupId: _currentJob.id,
      iteration: null,
    );

    if (!guarded.hasAllowed) {
      _showSnack('No eligible plan tasks to apply. ${guarded.blocked.length} task(s) skipped by host guard.');
      return;
    }

    if (guarded.hasBlocked) {
      _showSnack('Started apply tasks job (${guarded.blocked.length} task(s) skipped by host guard).');
      return;
    }

    _showSnack('Started apply tasks job');
  }

  Future<void> _onRunUpdateFromTodos() async {
    final root = _currentJob.basePathSnapshot;
    final ds = AiSourceFactory.preferred();

    ProjectSnapshotContext? structuredContext;
    String legacySnapshot = '';

    try {
      final candidate = await ProjectSnapshotBuilder.buildProjectSnapshotContext(rootPath: root);
      if (candidate.hasSnapshotContent) {
        structuredContext = candidate;
      }
    } catch (_) {
      structuredContext = null;
    }

    if (structuredContext == null) {
      try {
        legacySnapshot = await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: root);
      } catch (_) {
        legacySnapshot = '';
      }
    }

    final fallbackPrompt = legacySnapshot.trim().isNotEmpty
        ? legacySnapshot
        : 'Continue implementation for pending TODO tasks.';
    final jobPrompt = structuredContext != null
        ? 'Continue implementation for pending TODO tasks using attached project context.'
        : fallbackPrompt;

    GlobalJobStarter.instance.startSubJob(
      type: JobType.update,
      prompt: jobPrompt,
      generator: (_) {
        if (structuredContext != null) {
          return ds.continueCode(
            'Continue implementation for pending TODO tasks using attached project context.',
            projectSnapshotContext: structuredContext,
          );
        }
        return ds.continueCode(fallbackPrompt);
      },
      titleSuffix: 'update manual',
      parentId: _currentJob.id,
      groupId: _currentJob.id,
      iteration: null,
    );

    _showSnack(structuredContext != null
        ? 'Started update job with structured context'
        : 'Started update job with legacy snapshot fallback');
  }

  Future<void> _onRunReview() async {
    final root = _currentJob.basePathSnapshot;
    final criteria = _planAcceptanceCriteria.join('\n');
    if (criteria.trim().isEmpty) {
      _showSnack('No acceptance criteria found in the plan.');
      return;
    }

    final ds = AiSourceFactory.preferred();
    ProjectSnapshotContext? structuredContext;
    String legacySnapshot = '';

    try {
      final candidate = await ProjectSnapshotBuilder.buildProjectSnapshotContext(rootPath: root);
      if (candidate.hasSnapshotContent) {
        structuredContext = candidate;
      }
    } catch (_) {
      structuredContext = null;
    }

    if (structuredContext == null) {
      try {
        legacySnapshot = await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: root);
      } catch (_) {
        legacySnapshot = '';
      }
    }

    final fallbackInput = legacySnapshot.trim().isNotEmpty
        ? legacySnapshot
        : 'Review current project against acceptance criteria.';

    GlobalJobStarter.instance.startSubJob(
      type: JobType.review,
      prompt: 'Review project vs acceptance criteria',
      generator: (_) {
        if (structuredContext != null) {
          return ds.reviewImplementation(
            input: 'Review attached project context against acceptance criteria.',
            acceptanceCriteria: criteria,
            projectSnapshotContext: structuredContext,
          );
        }
        return ds.reviewImplementation(
          input: fallbackInput,
          acceptanceCriteria: criteria,
        );
      },
      titleSuffix: 'review manual',
      parentId: _currentJob.id,
      groupId: _currentJob.id,
      iteration: null,
    );

    _showSnack(structuredContext != null
        ? 'Started review job with structured context'
        : 'Started review job with legacy snapshot fallback');
  }

  Future<void> _onRunAutoLoop() async {
    int maxIters = 3;
    final raw = _iterCtrl.text.trim();
    final parsed = int.tryParse(raw);
    if (parsed != null && parsed > 0) maxIters = parsed.clamp(1, 10);

    setState(() {
      _autoLoopRunning = true;
      _autoLoopStatus = 'Auto-loop running (max $maxIters iterations)';
    });

    final sw = Stopwatch()..start();
    try {
      await GlobalJobStarter.instance.runPlanWorkflowAuto(_currentJob, maxIterations: maxIters);
      sw.stop();
      if (!mounted) return;
      setState(() {
        _autoLoopStatus = 'Auto-loop finished in ${(sw.elapsed.inSeconds)}s';
        _autoLoopRunning = false;
      });
    } catch (e) {
      sw.stop();
      if (!mounted) return;
      setState(() {
        _autoLoopStatus = 'Auto-loop failed: $e';
        _autoLoopRunning = false;
      });
    }
  }

  Widget _buildProposedTasksPanel() {
    final List<_TaskItem> items = [];

    for (int i = 0; i < _planTasks.length; i++) {
      final fileLabel = (i < _planFileNames.length) ? _planFileNames[i] : '';
      items.add(
        _TaskItem(index: i, fileLabel: fileLabel, task: _planTasks[i], source: _TaskSource.plan),
      );
    }

    for (int i = 0; i < _evaluationTasks.length; i++) {
      final raw = _evaluationTasks[i];
      String fileLabel = 'Unspecified';
      String taskText = raw;
      final idx = raw.indexOf(':');
      if (idx > 0) {
        fileLabel = raw.substring(0, idx).trim();
        taskText = raw.substring(idx + 1).trim();
      }
      items.add(
        _TaskItem(index: i, fileLabel: fileLabel, task: taskText, source: _TaskSource.eval),
      );
    }

    final addedSet = _addedByJobId[_currentJob.id] ?? <int>{};

    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.25),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.task_alt),
              const SizedBox(width: 8),
              Text('Proposed tasks', style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 240,
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final it = items[i];
                final isAdded = addedSet.contains(_encodeTaskKey(it));
                return ListTile(
                  minLeadingWidth: 72,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  leading: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Copy task',
                        icon: const Icon(Icons.copy),
                        onPressed: () => _copyTaskToClipboard(it.task),
                      ),
                      IconButton(
                        tooltip: 'Add TODO to file',
                        icon: const Icon(Icons.add_task),
                        onPressed: isAdded ? null : () => _handleAddTask(it),
                      ),
                    ],
                  ),
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        it.fileLabel.isEmpty ? 'No file specified' : it.fileLabel,
                        style: Theme.of(context).textTheme.labelLarge,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        it.task,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                  trailing:
                      isAdded ? Icon(Icons.check_circle, color: Theme.of(context).colorScheme.primary) : null,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _copyTaskToClipboard(String task) async {
    final clean = _sanitizeTask(task);
    await Clipboard.setData(ClipboardData(text: clean));
    _showSnack('Task copied');
  }

  int _encodeTaskKey(_TaskItem item) {
    return item.source == _TaskSource.plan ? (1000000 + item.index) : (-(1000000 + item.index));
  }

  Future<void> _handleAddTask(_TaskItem item) async {
    if (item.source == _TaskSource.plan) {
      final initialDecision = PlanHostScopeGuard.inspectTargetPath(
        item.fileLabel,
        projectRoot: _currentJob.basePathSnapshot,
      );
      if (initialDecision.isBlocked) {
        _showPlanGuardBlockedMessage(
          decision: initialDecision,
          rawTarget: item.fileLabel,
        );
        return;
      }
    }

    String? resolvedPath = await _pathResolver.locateFilePathSmart(item.fileLabel);

    if (resolvedPath == null) {
      final String fallbackFilePath = await ProjectConfigProvider.fallbackNewFilePath();
      final logicalDefault = item.fileLabel.isEmpty ? fallbackFilePath : item.fileLabel;
      final suggestedRel = PersistantFileHelper.resolveProjectPath(
        logicalDefault,
        projectRoot: _currentJob.basePathSnapshot,
      );
      final res = await _showFileNotFoundDialog(suggestedRel);
      if (res == null) return;

      if (res.action == _NotFoundAction.createNew) {
        final projectRel = PersistantFileHelper.resolveProjectPath(
          res.editedRelativePath,
          projectRoot: _currentJob.basePathSnapshot,
        );

        if (item.source == _TaskSource.plan) {
          final createDecision = PlanHostScopeGuard.inspectTargetPath(
            projectRel,
            projectRoot: _currentJob.basePathSnapshot,
          );
          if (createDecision.isBlocked) {
            _showPlanGuardBlockedMessage(
              decision: createDecision,
              rawTarget: projectRel,
            );
            return;
          }
        }

        final abs = _pathResolver.absPath(projectRel);
        try {
          await File(abs).parent.create(recursive: true);
          await File(abs).writeAsString('');
          resolvedPath = abs;
        } catch (e) {
          _showSnack('Failed to create file: $e');
          return;
        }
      } else if (res.action == _NotFoundAction.pickExisting) {
        final picked = await EditorFilePickerModalPage.show(
          context,
          selectedProjectRoot: currentGlobalEditorRootPath,
        );
        if (picked == null || picked.isEmpty) return;
        resolvedPath = picked.first;
      } else {
        return;
      }
    }

    if (item.source == _TaskSource.plan) {
      final finalDecision = PlanHostScopeGuard.inspectTargetPath(
        resolvedPath!,
        projectRoot: _currentJob.basePathSnapshot,
      );
      if (finalDecision.isBlocked) {
        _showPlanGuardBlockedMessage(
          decision: finalDecision,
          rawTarget: resolvedPath,
        );
        return;
      }
    }

    try {
      await _appendTodoToFile(resolvedPath!, item.task);
      final key = _encodeTaskKey(item);
      setState(() {
        _addedByJobId.putIfAbsent(_currentJob.id, () => <int>{}).add(key);
      });
      _showSnack('Task added to ${_relPath(resolvedPath!)}');
    } catch (e) {
      _showSnack('Failed to add task: $e');
    }
  }

  void _showPlanGuardBlockedMessage({
    required PlanTaskPathDecision decision,
    required String rawTarget,
  }) {
    final raw = rawTarget.trim().isEmpty ? '(missing file label)' : rawTarget.trim();
    final msg = 'Skipped plan task: "$raw" -> "${decision.normalizedRelativePath}" is blocked by host guard.';
    print('[PlanGuard][manual-single] $msg Reason: ${decision.reason}');
    _showSnack(msg);
  }

  Future<void> _appendTodoToFile(String absolutePath, String task) async {
    final f = File(absolutePath);
    final String existing = await f.exists() ? await f.readAsString() : '';
    final sanitized = _sanitizeTask(task);
    final line = '//TODO $sanitized\n';
    final String updated = existing.endsWith('\n') ? existing + line : existing + '\n' + line;
    await f.writeAsString(updated);
  }

  String _sanitizeTask(String task) {
    return task.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  String _relPath(String absolute) {
    final root = currentGlobalEditorRootPath.replaceAll('\\', '/');
    final a = absolute.replaceAll('\\', '/');
    if (a.startsWith(root)) return a.substring(root.length + 1);
    return absolute;
  }

  Future<_NotFoundResult?> _showFileNotFoundDialog(String suggestedRelative) async {
    final ctrl = TextEditingController(text: suggestedRelative);
    return showDialog<_NotFoundResult>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('File could not be found'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Do you want to create a new empty file to add the task to? '
                'You can edit the suggested path below. The path will be normalized '
                'according to the current project (Flutter/web).',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                decoration: const InputDecoration(
                  labelText: 'Relative path incl. file name and extension',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(
                _NotFoundResult(
                  action: _NotFoundAction.pickExisting,
                  editedRelativePath: ctrl.text.trim(),
                ),
              ),
              child: const Text('Pick file'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(
                _NotFoundResult(
                  action: _NotFoundAction.createNew,
                  editedRelativePath: ctrl.text.trim(),
                ),
              ),
              child: const Text('Create new file'),
            ),
          ],
        );
      },
    );
  }

  String _extensionOf(String name) {
    final idx = name.lastIndexOf('.');
    if (idx == -1) return '';
    return name.substring(idx).toLowerCase();
  }

  // LEFT PANE
  Widget _buildLeftPane(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceVariant;

    // Gate: For non-CodeUpdateResult jobs, render files list only.
    if (!_isCodeUpdateResult) {
      return Container(
        width: 260,
        color: color.withOpacity(0.35),
        child: _SideFileList(
          title: _isImageMode ? 'Images' : 'Files',
          fileNames: _orderedKeys,
          selectedIndex: _selectedIndex,
          onSelected: _setIndex,
          controller: _leftListController!,
        ),
      );
    }

    if (_assetNames.isEmpty) {
      // Files list + small Assets(0) footer
      return Container(
        width: 260,
        color: color.withOpacity(0.35),
        child: Column(
          // crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _SideFileList(
                title: _isImageMode ? 'Images' : 'Files',
                fileNames: _orderedKeys,
                selectedIndex: _selectedIndex,
                onSelected: _setIndex,
                controller: _leftListController!,
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Text('Assets (0)', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(width: 8),
                  // const Expanded(child: Text('no images required', overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Files + Assets as 50/50
    return Container(
      width: 260,
      color: color.withOpacity(0.35),
      child: Column(
        children: [
          // Files section
          Expanded(
            child: _SideFileList(
              title: _isImageMode ? 'Images' : 'Files',
              fileNames: _orderedKeys,
              selectedIndex: _selectedIndex,
              onSelected: _setIndex,
              controller: _leftListController!,
            ),
          ),
          const Divider(height: 1),
          // Assets section
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  alignment: Alignment.centerLeft,
                  child:
                      Text('Assets (${_assetNames.length})', style: Theme.of(context).textTheme.titleSmall),
                ),
                const Divider(height: 1),
                Expanded(
                  child: Scrollbar(
                    controller: _assetsListController,
                    thumbVisibility: _thumbVisibleForPlatform(context),
                    child: ListView.builder(
                      controller: _assetsListController,
                      itemCount: _assetNames.length,
                      itemBuilder: (context, i) {
                        final name = _assetNames[i];
                        final selected = i == _selectedAssetIndex && _isAssetPromptMode;
                        return Material(
                          color: selected
                              ? Theme.of(context).colorScheme.primary.withOpacity(0.12)
                              : Colors.transparent,
                          child: ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            title: Text(
                              name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                              ),
                            ),
                            onTap: () => _setAssetIndex(i),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SideFileList extends StatelessWidget {
  const _SideFileList({
    required this.title,
    required this.fileNames,
    required this.selectedIndex,
    required this.onSelected,
    required this.controller,
  });

  final String title;
  final List<String> fileNames;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceVariant;

    return Container(
      width: 260,
      color: color.withOpacity(0.35),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            alignment: Alignment.centerLeft,
            child: Text('$title (${fileNames.length})', style: Theme.of(context).textTheme.titleSmall),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              controller: controller,
              itemCount: fileNames.length,
              itemBuilder: (context, i) {
                final name = fileNames[i];
                final selected = i == selectedIndex;
                return Material(
                  color:
                      selected ? Theme.of(context).colorScheme.primary.withOpacity(0.12) : Colors.transparent,
                  child: ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    title: Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    onTap: () => onSelected(i),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

enum _TaskSource { plan, eval }

class _TaskItem {
  final int index;
  final String fileLabel;
  final String task;
  final _TaskSource source;

  _TaskItem({
    required this.index,
    required this.fileLabel,
    required this.task,
    required this.source,
  });
}

class _NotFoundResult {
  final _NotFoundAction action;
  final String editedRelativePath;
  _NotFoundResult({required this.action, required this.editedRelativePath});
}

enum _NotFoundAction { createNew, pickExisting }

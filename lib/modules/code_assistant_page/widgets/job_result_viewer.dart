import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_source_factory.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/global_job_starter.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_path_resolver.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/code_text_view.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/markdown_util.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/plan_host_scope_guard.dart';
import 'package:ai_project_shaper/modules/editor_browser/presentation/pages/editor_file_picker_modal_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  ScrollController? _viewerScrollController;
  bool _disposeViewerCtrl = false;

  Map<String, ScrollController>? get _fileControllers => widget.fileViewerControllers;

  ScrollController? _leftListController;
  bool _disposeLeftCtrl = false;

  late final ScrollController _assetsListController;

  final Map<String, double> _scrollOffsets = <String, double>{};

  bool _isImageMode = false;
  List<Uint8List> _images = const [];
  List<String>? _savedFilePaths;

  List<String> _planTasks = const [];
  List<String> _planFileNames = const [];
  List<String> _planAcceptanceCriteria = const [];
  List<String> _evaluationTasks = const [];

  final Map<String, Set<int>> _addedByJobId = {};

  final TextEditingController _iterCtrl = TextEditingController(text: '10');
  bool _autoLoopRunning = false;
  bool _viewerAutoWarn = false;
  String? _autoLoopStatus;

  List<String> _assetNames = const [];
  List<String> _assetPrompts = const [];
  int _selectedAssetIndex = 0;
  bool _isAssetPromptMode = false;

  bool _isCodeUpdateResult = false;

  @override
  void initState() {
    super.initState();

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
    _viewerAutoWarn = GlobalJobStarter.instance.getGroupAutoWarn(_currentGroupKey);
    _refreshPathResolverForCurrentJob();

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

  /// WP3: all viewer path math anchors at the snapshot's effective root.
  String _effectiveRootForJob(GenerationJob job) {
    return _snapshotForJob(job)?.effectiveRootPath ?? job.basePathSnapshot;
  }

  List<String>? _scopeFolderPathsForJob(GenerationJob job) {
    final snapshot = _snapshotForJob(job);
    if (snapshot == null || snapshot.folderPolicies.isEmpty) return null;
    // WP3: manual task application targets WRITE scopes only.
    return snapshot.activeWriteFolderAbsPaths;
  }

  void _refreshPathResolverForCurrentJob() {
    _pathResolver = JobPathResolver(
      _effectiveRootForJob(_currentJob),
      scopeFolderPaths: _scopeFolderPathsForJob(_currentJob),
    );
  }

  String _absProjectRelative(String projectRelativePath) {
    final root = _effectiveRootForJob(_currentJob).replaceAll('\\', '/').trim();
    var rel = projectRelativePath.replaceAll('\\', '/').trim();

    while (rel.startsWith('/')) {
      rel = rel.substring(1);
    }

    if (rel.isEmpty) {
      throw StateError('Refusing to create file for empty relative path.');
    }

    return '$root/$rel';
  }

  String _groupKeyForJob(GenerationJob job) {
    final key = (job.groupId ?? job.id).trim();
    return key.isEmpty ? job.id : key;
  }

  String get _currentGroupKey => _groupKeyForJob(_currentJob);

  ProjectConfigSnapshot? _snapshotForJob(GenerationJob job) {
    final groupKey = _groupKeyForJob(job);
    return job.configSnapshot ?? GlobalJobStarter.instance.getGroupSnapshot(groupKey);
  }

  String? _primaryScope(List<String>? scopes) {
    if (scopes == null || scopes.isEmpty) return null;
    return scopes.first;
  }

  String _fallbackNewFilePathFromSnapshot(
    ProjectConfigSnapshot? snapshot,
    List<String>? scopeFolderPaths,
  ) {
    if (snapshot == null || snapshot.folderPolicies.isEmpty) {
      return 'new_file.dart';
    }

    ProjectConfigFolderPolicy? policy;

    final primary = _primaryScope(scopeFolderPaths);
    if ((primary ?? '').trim().isNotEmpty) {
      policy = snapshot.matchingFolderPolicyForAbsolutePath(primary!);
    }

    policy ??= snapshot.folderPolicies.first;

    final allowed = policy.effectiveAllowedFileExtensions.toList()..sort();
    final ext = allowed.isNotEmpty ? allowed.first : '.txt';

    final folder = policy.folderRelPath.trim();
    if (folder.isEmpty) return 'new_file$ext';

    return '$folder/new_file$ext';
  }

  GenerationJob? _rootPlanJobForCurrent() {
    if (_currentJob.type == JobType.plan && _currentJob.result is CodePlanResult) {
      return _currentJob;
    }

    final groupId = (_currentJob.groupId ?? '').trim();
    if (groupId.isEmpty) return null;

    for (final job in _allJobs) {
      if (job.id == groupId && job.type == JobType.plan && job.result is CodePlanResult) {
        return job;
      }
    }

    return null;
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
        _planAcceptanceCriteria = List<String>.from(res.acceptanceCriteria);
      } else if (res is CodeEvaluationResult) {
        _evaluationTasks = List<String>.from(res.tasks);
      }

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
        final isPlanJob = _currentJob.type == JobType.plan && _currentJob.result is CodePlanResult;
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
                if (_isImageMode)
                  IconButton(
                    tooltip: 'Save As...',
                    onPressed: _orderedKeys.isEmpty ? null : _saveAsSelectedImage,
                    icon: const Icon(Icons.save_alt),
                  ),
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

    return Row(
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
  }

  void _setJobIndex(int idx) {
    setState(() {
      _jobIndex = idx.clamp(0, _allJobs.length - 1);
      _currentJob = _allJobs[_jobIndex];
      _viewerAutoWarn = GlobalJobStarter.instance.getGroupAutoWarn(_currentGroupKey);
      _refreshPathResolverForCurrentJob();
      _refreshFromJob(_currentJob);
    });
  }

  void _setIndex(int idx) {
    setState(() {
      _selectedIndex = idx.clamp(0, _orderedKeys.length - 1);
      _isAssetPromptMode = false;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctrl = _activeViewerControllerForCurrent();
      if (ctrl.hasClients) {
        try {
          ctrl.jumpTo(0);
        } catch (_) {}
      }
    });
  }

  void _setAssetIndex(int idx) {
    setState(() {
      if (_assetNames.isEmpty) {
        _selectedAssetIndex = 0;
      } else {
        _selectedAssetIndex = idx.clamp(0, _assetNames.length - 1);
      }

      _isAssetPromptMode = true;
    });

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
        SnackBar(
          content: Text('Copied "$name" to clipboard'),
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  Future<void> _saveAsSelectedImage() async {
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
                  Expanded(
                    child: Text(
                      _savedFilePaths![_selectedIndex],
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                    ),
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
                  child: Image.memory(
                    img,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (_isAssetPromptMode) {
      final hasAssets = _assetNames.isNotEmpty;
      final int safeIndex = hasAssets ? _selectedAssetIndex.clamp(0, _assetNames.length - 1) : 0;
      final name = hasAssets ? _assetNames[safeIndex] : '';

      String prompt = '';
      if (hasAssets) {
        if (safeIndex < _assetPrompts.length) {
          prompt = _assetPrompts[safeIndex];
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
                  prompt.trim().isEmpty ? 'No prompt provided for this asset.' : prompt,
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

    if (isImage) {
      Uint8List? bytes;
      try {
        bytes = base64Decode(content);
      } catch (_) {}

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
                onPressed: () {
                  print('DEPRECATED');
                },
                icon: const Icon(Icons.playlist_add),
                label: const Text('Run Update from TODOs'),
              ),
              ElevatedButton.icon(
                onPressed: () {
                  print('DEPRECATED');
                },
                icon: const Icon(Icons.rate_review_outlined),
                label: const Text('Run Review'),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    value: _viewerAutoWarn,
                    onChanged: _autoLoopRunning
                        ? null
                        : (v) {
                            setState(() {
                              _viewerAutoWarn = v ?? false;
                            });

                            final rootPlanJob = _rootPlanJobForCurrent();
                            if (rootPlanJob != null) {
                              GlobalJobStarter.instance.registerGroupAutoWarn(
                                _groupKeyForJob(rootPlanJob),
                                enabled: _viewerAutoWarn,
                                onAutoWarnRequest: _onResultViewerAutoWarnRequest,
                              );
                            }
                          },
                  ),
                  const Text('auto-warn'),
                  const SizedBox(width: 8),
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

    final root = _effectiveRootForJob(_currentJob);
    final snapshot = _snapshotForJob(_currentJob);

    if (snapshot == null || snapshot.folderPolicies.isEmpty) {
      _showSnack(
        'Cannot apply plan tasks: no captured config snapshot is available for this job/group.',
      );
      return;
    }

    GlobalJobStarter.instance.registerGroupSnapshot(_currentGroupKey, snapshot);

    final scopeFolderPaths = snapshot.activeWriteFolderAbsPaths;

    final guarded = await PlanHostScopeGuard.filterPlanTasks(
      tasks: _planTasks,
      fileNames: _planFileNames,
      projectRoot: root,
      scopeFolderPaths: scopeFolderPaths,
      configSnapshot: snapshot,
    );

    final prompt = 'Apply ${_planTasks.length} tasks as //TODO comments to the project.';

    if (guarded.hasBlocked) {
      print(
        '[PlanScopeGuard][manual-bulk] skipped ${guarded.blocked.length} task(s) due to scoped write policy.',
      );

      for (final b in guarded.blocked) {
        final raw = b.rawFileName.trim().isEmpty ? '(missing file label)' : b.rawFileName;
        print('  - #${b.index + 1}: $raw -> ${b.normalizedRelativePath} | ${b.reason}');
      }
    }

    GlobalJobStarter.instance.startSubJob(
      type: JobType.taskApply,
      prompt: prompt,
      basePathSnapshot: root,
      generator: (_) async {
        final report = await TaskApplicator.apply(
          tasks: guarded.allowedTasks,
          fileNames: guarded.allowedFileNames,
          rootPath: root,
          scopeFolderPaths: scopeFolderPaths,
          configSnapshot: snapshot,
        );

        final md = StringBuffer()..writeln(report.toMarkdown());

        if (guarded.hasBlocked) {
          md
            ..writeln()
            ..writeln(
              guarded.blockedAsMarkdown(
                heading: 'Scoped write policy (manual apply from plan results)',
              ),
            );
        }

        return SimpleTextResult(
          fileName: 'applied_tasks_plan.md',
          content: md.toString(),
          commitMessage: prompt,
        );
      },
      titleSuffix: 'apply manual',
      parentId: _currentJob.id,
      groupId: _currentGroupKey,
      iteration: null,
      configSnapshot: snapshot,
    );

    if (!guarded.hasAllowed) {
      _showSnack(
        'No eligible plan tasks to apply. ${guarded.blocked.length} task(s) skipped by scoped write policy.',
      );
      return;
    }

    if (guarded.hasBlocked) {
      _showSnack(
        'Started apply tasks job (${guarded.blocked.length} task(s) skipped by scoped write policy).',
      );
      return;
    }

    _showSnack('Started apply tasks job');
  }

  Future<void> _onRunAutoLoop() async {
    int maxIters = 3;
    final raw = _iterCtrl.text.trim();
    final parsed = int.tryParse(raw);
    if (parsed != null && parsed > 0) maxIters = parsed.clamp(1, 10);

    final rootPlanJob = _rootPlanJobForCurrent();
    if (rootPlanJob == null) {
      _showSnack('Cannot start auto-loop: root plan job was not found for this result.');
      return;
    }

    final snapshot = _snapshotForJob(rootPlanJob);
    if (snapshot == null || snapshot.folderPolicies.isEmpty) {
      _showSnack(
        'Cannot start auto-loop: no captured config snapshot is available for this plan job.',
      );
      return;
    }

    final groupKey = _groupKeyForJob(rootPlanJob);

    GlobalJobStarter.instance.registerGroupSnapshot(groupKey, snapshot);

    final effectiveAutoWarn = _viewerAutoWarn || GlobalJobStarter.instance.getGroupAutoWarn(groupKey);

    GlobalJobStarter.instance.registerGroupAutoWarn(
      groupKey,
      enabled: effectiveAutoWarn,
      onAutoWarnRequest: _onResultViewerAutoWarnRequest,
    );

    setState(() {
      _viewerAutoWarn = effectiveAutoWarn;
      _autoLoopRunning = true;
      _autoLoopStatus = 'Auto-loop running (max $maxIters iterations)';
    });

    final sw = Stopwatch()..start();

    try {
      await GlobalJobStarter.instance.runPlanWorkflowAuto(
        rootPlanJob,
        maxIterations: maxIters,
        configSnapshot: snapshot,
        autoWarn: effectiveAutoWarn,
        onAutoWarnRequest: _onResultViewerAutoWarnRequest,
      );

      sw.stop();

      if (!mounted) return;

      setState(() {
        _autoLoopStatus = 'Auto-loop finished in ${sw.elapsed.inSeconds}s';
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

  Future<bool> _onResultViewerAutoWarnRequest(String debugInfo) async {
    if (!mounted) return false;

    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Auto Warn Debug Info'),
            content: SizedBox(
              width: 700,
              child: SingleChildScrollView(
                child: SelectableText(debugInfo),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Continue'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Widget _buildProposedTasksPanel() {
    final List<_TaskItem> items = [];

    for (int i = 0; i < _planTasks.length; i++) {
      final fileLabel = (i < _planFileNames.length) ? _planFileNames[i] : '';
      items.add(
        _TaskItem(
          index: i,
          fileLabel: fileLabel,
          task: _planTasks[i],
          source: _TaskSource.plan,
        ),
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
        _TaskItem(
          index: i,
          fileLabel: fileLabel,
          task: taskText,
          source: _TaskSource.eval,
        ),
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
                  trailing: isAdded
                      ? Icon(
                          Icons.check_circle,
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : null,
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
    final snapshot = _snapshotForJob(_currentJob);
    final scopeFolderPaths = snapshot?.activeFolderAbsPaths;

    if (item.source == _TaskSource.plan && (snapshot == null || snapshot.folderPolicies.isEmpty)) {
      _showSnack(
        'Cannot add plan task: no captured config snapshot is available for this job/group.',
      );
      return;
    }

    PlanTaskPathDecision? initialPlanDecision;

    if (item.source == _TaskSource.plan) {
      final initialDecision = await PlanHostScopeGuard.inspectTargetPath(
        item.fileLabel,
        projectRoot: _effectiveRootForJob(_currentJob),
        scopeFolderPaths: scopeFolderPaths,
        configSnapshot: snapshot,
      );

      if (initialDecision.isBlocked) {
        _showPlanGuardBlockedMessage(
          decision: initialDecision,
          rawTarget: item.fileLabel,
        );
        return;
      }

      initialPlanDecision = initialDecision;
    }

    String? resolvedPath = await _pathResolver.locateFilePathSmart(item.fileLabel);

    if (resolvedPath == null) {
      final String suggestedRel;

      if (item.source == _TaskSource.plan &&
          initialPlanDecision != null &&
          !initialPlanDecision.isBlocked &&
          initialPlanDecision.normalizedRelativePath.trim().isNotEmpty) {
        suggestedRel = initialPlanDecision.normalizedRelativePath;
      } else {
        final fallbackFilePath = _fallbackNewFilePathFromSnapshot(
          snapshot,
          scopeFolderPaths,
        );

        final logicalDefault = item.fileLabel.isEmpty ? fallbackFilePath : item.fileLabel;

        suggestedRel = PersistantFileHelper.resolveProjectPath(
          logicalDefault,
          projectRoot: _effectiveRootForJob(_currentJob),
          scopeFolderPaths: scopeFolderPaths,
        );
      }

      final res = await _showFileNotFoundDialog(suggestedRel);
      if (res == null) return;

      if (res.action == _NotFoundAction.createNew) {
        String projectRel;

        if (item.source == _TaskSource.plan) {
          final rawEdited = res.editedRelativePath.trim();

          final createDecision = await PlanHostScopeGuard.inspectTargetPath(
            rawEdited,
            projectRoot: _effectiveRootForJob(_currentJob),
            scopeFolderPaths: scopeFolderPaths,
            configSnapshot: snapshot,
          );

          if (createDecision.isBlocked) {
            _showPlanGuardBlockedMessage(
              decision: createDecision,
              rawTarget: rawEdited,
            );
            return;
          }

          projectRel = createDecision.normalizedRelativePath;
        } else {
          projectRel = PersistantFileHelper.resolveProjectPath(
            res.editedRelativePath,
            projectRoot: _effectiveRootForJob(_currentJob),
            scopeFolderPaths: scopeFolderPaths,
          );
        }

        final abs = item.source == _TaskSource.plan
            ? _absProjectRelative(projectRel)
            : _pathResolver.absPath(projectRel);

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
          selectedProjectRoot: _effectiveRootForJob(_currentJob),
        );

        if (picked == null || picked.isEmpty) return;
        resolvedPath = picked.first;
      } else {
        return;
      }
    }

    if (item.source == _TaskSource.plan) {
      final finalDecision = await PlanHostScopeGuard.inspectTargetPath(
        resolvedPath,
        projectRoot: _effectiveRootForJob(_currentJob),
        scopeFolderPaths: scopeFolderPaths,
        configSnapshot: snapshot,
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
      await _appendTodoToFile(resolvedPath, item.task);

      final key = _encodeTaskKey(item);

      setState(() {
        _addedByJobId.putIfAbsent(_currentJob.id, () => <int>{}).add(key);
      });

      _showSnack('Task added to ${_relPath(resolvedPath)}');
    } catch (e) {
      _showSnack('Failed to add task: $e');
    }
  }

  void _showPlanGuardBlockedMessage({
    required PlanTaskPathDecision decision,
    required String rawTarget,
  }) {
    final raw = rawTarget.trim().isEmpty ? '(missing file label)' : rawTarget.trim();
    final msg =
        'Skipped plan task: "$raw" -> "${decision.normalizedRelativePath}" is blocked by scoped write policy.';

    print('[PlanScopeGuard][manual-single] $msg Reason: ${decision.reason}');
    _showSnack(msg);
  }

  Future<void> _appendTodoToFile(String absolutePath, String task) async {
    final f = File(absolutePath);
    final existing = await f.exists() ? await f.readAsString() : '';
    final sanitized = _sanitizeTask(task);
    final line = '//TODO $sanitized\n';
    final updated = existing.endsWith('\n') ? existing + line : '$existing\n$line';

    await f.writeAsString(updated);
  }

  String _sanitizeTask(String task) {
    return task.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  String _relPath(String absolute) {
    final root = _currentJob.basePathSnapshot.replaceAll('\\', '/');
    final a = absolute.replaceAll('\\', '/');

    if (a == root) return '.';
    if (a.startsWith('$root/')) return a.substring(root.length + 1);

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
                'For plan-origin tasks, the edited path is validated strictly against '
                'the captured config snapshot before any file is created.',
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

  Widget _buildLeftPane(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceVariant;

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
      return Container(
        width: 260,
        color: color.withOpacity(0.35),
        child: Column(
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
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: 260,
      color: color.withOpacity(0.35),
      child: Column(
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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Assets (${_assetNames.length})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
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
            child: Text(
              '$title (${fileNames.length})',
              style: Theme.of(context).textTheme.titleSmall,
            ),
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

  _NotFoundResult({
    required this.action,
    required this.editedRelativePath,
  });
}

enum _NotFoundAction { createNew, pickExisting }

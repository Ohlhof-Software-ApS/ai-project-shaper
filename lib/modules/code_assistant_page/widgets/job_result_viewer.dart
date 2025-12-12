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
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_snapshot_builder.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/task_applicator.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_source_factory.dart';

class JobResultViewer extends StatefulWidget {
  const JobResultViewer({
    super.key,
    required this.job,
    this.allJobs,
    this.viewerScrollController,
    this.leftListScrollController,
    this.fileViewerControllers,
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

  static Future<void> open({
    required BuildContext context,
    required GenerationJob job,
    List<GenerationJob>? allJobs,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => JobResultViewer(job: job, allJobs: allJobs),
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
  String? _autoLoopStatus;

  @override
  void initState() {
    super.initState();

    // Wire viewer and left list controllers (use external if supplied)
    _viewerScrollController = widget.viewerScrollController ?? ScrollController();
    _disposeViewerCtrl = widget.viewerScrollController == null;

    _leftListController = widget.leftListScrollController ?? ScrollController();
    _disposeLeftCtrl = widget.leftListScrollController == null;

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
      _files = Map<String, String>.from(res.filesToPersist());
      _orderedKeys = _files.keys.toList()..sort();
      _images = const [];
      _savedFilePaths = null;

      if (res is CodePlanResult) {
        _planTasks = List<String>.from(res.tasks);
        _planFileNames = List<String>.from(res.fileNames);
        _planAcceptanceCriteria = List<String>.from(res.acceptanceCriteria);
      } else if (res is CodeEvaluationResult) {
        _evaluationTasks = List<String>.from(res.tasks);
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
    final isPlanJob = _currentJob.result is CodePlanResult;

    return Scaffold(
      appBar: AppBar(
        title: Text('Results - ${_currentJob.type.label}'),
        actions: [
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
            if (!_isImageMode)
              IconButton(
                tooltip: 'Copy current to clipboard',
                onPressed: _orderedKeys.isEmpty ? null : _copyCurrent,
                icon: const Icon(Icons.copy_all),
              ),
            if (_isImageMode) ...[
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
      body: _orderedKeys.isEmpty && !_hasProposedTasks() && !isPlanJob
          ? const Center(child: Text('No result files to display'))
          : Row(
              children: [
                _SideFileList(
                  title: _isImageMode ? 'Images' : 'Files',
                  fileNames: _orderedKeys,
                  selectedIndex: _selectedIndex,
                  onSelected: _setIndex,
                  controller: _leftListController!,
                ),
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
    _saveCurrentScrollOffset();
    setState(() => _selectedIndex = idx.clamp(0, _orderedKeys.length - 1));
    if (_orderedKeys.isNotEmpty) {
      _restoreScrollOffsetFor(_orderedKeys[_selectedIndex]);
    }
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

    final fileName = _orderedKeys.isNotEmpty ? _orderedKeys[_selectedIndex] : '';
    final content = _files[fileName] ?? '';
    final ext = _extensionOf(fileName);
    final isMarkdown = ext == '.md' || ext == '.markdown' || ext == '.mdown';
    final isDart = ext == '.dart';

    final thumbVisibility = _thumbVisibleForPlatform(context);
    final viewCtrl = _activeViewerControllerForCurrent();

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

    final prompt = 'Apply ${_planTasks.length} tasks as //TODO comments to the project.';
    final root = _currentJob.basePathSnapshot;

    GlobalJobStarter.instance.startSubJob(
      type: JobType.taskApply,
      prompt: prompt,
      generator: (_) async {
        final report = await TaskApplicator.apply(
          tasks: _planTasks,
          fileNames: _planFileNames,
          rootPath: root,
        );
        return SimpleTextResult(
          fileName: 'applied_tasks_plan.md',
          content: report.toMarkdown(),
        );
      },
      titleSuffix: 'apply manual',
      parentId: _currentJob.id,
      groupId: _currentJob.id,
      iteration: null,
    );

    _showSnack('Started apply tasks job');
  }

  Future<void> _onRunUpdateFromTodos() async {
    final root = _currentJob.basePathSnapshot;
    final snapshot = await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: root);
    final ds = AiSourceFactory.preferred();

    GlobalJobStarter.instance.startSubJob(
      type: JobType.update,
      prompt: snapshot,
      generator: (p) => ds.continueCode(p),
      titleSuffix: 'update manual',
      parentId: _currentJob.id,
      groupId: _currentJob.id,
      iteration: null,
    );

    _showSnack('Started update job');
  }

  Future<void> _onRunReview() async {
    final root = _currentJob.basePathSnapshot;
    final snapshot = await ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot(rootPath: root);
    final criteria = _planAcceptanceCriteria.join('\n');
    if (criteria.trim().isNotEmpty) {
      final ds = AiSourceFactory.preferred();

      GlobalJobStarter.instance.startSubJob(
        type: JobType.review,
        prompt: 'Review project vs acceptance criteria',
        generator: (_) => ds.reviewImplementation(
          input: snapshot,
          acceptanceCriteria: criteria,
        ),
        titleSuffix: 'review manual',
        parentId: _currentJob.id,
        groupId: _currentJob.id,
        iteration: null,
      );

      _showSnack('Started review job');
    } else {
      _showSnack('No acceptance criteria found in the plan.');
    }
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

  bool _thumbVisibleForPlatform(BuildContext context) {
    if (kIsWeb) return true;
    final p = Theme.of(context).platform;
    return p == TargetPlatform.macOS || p == TargetPlatform.windows || p == TargetPlatform.linux;
  }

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
            child: Scrollbar(
              controller: controller,
              thumbVisibility: _thumbVisibleForPlatform(context),
              child: ListView.builder(
                controller: controller,
                itemCount: fileNames.length,
                itemBuilder: (context, i) {
                  final name = fileNames[i];
                  final selected = i == selectedIndex;
                  return Material(
                    color: selected
                        ? Theme.of(context).colorScheme.primary.withOpacity(0.12)
                        : Colors.transparent,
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

//PLAN add a button to job result viewer and asset viewer when viewing an image. The button should remove the background in case it's high contrast e.g. pink with a function like below. It should only focus on colored backgrounds designed to made transparent (typically something like white, pink, green). The edited image should be saved under the current filename / path put with suffix _transparent. E.g. viewedimage.png becomes viewedimage_transparent.png
/*
import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// Removes a solid high-contrast background (default is white) from image bytes.
Uint8List removeSolidBackground(Uint8List imageBytes) {
  // 1. Decode the image
  img.Image? decodedImage = img.decodeImage(imageBytes);
  if (decodedImage == null) return imageBytes; // Return original if decoding fails

  // 2. Define your "Background" criteria
  // For solid white, we check if R, G, and B are all above a high threshold (e.g., 240)
  const int threshold = 240; 

  // 3. Iterate over every pixel
  for (var y = 0; y < decodedImage.height; y++) {
    for (var x = 0; x < decodedImage.width; x++) {
      img.Pixel pixel = decodedImage.getPixel(x, y);

      // Check if the pixel is "white enough"
      // Note: The library handles channel access (r, g, b, a)
      if (pixel.r > threshold && pixel.g > threshold && pixel.b > threshold) {
        // 4. Set alpha to 0 (fully transparent)
        // We keep the original RGB values but set 'a' (alpha) to 0
        decodedImage.setPixelRgba(x, y, 0, 0, 0, 0);
      }
    }
  }

  // 5. Encode back to PNG (which supports transparency)
  // Gemini returns JPEG by default; we must return PNG bytes here
  return Uint8List.fromList(img.encodePng(decodedImage));
}
*/
//TODO Update `lib/modules/code_assistant_page/widgets/job_result_viewer.dart`. In the `_buildViewer` method, when `_isImageMode` is true, add an `IconButton` with `Icons.layers_clear` (tooltip 'Remove background') to the actions row in the AppBar (or the local toolbar row if present). Implement `_removeBackgroundForSelected()` method: check if the current image has a saved file path. If so, read the file, call `ImageProcessingHelper.removeSolidBackground` (via `compute`), and save the result to a new path with `_transparent` appended to the name (before extension). If successful, show a SnackBar.
//TODO In `lib/modules/code_assistant_page/widgets/job_result_viewer.dart`, add a private method `_removeBackgroundForSelected()` that uses `ImageProcessingHelper` to process the currently selected image bytes. Save the result to a file with the suffix `_transparent.png` in the same directory as the original saved file (if available) or in `assets/saved`. Add an `IconButton` (icon: `Icons.layers_clear`, tooltip: 'Remove background') to the `AppBar` actions when `_isImageMode` is true.
//TODO Update `JobResultViewer` to include an `IconButton` (icon: `auto_fix_high` or `wallpaper`) in the AppBar when `_isImageMode` is active. Implement `_removeBackgroundForSelected` to invoke the helper and save the result as `filename_transparent.png`.
//TODO In `JobResultViewer`, add an `IconButton` with `Icons.auto_fix_high` to the AppBar actions when `_isImageMode` is true. Implement `_removeBackgroundForSelected` to take the current image bytes, process them, resolve the file path (using `_savedFilePaths` or deriving from name), save the result, and show a SnackBar.

import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/plan_review_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/work_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/wp_execution_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/code_text_view.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/markdown_util.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/plan_review_result_view.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/work_plan_result_view.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/widgets/wp_execution_result_view.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shaper 2.0 / WP5: result viewer = dispatcher.
///
/// - WorkPlanResult      → WorkPlanResultView (live plan, tabs, run/revise/review)
/// - WpExecutionResult   → WpExecutionResultView (inspect · apply · next WP)
/// - PlanReviewResult    → PlanReviewResultView (verdict · append follow-ups)
/// - everything else     → generic files / markdown / code / images body
///
/// The app bar carries the job navigation; each body is self-contained.
class JobResultViewer extends StatefulWidget {
  const JobResultViewer({
    super.key,
    required this.job,
    this.allJobs,
    this.onRespondToResult,
  });

  final GenerationJob job;
  final List<GenerationJob>? allJobs;
  final ValueChanged<GenerationJob>? onRespondToResult;

  static Future<void> open({
    required BuildContext context,
    required GenerationJob job,
    List<GenerationJob>? allJobs,
    ValueChanged<GenerationJob>? onRespondToResult,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => JobResultViewer(job: job, allJobs: allJobs, onRespondToResult: onRespondToResult),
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

  @override
  void initState() {
    super.initState();

    final provided = widget.allJobs;
    if (provided != null && provided.isNotEmpty) {
      _allJobs = List<GenerationJob>.from(provided);
      _jobIndex = _allJobs.indexWhere((j) => j.id == widget.job.id);
      if (_jobIndex < 0) {
        _allJobs.insert(0, widget.job);
        _jobIndex = 0;
      }
    } else {
      _allJobs = [widget.job];
      _jobIndex = 0;
    }

    _currentJob = _allJobs[_jobIndex];
  }

  void _setJobIndex(int idx) {
    setState(() {
      _jobIndex = idx.clamp(0, _allJobs.length - 1);
      _currentJob = _allJobs[_jobIndex];
    });
  }

  String _title(GenerationJob job) {
    final suffix = (job.titleSuffix ?? '').trim();
    return 'Results - ${job.type.label}${suffix.isNotEmpty ? ' · $suffix' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final showRespond = _currentJob.type == JobType.generic && _currentJob.conversationId != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(_title(_currentJob)),
        actions: [
          if (showRespond)
            IconButton(
              tooltip: 'Respond to result',
              onPressed: widget.onRespondToResult == null
                  ? null
                  : () {
                      widget.onRespondToResult!(_currentJob);
                      Navigator.of(context).pop();
                    },
              icon: const Icon(Icons.reply),
            ),
          if (_allJobs.length > 1) ...[
            IconButton(
              tooltip: 'Previous result',
              onPressed: _jobIndex > 0 ? () => _setJobIndex(_jobIndex - 1) : null,
              icon: const Icon(Icons.skip_previous),
            ),
            Center(
                child: Text('${_jobIndex + 1}/${_allJobs.length}',
                    style: Theme.of(context).textTheme.bodyMedium)),
            IconButton(
              tooltip: 'Next result',
              onPressed: _jobIndex < _allJobs.length - 1 ? () => _setJobIndex(_jobIndex + 1) : null,
              icon: const Icon(Icons.skip_next),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
      body: KeyedSubtree(key: ValueKey(_currentJob.id), child: _bodyFor(_currentJob)),
    );
  }

  Widget _bodyFor(GenerationJob job) {
    final res = job.result;

    if (res is WorkPlanResult) {
      return WorkPlanResultView(
        projectRoot: job.basePathSnapshot,
        planId: res.plan.id,
        fallbackPlan: res.plan,
        changeSummary: res.changeSummary,
        kind: res.kind,
      );
    }

    if (res is WpExecutionResult) {
      return WpExecutionResultView(result: res, projectRoot: job.basePathSnapshot);
    }

    if (res is PlanReviewResult) {
      return PlanReviewResultView(result: res, projectRoot: job.basePathSnapshot);
    }

    return GenericResultBody(job: job);
  }
}

/// Files · markdown · code · images with a side list and a small toolbar.
class GenericResultBody extends StatefulWidget {
  const GenericResultBody({super.key, required this.job});

  final GenerationJob job;

  @override
  State<GenericResultBody> createState() => _GenericResultBodyState();
}

class _GenericResultBodyState extends State<GenericResultBody> {
  Map<String, String> _files = const {};
  List<String> _orderedKeys = const [];
  int _selectedIndex = 0;

  bool _isImageMode = false;
  List<Uint8List> _images = const [];
  List<String>? _savedFilePaths;

  final ScrollController _viewerCtrl = ScrollController();
  final ScrollController _leftCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _refreshFromJob(widget.job);
  }

  @override
  void dispose() {
    _viewerCtrl.dispose();
    _leftCtrl.dispose();
    super.dispose();
  }

  void _refreshFromJob(GenerationJob job) {
    final res = job.result;

    if (res is ImageResult) {
      _isImageMode = true;
      _images = List<Uint8List>.from(res.images);
      _savedFilePaths = res.savedFilePaths?.toList();
      _orderedKeys =
          List<String>.generate(_images.length, (i) => 'image_${(i + 1).toString().padLeft(2, '0')}.png');
      _files = const {};
    } else if (res is PersistableResult) {
      _isImageMode = false;
      _files = Map<String, String>.from(res.filesToPersistWithRaw());
      _orderedKeys = _files.keys.toList()..sort(_preferReadable);
      _images = const [];
      _savedFilePaths = null;
    } else {
      _isImageMode = false;
      _files = const {};
      _orderedKeys = const [];
      _images = const [];
      _savedFilePaths = null;
    }

    _selectedIndex = 0;
  }

  /// Markdown first, raw JSON last — the report is what you want to read.
  int _preferReadable(String a, String b) {
    int rank(String k) {
      final l = k.toLowerCase();
      if (l.endsWith('_raw.json')) return 3;
      if (l.endsWith('.json')) return 2;
      if (l.endsWith('.md')) return 0;
      return 1;
    }

    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : a.toLowerCase().compareTo(b.toLowerCase());
  }

  void _jumpTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_viewerCtrl.hasClients) {
        try {
          _viewerCtrl.jumpTo(0);
        } catch (_) {}
      }
    });
  }

  void _setIndex(int idx) {
    setState(() => _selectedIndex = idx.clamp(0, _orderedKeys.length - 1));
    _jumpTop();
  }

  @override
  Widget build(BuildContext context) {
    if (_orderedKeys.isEmpty) {
      return const Center(child: Text('No result files to display'));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _toolbar(context),
        const Divider(height: 1),
        Expanded(
          child: Row(
            children: [
              _SideFileList(
                title: _isImageMode ? 'Images' : 'Files',
                fileNames: _orderedKeys,
                selectedIndex: _selectedIndex,
                onSelected: _setIndex,
                controller: _leftCtrl,
              ),
              const VerticalDivider(width: 1),
              Expanded(child: _buildViewer()),
            ],
          ),
        ),
      ],
    );
  }

  Widget _toolbar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          if (_orderedKeys.length > 1)
            IconButton(
              tooltip: 'Previous file',
              onPressed: _selectedIndex > 0 ? () => _setIndex(_selectedIndex - 1) : null,
              icon: const Icon(Icons.chevron_left),
            ),
          Text('${_selectedIndex + 1}/${_orderedKeys.length}', style: Theme.of(context).textTheme.bodyMedium),
          if (_orderedKeys.length > 1)
            IconButton(
              tooltip: 'Next file',
              onPressed:
                  _selectedIndex < _orderedKeys.length - 1 ? () => _setIndex(_selectedIndex + 1) : null,
              icon: const Icon(Icons.chevron_right),
            ),
          const Spacer(),
          if (!_isImageMode)
            TextButton.icon(
              onPressed: _copyCurrent,
              icon: const Icon(Icons.copy_all, size: 18),
              label: const Text('Copy current'),
            ),
          if (_isImageMode)
            TextButton.icon(
              onPressed: _saveAsSelectedImage,
              icon: const Icon(Icons.save_alt, size: 18),
              label: const Text('Save As…'),
            ),
        ],
      ),
    );
  }

  Widget _buildViewer() {
    final fileName = _orderedKeys[_selectedIndex];

    if (_isImageMode) {
      return _imageColumn(
        fileName,
        Image.memory(_images[_selectedIndex], fit: BoxFit.contain),
        savedPath: (_savedFilePaths != null && _savedFilePaths!.length > _selectedIndex)
            ? _savedFilePaths![_selectedIndex]
            : null,
      );
    }

    final content = _files[fileName] ?? '';
    final ext = _extensionOf(fileName);
    final isMarkdown = ext == '.md' || ext == '.markdown' || ext == '.mdown';
    final isCode = const {
      '.dart',
      '.json',
      '.yaml',
      '.yml',
      '.js',
      '.ts',
      '.tsx',
      '.jsx',
      '.css',
      '.html',
      '.txt'
    }.contains(ext);
    final isImage = ext == '.png' || ext == '.jpg' || ext == '.jpeg';

    if (isImage) {
      Uint8List? bytes;
      try {
        bytes = base64Decode(content);
      } catch (_) {}
      return _imageColumn(
        fileName,
        bytes == null
            ? const Center(child: Text('Invalid image data'))
            : Image.memory(bytes, fit: BoxFit.contain),
      );
    }

    final thumbVisibility = _thumbVisibleForPlatform(context);

    Widget body;
    if (isMarkdown) {
      body = Scrollbar(
        controller: _viewerCtrl,
        thumbVisibility: thumbVisibility,
        child: SingleChildScrollView(
          controller: _viewerCtrl,
          primary: false,
          child: MarkdownRender(markdown: content),
        ),
      );
    } else if (isCode) {
      body = Scrollbar(
        controller: _viewerCtrl,
        thumbVisibility: thumbVisibility,
        child: CodeTextView(text: content, controller: _viewerCtrl, showScrollbar: false),
      );
    } else {
      body = Scrollbar(
        controller: _viewerCtrl,
        thumbVisibility: thumbVisibility,
        child: SingleChildScrollView(
          controller: _viewerCtrl,
          primary: false,
          padding: const EdgeInsets.all(16),
          child: SelectableText(
            content,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontFamily: 'monospace', height: 1.35),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(Icons.insert_drive_file, fileName),
        Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(50, 25, 50, 30), child: body)),
      ],
    );
  }

  Widget _imageColumn(String fileName, Widget image, {String? savedPath}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(Icons.image, fileName, trailing: savedPath),
        Expanded(
          child: Container(
            color: Theme.of(context).colorScheme.surface,
            child: InteractiveViewer(minScale: 0.25, maxScale: 8, child: Center(child: image)),
          ),
        ),
      ],
    );
  }

  Widget _header(IconData icon, String title, {String? trailing}) {
    return Container(
      color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.6),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 8),
          Expanded(
              child: Text(title,
                  style: Theme.of(context).textTheme.titleSmall, overflow: TextOverflow.ellipsis)),
          if (trailing != null)
            Expanded(
              child: Text(
                trailing,
                style: Theme.of(context).textTheme.bodySmall,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _copyCurrent() async {
    if (_isImageMode || _orderedKeys.isEmpty) return;
    final name = _orderedKeys[_selectedIndex];
    await Clipboard.setData(ClipboardData(text: _files[name] ?? ''));
    _showSnack('Copied "$name" to clipboard');
  }

  Future<void> _saveAsSelectedImage() async {
    if (!_isImageMode || _orderedKeys.isEmpty) return;

    final suggested = _orderedKeys[_selectedIndex].replaceAll(RegExp(r'\.[^.]*$'), '').trim();
    final name = await _promptForFileName(initial: suggested.isEmpty ? 'image' : suggested);
    if (name == null) return;

    final safeBase = PersistantFileHelper.sanitizeFileName(name);
    if (safeBase.trim().isEmpty) {
      _showSnack('Invalid name.');
      return;
    }

    final ext = _currentImageExtension();
    final outDir = Directory('${widget.job.basePathSnapshot}/assets/saved');

    try {
      await outDir.create(recursive: true);
      final f = File('${outDir.path}/$safeBase$ext');
      if (await f.exists()) {
        _showSnack('File already exists: ${f.path}');
        return;
      }
      await f.writeAsBytes(_images[_selectedIndex]);
      _showSnack('Saved as ${f.path}');
    } catch (e) {
      _showSnack('Failed to save: $e');
    }
  }

  Future<String?> _promptForFileName({required String initial}) async {
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save image as'),
        content: TextField(
          controller: ctrl,
          decoration:
              const InputDecoration(labelText: 'File name (without extension)', border: OutlineInputBorder()),
          autofocus: true,
          onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.of(context).pop(ctrl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
  }

  String _currentImageExtension() {
    if (_savedFilePaths != null && _savedFilePaths!.length > _selectedIndex) {
      final p = _savedFilePaths![_selectedIndex];
      final idx = p.lastIndexOf('.');
      if (idx != -1) return p.substring(idx).toLowerCase();
    }
    final ext = _extensionOf(_orderedKeys[_selectedIndex]);
    return ext.isEmpty ? '.png' : ext;
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 1)));
  }

  bool _thumbVisibleForPlatform(BuildContext context) {
    if (kIsWeb) return true;
    final p = Theme.of(context).platform;
    return p == TargetPlatform.macOS || p == TargetPlatform.windows || p == TargetPlatform.linux;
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

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceVariant;

    return Container(
      width: 280,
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
                final selected = i == selectedIndex;
                return Material(
                  color:
                      selected ? Theme.of(context).colorScheme.primary.withOpacity(0.12) : Colors.transparent,
                  child: ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    title: Text(
                      fileNames[i],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: selected ? FontWeight.w600 : FontWeight.w400),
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

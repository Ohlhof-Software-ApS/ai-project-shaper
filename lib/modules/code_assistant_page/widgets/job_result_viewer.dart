import 'dart:ui';
import 'dart:typed_data';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/widgets/code_text_view.dart';
import 'package:ai_project_shaper/modules/new_project_modal/ui/widgets/markdown_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/job_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'image_mask_editor_page.dart';

//TODO advance resulter viewer by adding 'to next/previous job-result' allowing to quickly switch between results. Hide previous/next file if only one file exists in the job result.
//TODO add saveAs button option for images, which shows a modal to give it a name. Check if file with that name already exists in output dir and give error message to user. Save all saveAs files into selected snapShot path from the job object /assets/saved/{givenName}.{file_type_suffix}

class JobResultViewer extends StatefulWidget {
  const JobResultViewer({super.key, required this.job, this.allJobs});

  final GenerationJob job;
  final List<GenerationJob>? allJobs;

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
  // current job and navigation among results
  late List<GenerationJob> _allJobs;
  int _jobIndex = 0;
  late GenerationJob _currentJob;

  // file-level state
  Map<String, String> _files = const {}; // relative path -> content
  List<String> _orderedKeys = const []; // sorted for stable navigation
  int _selectedIndex = 0;

  // Image mode
  bool _isImageMode = false;
  List<Uint8List> _images = const [];
  List<String>? _savedFilePaths; // paths of saved images corresponding to images

  @override
  void initState() {
    super.initState();

    // Prepare job navigation list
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
    _refreshFromJob(_currentJob);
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
      // Note: ImageResult also implements PersistableResult but is handled above
      _isImageMode = false;
      _files = Map<String, String>.from(res.filesToPersist());
      _orderedKeys = _files.keys.toList()..sort();
      _images = const [];
      _savedFilePaths = null;
    } else {
      _isImageMode = false;
      _files = const {};
      _orderedKeys = const [];
      _images = const [];
      _savedFilePaths = null;
    }
    _selectedIndex = 0; // reset file selection for new job
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Results • ${_currentJob.type.label}'),
        actions: [
          // Job-level navigation (hide if only one job)
          if (_allJobs.length > 1) ...[
            IconButton(
              tooltip: 'Previous result',
              onPressed: _jobIndex > 0 ? () => _setJobIndex(_jobIndex - 1) : null,
              icon: const Icon(Icons.skip_previous),
            ),
            Center(
              child:
                  Text('${_jobIndex + 1}/${_allJobs.length}', style: Theme.of(context).textTheme.bodyMedium),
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
              child: Text('${_selectedIndex + 1}/${_orderedKeys.length}',
                  style: Theme.of(context).textTheme.bodyMedium),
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
          ]
        ],
      ),
      body: _orderedKeys.isEmpty
          ? const Center(child: Text('No result files to display'))
          : Row(
              children: [
                _SideFileList(
                  title: _isImageMode ? 'Images' : 'Files',
                  fileNames: _orderedKeys,
                  selectedIndex: _selectedIndex,
                  onSelected: _setIndex,
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _buildViewer()),
              ],
            ),
    );
  }

  void _setJobIndex(int idx) {
    setState(() {
      _jobIndex = idx.clamp(0, _allJobs.length - 1);
      _currentJob = _allJobs[_jobIndex];
      _refreshFromJob(_currentJob);
    });
  }

  void _setIndex(int idx) {
    setState(() => _selectedIndex = idx.clamp(0, _orderedKeys.length - 1));
  }

  Future<void> _copyCurrent() async {
    if (_isImageMode) return; // not supported for images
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
    if (!_isImageMode || _orderedKeys.isEmpty) return;

    final suggested = _orderedKeys[_selectedIndex].replaceAll(RegExp(r'\.[^.]*'), '').trim();
    final name = await _promptForFileName(initial: suggested.isEmpty ? 'image' : suggested);
    if (name == null) return; // cancelled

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
    // Prefer extension from saved path if available
    if (_savedFilePaths != null && _savedFilePaths!.length > _selectedIndex) {
      final p = _savedFilePaths![_selectedIndex];
      final idx = p.lastIndexOf('.');
      if (idx != -1) return p.substring(idx).toLowerCase();
    }
    // fallback to the displayed name extension
    final fn = _orderedKeys[_selectedIndex];
    final ext = _extensionOf(fn);
    return ext.isEmpty ? '.png' : ext;
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Widget _buildViewer() {
    final fileName = _orderedKeys[_selectedIndex];

    if (_isImageMode) {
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
                  child: Image.memory(img, fit: BoxFit.contain),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final content = _files[fileName] ?? '';

    final ext = _extensionOf(fileName);
    final isMarkdown = ext == '.md' || ext == '.markdown' || ext == '.mdown';
    final isDart = ext == '.dart';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(50, 25, 50, 30),
            child: isMarkdown
                ? SingleChildScrollView(child: MarkdownRender(markdown: content))
                : isDart
                    ? CodeTextView(text: content)
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: SelectableText(
                          content,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontFamily: 'monospace', height: 1.35),
                        ),
                      ),
          ),
        )
      ],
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
  });

  final String title;
  final List<String> fileNames;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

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
              itemCount: fileNames.length,
              itemBuilder: (context, i) {
                final name = fileNames[i];
                final selected = i == selectedIndex;
                return Material(
                  color:
                      selected ? Theme.of(context).colorScheme.primary.withOpacity(0.12) : Colors.transparent,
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

//PLAN create an option to select any number of images as a general context for any ai data source calls. The feature is right now only available when Gemini data source is selected in the selection button in the AppBar. Build it to easily add this feature to other ai data sources as well, by having a single variable/check of truth. The images must be selected via file picker fomr inside the project. For each selected image there must be a little description text input field. Also add a clear all images (and texts) button when at least one image is selected. Also allow to remove individual images. When any image is removed it's corresponding text field is removed too. The selected images will be used for all ai data source calls (so add it to the abstract functions) but will only do something for the gemini data source, open AI data source simply ignores it for now, but adheres to the updated abstract inheritance. The selected images are converted to base64 like already implemented for the update image calls utilizing the _generateMultimodal function. _generateMultimodal shows how we send images to the API in terms of payload. for each image/text pair we add add these kind of objects to the parts array of the gemini payload:  {'text': 'Context information about the next image: $imageDescriptionInput'}, { 'inlineData': {'mimeType': mimeType, 'data': cleanBase64}}. There can be up to 5 images added to an API call (if more are selected via file picker in one go, ignore the ones over 5). These context images are just added to any existing payload structure before the actual prompt input. For example using planImplementation with 3 images and descriptions ther eare text,image,text,image,text,image,actualPromptText. Adding images also does not change the enpoint for the api. Adhere to the existing code structure and api usage, but also try and improve the (messy) structure as you go.
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/image_processing_helper.dart';

class AssetsImageViewerPage extends StatefulWidget {
  const AssetsImageViewerPage({super.key, required this.rootAssetsPath});

  final String rootAssetsPath; // e.g. '$currentGlobalEditorRootPath/assets'

  @override
  State<AssetsImageViewerPage> createState() => _AssetsImageViewerPageState();
}

class _AssetsImageViewerPageState extends State<AssetsImageViewerPage> {
  static const double _leftPaneWidth = 260;
  static const Set<String> _exts = {'.png', '.jpg', '.jpeg'};

  bool _loadingFolders = true;
  List<String> _folders = const []; // relative to assets/ (e.g., generated/20251113/...)
  String? _selectedFolderRel; // null -> nothing selected

  bool _loadingImages = false;
  List<File> _images = const [];
  int? _currentIndex; // null -> grid mode
  bool _smartViewer = false;

  final ScrollController _leftCtrl = ScrollController();
  final ScrollController _gridCtrl = ScrollController();
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _scanFolders();
  }

  @override
  void dispose() {
    _leftCtrl.dispose();
    _gridCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String get _assetsAbs => widget.rootAssetsPath;

  Future<void> _scanFolders() async {
    setState(() {
      _loadingFolders = true;
      _folders = const [];
      _selectedFolderRel = null;
      _images = const [];
      _currentIndex = null;
    });

    final assetsDir = Directory(_assetsAbs);
    if (!await assetsDir.exists()) {
      setState(() => _loadingFolders = false);
      return;
    }

    final List<String> rels = [];
    try {
      // Traverse recursively; collect directories that contain at least one supported image directly inside.
      final List<Directory> dirs = [];
      final Set<String> visited = {};
      final queue = <Directory>[assetsDir];
      while (queue.isNotEmpty) {
        final dir = queue.removeLast();
        if (!visited.add(dir.path)) continue;
        try {
          final children = await dir.list(followLinks: false).toList();
          bool hasImage = false;
          for (final e in children) {
            final p = e.path;
            final t = await FileSystemEntity.type(p, followLinks: false);
            if (t == FileSystemEntityType.directory) {
              if (!DevPathFilter.shouldExcludePath(p, isDirectory: true)) {
                queue.add(Directory(p));
              }
            } else if (t == FileSystemEntityType.file) {
              if (DevPathFilter.shouldExcludePath(p, isDirectory: false)) continue;
              final lower = p.toLowerCase();
              if (_exts.any((ext) => lower.endsWith(ext))) {
                hasImage = true;
              }
            }
          }
          if (hasImage) dirs.add(dir);
        } catch (_) {
          // ignore
        }
      }

      for (final d in dirs) {
        final rel = _relToAssets(d.path);
        if (rel.isNotEmpty) rels.add(rel);
      }
      rels.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    } catch (_) {
      // ignore errors; show what we got
    }

    setState(() {
      _folders = rels;
      _loadingFolders = false;
    });
  }

  Future<void> _loadImagesFor(String folderRel) async {
    setState(() {
      _selectedFolderRel = folderRel;
      _loadingImages = true;
      _images = const [];
      _currentIndex = null; // grid mode on selection
    });

    final abs = '$_assetsAbs/$folderRel';
    final dir = Directory(abs);
    final List<File> imgs = [];
    try {
      if (await dir.exists()) {
        final items = await dir.list(followLinks: false).toList();
        for (final e in items) {
          final p = e.path;
          final t = await FileSystemEntity.type(p, followLinks: false);
          if (t == FileSystemEntityType.file) {
            if (DevPathFilter.shouldExcludePath(p, isDirectory: false)) continue;
            final l = p.toLowerCase();
            if (_exts.any((ext) => l.endsWith(ext))) imgs.add(File(p));
          }
        }
        imgs.sort((a, b) => _baseName(a.path).toLowerCase().compareTo(_baseName(b.path).toLowerCase()));
      }
    } catch (_) {
      // ignore
    }

    setState(() {
      _images = imgs;
      _loadingImages = false;
    });
  }

  // ---------- Helpers ----------
  String _relToAssets(String path) {
    final base = _assetsAbs.replaceAll('\\', '/');
    final p = path.replaceAll('\\', '/');
    if (p.startsWith(base)) {
      final rel = p.substring(base.length);
      return rel.startsWith('/') ? rel.substring(1) : rel;
    }
    return p;
  }

  String _baseName(String path) {
    final norm = path.replaceAll('\\', '/');
    final idx = norm.lastIndexOf('/');
    return idx == -1 ? norm : norm.substring(idx + 1);
  }

  String _baseNameNoExt(String path) {
    final n = _baseName(path);
    final d = n.lastIndexOf('.');
    return d == -1 ? n : n.substring(0, d);
  }

  String _extOf(String path) {
    final n = _baseName(path);
    final d = n.lastIndexOf('.');
    return d == -1 ? '' : n.substring(d);
  }

  String _groupKeyOf(String basenameNoExt) {
    final idx = basenameNoExt.lastIndexOf('_');
    if (idx <= 0) return basenameNoExt;
    return basenameNoExt.substring(0, idx);
  }

  // ---------- Navigation ----------
  void _enterViewer(int index) {
    if (_images.isEmpty) return;
    setState(() => _currentIndex = index.clamp(0, _images.length - 1));
  }

  void _exitViewer() => setState(() => _currentIndex = null);

  void _prev() {
    if (_currentIndex == null || _images.isEmpty) return;
    if (_smartViewer) {
      final skipRange = _currentGroupIndexRange(_currentIndex!);
      if (skipRange.$1 != -1) {
        final prevIndex = skipRange.$1 - 1;
        final wrapped = prevIndex < 0 ? _images.length - 1 : prevIndex;
        setState(() => _currentIndex = wrapped);
        return;
      }
    }
    final i = _currentIndex! - 1;
    setState(() => _currentIndex = i < 0 ? _images.length - 1 : i);
  }

  void _next() {
    if (_currentIndex == null || _images.isEmpty) return;
    if (_smartViewer) {
      final skipRange = _currentGroupIndexRange(_currentIndex!);
      if (skipRange.$2 != -1) {
        final nextIndex = skipRange.$2 + 1;
        final wrapped = nextIndex >= _images.length ? 0 : nextIndex;
        setState(() => _currentIndex = wrapped);
        return;
      }
    }
    final i = _currentIndex! + 1;
    setState(() => _currentIndex = i >= _images.length ? 0 : i);
  }

  // returns (firstIndex, lastIndex) of current group (if size>1), else (-1,-1)
  (int, int) _currentGroupIndexRange(int index) {
    if (index < 0 || index >= _images.length) return (-1, -1);
    final key = _groupKeyOf(_baseNameNoExt(_images[index].path));
    int first = index;
    int last = index;
    // Walk left and right to find contiguous files with same group key
    for (int i = index - 1; i >= 0; i--) {
      final k = _groupKeyOf(_baseNameNoExt(_images[i].path));
      if (k == key)
        first = i;
      else
        break;
    }
    for (int i = index + 1; i < _images.length; i++) {
      final k = _groupKeyOf(_baseNameNoExt(_images[i].path));
      if (k == key)
        last = i;
      else
        break;
    }
    if (first == last) return (-1, -1);
    return (first, last);
  }

  // ---------- Save As ----------
  Future<void> _saveAs(File src) async {
    final initial = _baseNameNoExt(src.path);
    final name = await _promptForName(initial);
    if (name == null) return;

    final safe = PersistantFileHelper.sanitizeFileName(name);
    if (safe.trim().isEmpty) {
      _snack('Invalid name.');
      return;
    }
    final ext = _extOf(src.path);
    final outDir = Directory('${currentGlobalEditorRootPath}/assets/saved');
    try {
      await outDir.create(recursive: true);
      final outPath = '${outDir.path}/$safe$ext';
      final f = File(outPath);
      if (await f.exists()) {
        _snack('File already exists: $outPath');
        return;
      }
      await src.copy(outPath);
      _snack('Saved as $outPath');
    } catch (e) {
      _snack('Failed to save: $e');
    }
  }

  Future<void> _removeBackground(File src) async {
    _snack('Removing background...');
    try {
      final bytes = await src.readAsBytes();
      final newBytes = await compute(ImageProcessingHelper.removeSolidBackground, bytes);

      final dir = src.parent.path;
      final name = src.uri.pathSegments.last;
      final base = name.lastIndexOf('.') != -1 ? name.substring(0, name.lastIndexOf('.')) : name;
      final newPath = '$dir/${base}_transparent.png';

      final f = File(newPath);
      await f.writeAsBytes(newBytes);
      _snack('Saved to $newPath');

      // Refresh list to show new image
      if (_selectedFolderRel != null) {
        _loadImagesFor(_selectedFolderRel!);
      }
    } catch (e) {
      _snack('Error: $e');
    }
  }

  Future<String?> _promptForName(String initial) async {
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save As'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Base name (without extension)',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final assetsExists = Directory(_assetsAbs).existsSync();

    Widget body = Row(
      children: [
        _buildLeftPane(assetsExists),
        const VerticalDivider(width: 1),
        Expanded(child: _buildRightPane(assetsExists)),
      ],
    );

    // Keyboard navigation in viewer mode
    body = Focus(
      focusNode: _focusNode,
      autofocus: true,
      canRequestFocus: true,
      child: Shortcuts(
        shortcuts: <LogicalKeySet, Intent>{
          LogicalKeySet(LogicalKeyboardKey.arrowLeft): ActivateIntent(),
          LogicalKeySet(LogicalKeyboardKey.arrowRight): ActivateIntent(),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (i) {
              if (_currentIndex != null) {
                // Prioritize right arrow if shift not pressed? Use raw key not available here, do both as no-op
              }
              return null;
            }),
          },
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _prev(),
              const SingleActivator(LogicalKeyboardKey.arrowRight): () => _next(),
            },
            child: body,
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Assets Viewer'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _scanFolders,
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: body,
    );
  }

  Widget _buildLeftPane(bool assetsExists) {
    final color = Theme.of(context).colorScheme.surfaceVariant;

    return Container(
      width: _leftPaneWidth,
      color: color.withOpacity(0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text('Folders', style: Theme.of(context).textTheme.titleSmall),
          ),
          const Divider(height: 1),
          Expanded(
            child: Builder(builder: (_) {
              if (!assetsExists) {
                return const Center(child: Text('No assets/ folder in this project.'));
              }
              if (_loadingFolders) {
                return const Center(child: CircularProgressIndicator());
              }
              if (_folders.isEmpty) {
                return const Center(child: Text('No image folders found under assets/.'));
              }
              return Scrollbar(
                controller: _leftCtrl,
                child: ListView.builder(
                  controller: _leftCtrl,
                  itemCount: _folders.length,
                  itemBuilder: (ctx, i) {
                    final rel = _folders[i];
                    final selected = rel == _selectedFolderRel;
                    return Material(
                      color: selected
                          ? Theme.of(context).colorScheme.primary.withOpacity(0.12)
                          : Colors.transparent,
                      child: ListTile(
                        dense: true,
                        title: Text(rel, maxLines: 2, overflow: TextOverflow.ellipsis),
                        onTap: () => _loadImagesFor(rel),
                      ),
                    );
                  },
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildRightPane(bool assetsExists) {
    if (!assetsExists) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Select or create a project with an assets/ folder to browse images.'),
        ),
      );
    }

    if (_selectedFolderRel == null) {
      return const Center(
        child: Text('Select a folder on the left to view images.'),
      );
    }

    if (_loadingImages) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_images.isEmpty) {
      return const Center(child: Text('No images in this folder.'));
    }

    final toolbar = Container(
      color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Prev',
            onPressed: _currentIndex == null ? null : _prev,
            icon: const Icon(Icons.chevron_left),
          ),
          Text(_currentIndex == null ? '0/${_images.length}' : '${(_currentIndex! + 1)}/${_images.length}'),
          IconButton(
            tooltip: 'Next',
            onPressed: _currentIndex == null ? null : _next,
            icon: const Icon(Icons.chevron_right),
          ),
          const SizedBox(width: 12),
          Checkbox(
            value: _smartViewer,
            onChanged: (v) => setState(() => _smartViewer = v ?? _smartViewer),
          ),
          const Text('Smart viewer'),
          const Spacer(),
          if (_currentIndex != null)
            TextButton.icon(
              onPressed: _exitViewer,
              icon: const Icon(Icons.grid_view),
              label: const Text('Back to list'),
            ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        toolbar,
        Expanded(
          child: _currentIndex == null ? _buildGrid() : _buildViewer(),
        )
      ],
    );
  }

  Widget _buildGrid() {
    // Thumbnails grid
    return Scrollbar(
      controller: _gridCtrl,
      child: GridView.builder(
        controller: _gridCtrl,
        padding: const EdgeInsets.all(12),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          childAspectRatio: 1,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
        ),
        itemCount: _images.length,
        itemBuilder: (ctx, i) {
          final f = _images[i];
          final name = _baseName(f.path);
          return InkWell(
            onTap: () => _enterViewer(i),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      color: Theme.of(context).colorScheme.surfaceVariant,
                      child: Image.file(
                        f,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildViewer() {
    final idx = _currentIndex!.clamp(0, _images.length - 1);
    if (!_smartViewer) {
      final file = _images[idx];
      return _singleViewer(file);
    }

    // Smart viewer: collect group mates by group key
    final key = _groupKeyOf(_baseNameNoExt(_images[idx].path));
    final grouped = <File>[];
    for (final f in _images) {
      if (_groupKeyOf(_baseNameNoExt(f.path)) == key) grouped.add(f);
    }

    // If no siblings, fall back to single view
    if (grouped.length <= 1) {
      return _singleViewer(_images[idx]);
    }

    return Row(
      children: grouped.map((f) => _smartViewerItem(f)).toList(growable: false),
    );
  }

  Widget _smartViewerItem(File f) {
    final name = _baseName(f.path);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 12),
        child: SizedBox(
          width: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Container(
                        color: Theme.of(context).colorScheme.surface,
                        child: InteractiveViewer(
                          minScale: 0.25,
                          maxScale: 8,
                          child: Image.file(
                            f,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image)),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton.filledTonal(
                            onPressed: () => _removeBackground(f),
                            icon: const Icon(Icons.auto_fix_high),
                            tooltip: 'Remove background (auto)',
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonalIcon(
                            onPressed: () => _saveAs(f),
                            icon: const Icon(Icons.save_alt),
                            label: const Text('Save As'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _singleViewer(File f) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Stack(
        children: [
          Positioned.fill(
            child: Container(
              color: Theme.of(context).colorScheme.surface,
              child: InteractiveViewer(
                minScale: 0.25,
                maxScale: 8,
                child: Center(
                  child: Image.file(
                    f,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton.filledTonal(
                  onPressed: () => _removeBackground(f),
                  icon: const Icon(Icons.auto_fix_high),
                  tooltip: 'Remove background (auto)',
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: () => _saveAs(f),
                  icon: const Icon(Icons.save_alt),
                  label: const Text('Save As'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

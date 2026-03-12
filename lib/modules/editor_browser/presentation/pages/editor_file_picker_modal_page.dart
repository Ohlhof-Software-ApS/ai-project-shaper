import 'package:flutter/material.dart';
import 'dart:io';

import '../../domain/entities/fs_node.dart';
import '../../domain/usecases/get_fs_node_usecase.dart';
import '../../domain/usecases/list_directory_children_usecase.dart';
import '../../data/datasources/file_system_data_source.dart';
import '../../data/repositories/editor_file_browser_impl.dart';
import '../bloc/editor_browser_bloc.dart';

class EditorFilePickerModalPage extends StatefulWidget {
  final String selectedProjectRoot;

  /// Optional max number of selectable files.
  /// null => unlimited (legacy behavior)
  final int? maxSelectableFiles;

  /// Optional extension restriction flag.
  /// false => any extension is selectable (legacy behavior)
  final bool onlyFromAllowedFileExtensions;

  /// Optional allowed extensions list (e.g. ['.dart', '.md']).
  /// Used only when [onlyFromAllowedFileExtensions] is true.
  final List<String>? allowedFileExtensions;

  final bool pickDirectory;

  const EditorFilePickerModalPage({
    super.key,
    required this.selectedProjectRoot,
    this.maxSelectableFiles,
    this.onlyFromAllowedFileExtensions = false,
    this.allowedFileExtensions,
    this.pickDirectory = false,
  });

  static Future<List<String>?> show(
    BuildContext context, {
    required String selectedProjectRoot,
    int? maxSelectableFiles,
    bool onlyFromAllowedFileExtensions = false,
    List<String>? allowedFileExtensions,
    bool pickDirectory = false,
  }) {
    final normalizedAllowed = _normalizeExtensions(allowedFileExtensions ?? const <String>[]);

    if (onlyFromAllowedFileExtensions && normalizedAllowed.isEmpty && !pickDirectory) {
      throw Exception(
        'File picker configuration error: onlyFromAllowedFileExtensions is true but allowedFileExtensions is empty.',
      );
    }

    return showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.95,
        child: EditorFilePickerModalPage(
          selectedProjectRoot: selectedProjectRoot,
          maxSelectableFiles: maxSelectableFiles,
          onlyFromAllowedFileExtensions: onlyFromAllowedFileExtensions,
          allowedFileExtensions: normalizedAllowed.toList(growable: false),
          pickDirectory: pickDirectory,
        ),
      ),
    );
  }

  static Set<String> _normalizeExtensions(Iterable<String> exts) {
    final out = <String>{};
    for (final raw in exts) {
      var e = raw.trim().toLowerCase();
      if (e.isEmpty) continue;
      if (!e.startsWith('.')) e = '.$e';
      out.add(e);
    }
    return out;
  }

  @override
  State<EditorFilePickerModalPage> createState() => _EditorFilePickerModalPageState();
}

class _EditorFilePickerModalPageState extends State<EditorFilePickerModalPage> {
  late final EditorBrowserBloc _bloc;
  late final Set<String> _normalizedAllowedExtensions;

  bool get _isSingleFileMode => widget.maxSelectableFiles == 1;

  bool get _isExtensionFilteringEnabled => widget.onlyFromAllowedFileExtensions;

  int? get _effectiveMaxSelectable {
    final v = widget.maxSelectableFiles;
    if (v == null || v <= 0) return null;
    return v;
  }

  @override
  void initState() {
    super.initState();
    // Wire up dependencies for this module (Presentation -> UseCase -> Repo -> DataSource)
    final dataSource = const FileSystemDataSourceIo();
    final repo = EditorFileBrowserImpl(dataSource);
    final listUseCase = ListDirectoryChildrenUseCase(repo);
    final nodeUseCase = GetFsNodeUseCase(repo);

    assert(widget.selectedProjectRoot != '', 'kEditorRootPath must be provided via import.');

    _normalizedAllowedExtensions =
        EditorFilePickerModalPage._normalizeExtensions(widget.allowedFileExtensions ?? const <String>[]);

    _bloc = EditorBrowserBloc(
      rootPath: widget.selectedProjectRoot,
      listChildren: listUseCase,
      getNode: nodeUseCase,
    );
    // Kick off initial load of root directory
    _bloc.init();
  }

  @override
  void dispose() {
    _bloc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(null),
        ),
        title: Text(widget.pickDirectory ? 'Select folder' : 'Select files'),
        actions: [
          StreamBuilder<EditorBrowserState>(
            stream: _bloc.stream,
            initialData: _bloc.state,
            builder: (context, snapshot) {
              final state = snapshot.data!;
              final selected = _selectedForReturn(state);
              final canContinue = selected.isNotEmpty;

              return TextButton(
                onPressed: canContinue ? () => Navigator.of(context).pop(selected) : null,
                child: const Text('Continue'),
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<EditorBrowserState>(
        stream: _bloc.stream,
        initialData: _bloc.state,
        builder: (context, snapshot) {
          final state = snapshot.data!;
          final rootChildren = state.childrenByPath[state.rootPath];
          final isRootLoading = state.loadingDirPaths.contains(state.rootPath) && rootChildren == null;

          // Keep selection constrained with current picker configuration.
          final constrained = _applySelectionConstraints(Set<String>.from(state.selectedFilePaths));
          if (!_sameSelection(constrained, state.selectedFilePaths)) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _bloc.setSelectedFilePaths(constrained);
            });
          }

          if (isRootLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          if (state.errorMessage != null && rootChildren == null) {
            return Center(child: Text('Error: ${state.errorMessage}'));
          }

          final children = rootChildren ?? const <FsNode>[];

          return ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: children.length,
            itemBuilder: (context, index) {
              return _buildNode(children[index], state, depth: 0);
            },
          );
        },
      ),
    );
  }

  Widget _buildNode(FsNode node, EditorBrowserState state, {required int depth}) {
    if (widget.pickDirectory && !node.isDirectory) {
      return const SizedBox.shrink();
    }

    final leftIndent = depth * 16.0 + 8.0;

    if (node.isDirectory) {
      final isExpanded = state.expandedDirPaths.contains(node.path);
      final isLoading = state.loadingDirPaths.contains(node.path);
      final children = state.childrenByPath[node.path];

      bool? dirCheckboxValue;
      bool tristate = true;
      void Function(bool?)? onChanged;

      if (widget.pickDirectory) {
        dirCheckboxValue = state.selectedFilePaths.contains(node.path);
        tristate = false;
        onChanged = (_) => _onFileSelectionRequested(node.path, state, isDirectory: true);
      } else {
        final info = _directorySelectionInfo(state, node.path);
        if (_isSingleFileMode) {
          dirCheckboxValue = false;
        } else if (info.knownFilesTotal == 0) {
          dirCheckboxValue = false;
        } else if (info.isAllSelected) {
          dirCheckboxValue = true;
        } else if (info.isNoneSelected) {
          dirCheckboxValue = false;
        } else {
          dirCheckboxValue = null; // indeterminate
        }
        onChanged = _isSingleFileMode ? null : (_) => _handleDirectoryBulkSelect(node.path);
      }

      Color? folderColor;
      if (node.todoCount > 0) {
        folderColor = Colors.orange;
      } else if (node.questionCount > 0) {
        folderColor = Colors.blueAccent;
      } else if (node.planCount > 0) {
        folderColor = Colors.green;
      }

      final tile = ExpansionTile(
        tilePadding: EdgeInsets.only(left: leftIndent, right: 8.0),
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: widget.pickDirectory
                  ? 'Select directory'
                  : (_isSingleFileMode
                      ? 'Bulk selection is disabled in single-file mode'
                      : 'Select all files in "${node.name}"'),
              child: Checkbox(
                value: dirCheckboxValue,
                tristate: tristate,
                onChanged: onChanged,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.folder, color: folderColor),
          ],
        ),
        title: Row(
          children: [
            Expanded(child: Text(node.name)),
            if (node.todoCount > 0) _todoBadge(context, node.todoCount),
            if (node.questionCount > 0) _questionBadge(context, node.questionCount),
            if (node.planCount > 0) _planBadge(context, node.planCount),
            if (isLoading)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        initiallyExpanded: isExpanded,
        onExpansionChanged: (expanded) {
          _bloc.setExpanded(node.path, expanded);
          if (expanded && !state.loadedDirPaths.contains(node.path)) {
            _bloc.loadChildren(node.path);
          }
        },
        children: [
          if (isLoading)
            const Padding(
              padding: EdgeInsets.all(12.0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (children == null)
            const SizedBox.shrink()
          else if (children.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Empty folder',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            )
          else
            ...children.map((c) => _buildNode(c, state, depth: depth + 1)).toList(growable: false),
        ],
      );

      return tile;
    }

    final checked = state.selectedFilePaths.contains(node.path);
    final isImage = _isImagePath(node.path);
    final isAllowedByExtension = _isAllowedByExtension(node.path);

    return CheckboxListTile(
      value: checked,
      onChanged: isAllowedByExtension ? (_) => _onFileSelectionRequested(node.path, state) : null,
      title: Row(
        children: [
          Expanded(
            child: Text(
              node.name,
              style: isAllowedByExtension ? null : TextStyle(color: Theme.of(context).disabledColor),
            ),
          ),
          if (!isAllowedByExtension)
            Padding(
              padding: const EdgeInsets.only(left: 8.0),
              child: Icon(Icons.block, size: 16, color: Theme.of(context).colorScheme.error),
            ),
          if (node.todoCount > 0) _todoBadge(context, node.todoCount),
          if (node.questionCount > 0) _questionBadge(context, node.questionCount),
          if (node.planCount > 0) _planBadge(context, node.planCount),
        ],
      ),
      secondary: isImage
          ? _imageThumb(node.path)
          : Icon(
              isAllowedByExtension ? Icons.insert_drive_file : Icons.block,
              color: node.todoCount > 0
                  ? Colors.orange
                  : (node.questionCount > 0 ? Colors.blueAccent : (node.planCount > 0 ? Colors.green : null)),
            ),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.only(left: leftIndent, right: 8.0),
    );
  }

  Future<void> _handleDirectoryBulkSelect(String directoryPath) async {
    if (_isSingleFileMode) return;

    await _bloc.toggleSelectAllInDirectory(directoryPath);

    final selectedNow = Set<String>.from(_bloc.state.selectedFilePaths);
    final constrained = _applySelectionConstraints(selectedNow);
    _bloc.setSelectedFilePaths(constrained);
  }

  void _onFileSelectionRequested(String filePath, EditorBrowserState state, {bool isDirectory = false}) {
    if (!isDirectory && !_isAllowedByExtension(filePath)) return;

    final selected = Set<String>.from(state.selectedFilePaths);

    if (_isSingleFileMode) {
      _bloc.setSelectedFilePaths({filePath});
      return;
    }

    if (selected.contains(filePath)) {
      selected.remove(filePath);
      _bloc.setSelectedFilePaths(_applySelectionConstraints(selected));
      return;
    }

    final max = _effectiveMaxSelectable;
    if (max != null && selected.length >= max) {
      _showMaxSelectionSnack(max);
      return;
    }

    selected.add(filePath);
    _bloc.setSelectedFilePaths(_applySelectionConstraints(selected, preferredPath: filePath));
  }

  Set<String> _applySelectionConstraints(Set<String> candidate, {String? preferredPath}) {
    var selected = Set<String>.from(candidate);

    if (_isExtensionFilteringEnabled && !widget.pickDirectory) {
      selected = selected.where(_isAllowedByExtension).toSet();
    }

    final max = _effectiveMaxSelectable;
    if (max != null && selected.length > max) {
      final ordered = selected.toList()..sort();
      if (max == 1) {
        if (preferredPath != null && selected.contains(preferredPath)) {
          selected = {preferredPath};
        } else {
          selected = {ordered.first};
        } // Ensure we don't clear explicitly chosen path
      } else {
        selected = ordered.take(max).toSet();
      }
    }

    return selected;
  }

  List<String> _selectedForReturn(EditorBrowserState state) {
    final constrained = _applySelectionConstraints(Set<String>.from(state.selectedFilePaths));
    final list = constrained.toList()..sort();

    final max = _effectiveMaxSelectable;
    if (max != null && list.length > max) {
      return list.take(max).toList(growable: false);
    }
    return list;
  }

  DirectorySelectionInfo _directorySelectionInfo(EditorBrowserState state, String directoryPath) {
    if (!_isExtensionFilteringEnabled) {
      return _bloc.selectionInfoFor(directoryPath);
    }

    int total = 0;
    int selected = 0;

    void walk(String dir) {
      final children = state.childrenByPath[dir];
      if (children == null) return;

      for (final c in children) {
        if (c.isDirectory) {
          walk(c.path);
        } else {
          if (!_isAllowedByExtension(c.path)) continue;
          total += 1;
          if (state.selectedFilePaths.contains(c.path)) {
            selected += 1;
          }
        }
      }
    }

    walk(directoryPath);
    return DirectorySelectionInfo(total, selected);
  }

  bool _isAllowedByExtension(String path) {
    if (!_isExtensionFilteringEnabled) return true;
    final ext = _extensionOf(path);
    if (ext.isEmpty) return false;
    return _normalizedAllowedExtensions.contains(ext);
  }

  String _extensionOf(String path) {
    final normalized = path.toLowerCase();
    final slash = normalized.lastIndexOf('/');
    final fileName = slash == -1 ? normalized : normalized.substring(slash + 1);
    final dot = fileName.lastIndexOf('.');
    if (dot <= 0) return '';
    return fileName.substring(dot);
  }

  bool _sameSelection(Set<String> a, Set<String> b) {
    return a.length == b.length && a.containsAll(b);
  }

  void _showMaxSelectionSnack(int max) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('You can select at most $max file${max == 1 ? '' : 's'} in this mode.')),
    );
  }

  bool _isImagePath(String path) {
    final l = path.toLowerCase();
    return l.endsWith('.png') ||
        l.endsWith('.jpg') ||
        l.endsWith('.jpeg') ||
        l.endsWith('.webp') ||
        l.endsWith('.gif');
  }

  Widget _imageThumb(String path) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 40,
        height: 40,
        color: Theme.of(context).colorScheme.surfaceVariant,
        child: Image.file(
          File(path),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
        ),
      ),
    );
  }

  Widget _todoBadge(BuildContext context, int count) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colorScheme.tertiary.withOpacity(0.5)),
      ),
      margin: const EdgeInsets.only(left: 8),
      child: Text(
        '$count TODO',
        style: TextStyle(color: colorScheme.onTertiaryContainer, fontSize: 12),
      ),
    );
  }

  Widget _questionBadge(BuildContext context, int count) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colorScheme.secondary.withOpacity(0.5)),
      ),
      margin: const EdgeInsets.only(left: 8),
      child: Text(
        '$count QUESTION',
        style: TextStyle(color: colorScheme.onSecondaryContainer, fontSize: 12),
      ),
    );
  }

  Widget _planBadge(BuildContext context, int count) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colorScheme.primary.withOpacity(0.5)),
      ),
      margin: const EdgeInsets.only(left: 8),
      child: Text(
        '$count PLAN',
        style: TextStyle(color: colorScheme.onPrimaryContainer, fontSize: 12),
      ),
    );
  }
}

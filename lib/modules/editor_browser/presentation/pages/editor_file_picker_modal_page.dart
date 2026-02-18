import 'package:flutter/material.dart';
import 'dart:io';

import '../../domain/entities/fs_node.dart';
import '../../domain/usecases/get_fs_node_usecase.dart';
import '../../domain/usecases/list_directory_children_usecase.dart';
import '../../data/datasources/file_system_data_source.dart';
import '../../data/repositories/editor_file_browser_impl.dart';
import '../bloc/editor_browser_bloc.dart';

// import 'package:your_app/your_constants.dart' show kEditorRootPath;

class EditorFilePickerModalPage extends StatefulWidget {
  final String selectedProjectRoot;
  const EditorFilePickerModalPage({super.key, required this.selectedProjectRoot});

  static Future<List<String>?> show(BuildContext context, {required String selectedProjectRoot}) {
    return showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.95,
        child: EditorFilePickerModalPage(
          selectedProjectRoot: selectedProjectRoot,
        ),
      ),
    );
  }

  @override
  State<EditorFilePickerModalPage> createState() => _EditorFilePickerModalPageState();
}

class _EditorFilePickerModalPageState extends State<EditorFilePickerModalPage> {
  late final EditorBrowserBloc _bloc;

  @override
  void initState() {
    super.initState();
    // Wire up dependencies for this module (Presentation -> UseCase -> Repo -> DataSource)
    final dataSource = const FileSystemDataSourceIo();
    final repo = EditorFileBrowserImpl(dataSource);
    final listUseCase = ListDirectoryChildrenUseCase(repo);
    final nodeUseCase = GetFsNodeUseCase(repo);

    assert(widget.selectedProjectRoot != '', 'kEditorRootPath must be provided via import.');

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
        title: const Text('Select files'),
        actions: [
          StreamBuilder<EditorBrowserState>(
            stream: _bloc.stream,
            initialData: _bloc.state,
            builder: (context, snapshot) {
              final canContinue = snapshot.data?.selectedFilePaths.isNotEmpty ?? false;
              return TextButton(
                onPressed: canContinue
                    ? () =>
                        Navigator.of(context).pop(snapshot.data!.selectedFilePaths.toList(growable: false))
                    : null,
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
    final leftIndent = depth * 16.0 + 8.0;

    if (node.isDirectory) {
      final isExpanded = state.expandedDirPaths.contains(node.path);
      final isLoading = state.loadingDirPaths.contains(node.path);
      final children = state.childrenByPath[node.path];

      // Compute tri-state based on known (already loaded) subtree only
      final info = _bloc.selectionInfoFor(node.path);
      bool? dirCheckboxValue;
      if (info.knownFilesTotal == 0) {
        // Nothing known yet -> unchecked by default
        dirCheckboxValue = false;
      } else if (info.isAllSelected) {
        dirCheckboxValue = true;
      } else if (info.isNoneSelected) {
        dirCheckboxValue = false;
      } else {
        dirCheckboxValue = null; // indeterminate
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
              message: 'Select all files in "${node.name}"',
              child: Checkbox(
                value: dirCheckboxValue,
                tristate: true,
                onChanged: (_) => _bloc.toggleSelectAllInDirectory(node.path),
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
    return CheckboxListTile(
      value: checked,
      onChanged: (_) => _bloc.toggleFileSelected(node.path),
      title: Row(
        children: [
          Expanded(child: Text(node.name)),
          if (node.todoCount > 0) _todoBadge(context, node.todoCount),
          if (node.questionCount > 0) _questionBadge(context, node.questionCount),
          if (node.planCount > 0) _planBadge(context, node.planCount),
        ],
      ),
      secondary: isImage
          ? _imageThumb(node.path)
          : Icon(
              Icons.insert_drive_file,
              color: node.todoCount > 0
                  ? Colors.orange
                  : (node.questionCount > 0 ? Colors.blueAccent : (node.planCount > 0 ? Colors.green : null)),
            ),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.only(left: leftIndent, right: 8.0),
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

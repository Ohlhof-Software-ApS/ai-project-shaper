//TODO add option to select all files in a folder (and all its subfolders) at once and deselect all when tapping again. Must work with existing expanding clicks
//TODO make folder hierarchy a bit more visually visible to not confuse subfolders with higher level folders
import 'package:flutter/material.dart';

import '../../domain/entities/fs_node.dart';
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
    final useCase = ListDirectoryChildrenUseCase(repo);

    assert(widget.selectedProjectRoot != '', 'kEditorRootPath must be provided via import.');

    _bloc = EditorBrowserBloc(rootPath: widget.selectedProjectRoot, listChildren: useCase);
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
              return _buildNode(children[index], state);
            },
          );
        },
      ),
    );
  }

  Widget _buildNode(FsNode node, EditorBrowserState state) {
    if (node.isDirectory) {
      final isExpanded = state.expandedDirPaths.contains(node.path);
      final isLoading = state.loadingDirPaths.contains(node.path);
      final children = state.childrenByPath[node.path];

      return ExpansionTile(
        leading: const Icon(Icons.folder),
        title: Text(node.name),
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
            ...children.map((c) => _buildNode(c, state)).toList(growable: false),
        ],
      );
    }

    final checked = state.selectedFilePaths.contains(node.path);
    return CheckboxListTile(
      value: checked,
      onChanged: (_) => _bloc.toggleFileSelected(node.path),
      title: Text(node.name),
      secondary: const Icon(Icons.insert_drive_file),
      controlAffinity: ListTileControlAffinity.leading,
    );
  }
}

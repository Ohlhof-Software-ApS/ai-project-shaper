// lib/features/editor_browser/presentation/bloc/editor_browser_bloc.dart
import 'dart:async';

import '../../domain/entities/fs_node.dart';
import '../../domain/usecases/list_directory_children_usecase.dart';

class EditorBrowserState {
  final String rootPath;
  final Map<String, List<FsNode>> childrenByPath; // key: directory path
  final Set<String> selectedFilePaths;
  final Set<String> expandedDirPaths;
  final Set<String> loadingDirPaths;
  final Set<String> loadedDirPaths;
  final String? errorMessage;

  const EditorBrowserState({
    required this.rootPath,
    required this.childrenByPath,
    required this.selectedFilePaths,
    required this.expandedDirPaths,
    required this.loadingDirPaths,
    required this.loadedDirPaths,
    this.errorMessage,
  });

  factory EditorBrowserState.initial(String rootPath) => EditorBrowserState(
        rootPath: rootPath,
        childrenByPath: <String, List<FsNode>>{},
        selectedFilePaths: <String>{},
        expandedDirPaths: <String>{},
        loadingDirPaths: <String>{},
        loadedDirPaths: <String>{},
      );

  EditorBrowserState copyWith({
    String? rootPath,
    Map<String, List<FsNode>>? childrenByPath,
    Set<String>? selectedFilePaths,
    Set<String>? expandedDirPaths,
    Set<String>? loadingDirPaths,
    Set<String>? loadedDirPaths,
    String? errorMessage,
  }) {
    return EditorBrowserState(
      rootPath: rootPath ?? this.rootPath,
      childrenByPath: childrenByPath ?? this.childrenByPath,
      selectedFilePaths: selectedFilePaths ?? this.selectedFilePaths,
      expandedDirPaths: expandedDirPaths ?? this.expandedDirPaths,
      loadingDirPaths: loadingDirPaths ?? this.loadingDirPaths,
      loadedDirPaths: loadedDirPaths ?? this.loadedDirPaths,
      errorMessage: errorMessage,
    );
  }
}

class EditorBrowserBloc {
  final ListDirectoryChildrenUseCase _listChildren;

  EditorBrowserState _state;
  final _controller = StreamController<EditorBrowserState>.broadcast();

  EditorBrowserBloc({
    required String rootPath,
    required ListDirectoryChildrenUseCase listChildren,
  })  : _listChildren = listChildren,
        _state = EditorBrowserState.initial(rootPath);

  EditorBrowserState get state => _state;
  Stream<EditorBrowserState> get stream => _controller.stream;

  void dispose() {
    _controller.close();
  }

  void _emit(EditorBrowserState newState) {
    _state = newState;
    if (!_controller.isClosed) {
      _controller.add(_state);
    }
  }

  Future<void> init() async {
    await loadChildren(_state.rootPath);
  }

  Future<void> loadChildren(String directoryPath) async {
    if (_state.loadingDirPaths.contains(directoryPath) ||
        _state.loadedDirPaths.contains(directoryPath)) {
      return;
    }
    final newLoading = Set<String>.from(_state.loadingDirPaths)..add(directoryPath);
    _emit(_state.copyWith(loadingDirPaths: newLoading, errorMessage: null));
    try {
      final nodes = await _listChildren(directoryPath);
      final newChildren = Map<String, List<FsNode>>.from(_state.childrenByPath);
      newChildren[directoryPath] = nodes;
      final newLoaded = Set<String>.from(_state.loadedDirPaths)..add(directoryPath);
      final newLoading2 = Set<String>.from(_state.loadingDirPaths)..remove(directoryPath);
      _emit(_state.copyWith(
        childrenByPath: newChildren,
        loadedDirPaths: newLoaded,
        loadingDirPaths: newLoading2,
        errorMessage: null,
      ));
    } catch (e) {
      final newLoading2 = Set<String>.from(_state.loadingDirPaths)..remove(directoryPath);
      _emit(_state.copyWith(loadingDirPaths: newLoading2, errorMessage: e.toString()));
    }
  }

  void setExpanded(String directoryPath, bool expanded) {
    final newExpanded = Set<String>.from(_state.expandedDirPaths);
    if (expanded) {
      newExpanded.add(directoryPath);
    } else {
      newExpanded.remove(directoryPath);
    }
    _emit(_state.copyWith(expandedDirPaths: newExpanded));
  }

  void toggleFileSelected(String filePath) {
    final newSelected = Set<String>.from(_state.selectedFilePaths);
    if (newSelected.contains(filePath)) {
      newSelected.remove(filePath);
    } else {
      newSelected.add(filePath);
    }
    _emit(_state.copyWith(selectedFilePaths: newSelected));
  }
}

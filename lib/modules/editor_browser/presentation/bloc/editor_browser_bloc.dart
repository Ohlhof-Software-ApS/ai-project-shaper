import 'dart:async';

import 'package:ai_project_shaper/constants.dart';
import '../../domain/entities/fs_node.dart';
import '../../domain/usecases/get_fs_node_usecase.dart';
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

class DirectorySelectionInfo {
  final int knownFilesTotal;
  final int knownFilesSelected;
  const DirectorySelectionInfo(this.knownFilesTotal, this.knownFilesSelected);

  bool get isAllSelected => knownFilesTotal > 0 && knownFilesSelected == knownFilesTotal;
  bool get isNoneSelected => knownFilesSelected == 0;
  bool get isSomeSelected => knownFilesSelected > 0 && knownFilesSelected < knownFilesTotal;
}

class EditorBrowserBloc {
  final ListDirectoryChildrenUseCase _listChildren;
  final GetFsNodeUseCase _getNode;

  EditorBrowserState _state;
  final _controller = StreamController<EditorBrowserState>.broadcast();

  EditorBrowserBloc({
    required String rootPath,
    required ListDirectoryChildrenUseCase listChildren,
    required GetFsNodeUseCase getNode,
  })  : _listChildren = listChildren,
        _getNode = getNode,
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
    if (_state.loadingDirPaths.contains(directoryPath) || _state.loadedDirPaths.contains(directoryPath)) {
      return;
    }
    final newLoading = Set<String>.from(_state.loadingDirPaths)..add(directoryPath);
    _emit(_state.copyWith(loadingDirPaths: newLoading, errorMessage: null));
    try {
      List<FsNode> nodes = await _listChildren(directoryPath);

      // Inject special _screenshot folder if at root
      if (directoryPath == _state.rootPath) {
        // Normalize both paths to prevent recursion if we are already viewing the screenshot folder
        final rootNorm = _state.rootPath.trim().replaceAll('\\', '/');
        final screenNorm = kScreenshotFolderPath.trim().replaceAll('\\', '/');

        if (rootNorm != screenNorm) {
          try {
            final screenNode = await _getNode(kScreenshotFolderPath);
            if (screenNode != null) {
              final specialNode = FsNode(
                path: screenNode.path,
                name: '_screenshot',
                isDirectory: screenNode.isDirectory,
                todoCount: screenNode.todoCount,
                questionCount: screenNode.questionCount,
                planCount: screenNode.planCount,
              );

              nodes = List.of(nodes);
              nodes.add(specialNode);

              nodes.sort((a, b) {
                if (a.isDirectory && !b.isDirectory) return -1;
                if (!a.isDirectory && b.isDirectory) return 1;
                return a.name.toLowerCase().compareTo(b.name.toLowerCase());
              });
            }
          } catch (_) {
            // Ignore failure to inject screenshot folder
          }
        }
      }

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

  /// Replaces current file selection in one atomic update.
  /// Useful for constrained picker modes (e.g. single-select replacement).
  void setSelectedFilePaths(Set<String> filePaths) {
    _emit(_state.copyWith(selectedFilePaths: Set<String>.from(filePaths)));
  }

  DirectorySelectionInfo selectionInfoFor(String directoryPath) {
    int total = 0;
    int selected = 0;

    void walk(String dir) {
      final children = _state.childrenByPath[dir];
      if (children == null) return; // unknown subtree, don't count
      for (final c in children) {
        if (c.isDirectory) {
          walk(c.path);
        } else {
          total += 1;
          if (_state.selectedFilePaths.contains(c.path)) {
            selected += 1;
          }
        }
      }
    }

    walk(directoryPath);
    return DirectorySelectionInfo(total, selected);
  }

  Future<void> toggleSelectAllInDirectory(String directoryPath) async {
    // Collect all files under directoryPath (recursively), loading any missing children as we go.
    final visited = <String>{};
    final queue = <String>[directoryPath];
    final List<String> allFiles = [];

    // Mark the root dir as loading if needed so UI can reflect background work
    if (!_state.loadingDirPaths.contains(directoryPath)) {
      final newLoading = Set<String>.from(_state.loadingDirPaths)..add(directoryPath);
      _emit(_state.copyWith(loadingDirPaths: newLoading));
    }

    while (queue.isNotEmpty) {
      final dir = queue.removeAt(0);
      if (visited.contains(dir)) continue;
      visited.add(dir);

      List<FsNode>? children = _state.childrenByPath[dir];
      final needsLoad = children == null;

      if (needsLoad) {
        // Show loading indicator for this specific dir while fetching
        final loadingNow = Set<String>.from(_state.loadingDirPaths)..add(dir);
        _emit(_state.copyWith(loadingDirPaths: loadingNow));
        try {
          children = await _listChildren(dir);
          final newChildren = Map<String, List<FsNode>>.from(_state.childrenByPath);
          newChildren[dir] = children;
          final newLoaded = Set<String>.from(_state.loadedDirPaths)..add(dir);
          final loadingDone = Set<String>.from(_state.loadingDirPaths)..remove(dir);
          _emit(_state.copyWith(
            childrenByPath: newChildren,
            loadedDirPaths: newLoaded,
            loadingDirPaths: loadingDone,
          ));
        } catch (e) {
          final loadingDone = Set<String>.from(_state.loadingDirPaths)..remove(dir);
          _emit(_state.copyWith(loadingDirPaths: loadingDone, errorMessage: e.toString()));
          // Skip this dir on error
          continue;
        }
      }

      for (final c in children!) {
        if (c.isDirectory) {
          queue.add(c.path);
        } else {
          allFiles.add(c.path);
        }
      }
    }

    // Decide whether to select or deselect all based on current selection
    final currentlySelected = _state.selectedFilePaths;
    final allAlreadySelected = allFiles.isNotEmpty && allFiles.every(currentlySelected.contains);

    final newSelected = Set<String>.from(currentlySelected);
    if (allAlreadySelected) {
      newSelected.removeAll(allFiles);
    } else {
      newSelected.addAll(allFiles);
    }

    // Clear root loading marker if present
    final loadingDone = Set<String>.from(_state.loadingDirPaths)..remove(directoryPath);

    _emit(_state.copyWith(selectedFilePaths: newSelected, loadingDirPaths: loadingDone));
  }
}

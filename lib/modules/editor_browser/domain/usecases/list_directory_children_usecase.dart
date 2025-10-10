//file name: lib/modules/editor_browser/domain/usecases/list_directory_children_usecase.dart

import '../entities/fs_node.dart';
import '../repositories/editor_file_browser.dart';

class ListDirectoryChildrenUseCase {
  final EditorFileBrowser _browser;

  ListDirectoryChildrenUseCase(this._browser);

  Future<List<FsNode>> call(String path) {
    return _browser.listDirectoryChildren(path);
  }
}

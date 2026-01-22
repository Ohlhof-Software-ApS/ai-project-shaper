import '../entities/fs_node.dart';
import '../repositories/editor_file_browser.dart';

class GetFsNodeUseCase {
  final EditorFileBrowser _browser;

  GetFsNodeUseCase(this._browser);

  Future<FsNode?> call(String path) {
    return _browser.getNode(path);
  }
}

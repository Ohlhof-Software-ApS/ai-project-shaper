//file name: lib/modules/editor_browser/data/repositories/editor_file_browser_impl.dart

import '../../domain/entities/fs_node.dart';
import '../../domain/repositories/editor_file_browser.dart';
import '../datasources/file_system_data_source.dart';

class EditorFileBrowserImpl implements EditorFileBrowser {
  final FileSystemDataSource _fs;

  EditorFileBrowserImpl(this._fs);

  @override
  Future<List<FsNode>> listDirectoryChildren(String path) async {
    // Orchestrate access to data source. Additional business rules could be applied here.
    final nodes = await _fs.listDirectory(path);
    return nodes;
  }
}

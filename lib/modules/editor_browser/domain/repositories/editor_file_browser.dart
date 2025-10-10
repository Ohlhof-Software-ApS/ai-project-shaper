//file name: lib/modules/editor_browser/domain/repositories/editor_file_browser.dart

import '../entities/fs_node.dart';

abstract class EditorFileBrowser {
  Future<List<FsNode>> listDirectoryChildren(String path);
}

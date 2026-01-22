import '../entities/fs_node.dart';

abstract class EditorFileBrowser {
  Future<List<FsNode>> listDirectoryChildren(String path);
  Future<FsNode?> getNode(String path);
}

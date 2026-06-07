import 'package:flutter/material.dart';
import 'package:ai_project_shaper/local_server/remote_control_client/data/local_server_data_source.dart';
import 'package:ai_project_shaper/local_server/remote_control_client/client_models/local_api_responses.dart';

class RemoteFilePicker extends StatefulWidget {
  final LocalServerDataSource dataSource;
  final bool pickDirectory;
  final bool imagesOnly;

  const RemoteFilePicker({
    super.key,
    required this.dataSource,
    this.pickDirectory = false,
    this.imagesOnly = false,
  });

  static Future<String?> show(
    BuildContext context, {
    required LocalServerDataSource dataSource,
    bool pickDirectory = false,
    bool imagesOnly = false,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => Dialog.fullscreen(
        child: RemoteFilePicker(
          dataSource: dataSource,
          pickDirectory: pickDirectory,
          imagesOnly: imagesOnly,
        ),
      ),
    );
  }

  @override
  State<RemoteFilePicker> createState() => _RemoteFilePickerState();
}

class _RemoteFilePickerState extends State<RemoteFilePicker> {
  final List<String?> _history = [null]; // null represents root/default dir
  bool _isLoading = false;
  List<RemoteFsNode> _nodes = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDir(null);
  }

  Future<void> _loadDir(String? dir) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final nodes = await widget.dataSource.getFsList(dirPath: dir);
      setState(() {
        _nodes = nodes;
        if (widget.pickDirectory) {
          _nodes.retainWhere((n) => n.isDirectory);
        } else if (widget.imagesOnly) {
          _nodes.retainWhere((n) {
            if (n.isDirectory) return true;
            final l = n.name.toLowerCase();
            return l.endsWith('.png') || l.endsWith('.jpg') || l.endsWith('.jpeg') || l.endsWith('.webp');
          });
        }
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _push(String dir) {
    _history.add(dir);
    _loadDir(dir);
  }

  void _pop() {
    if (_history.length > 1) {
      _history.removeLast();
      _loadDir(_history.last);
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentDir = _history.last;
    
    return Scaffold(
      appBar: AppBar(
        title: Text(currentDir == null ? 'Project Root' : currentDir.split('/').last),
        leading: IconButton(
          icon: Icon(_history.length > 1 ? Icons.arrow_back : Icons.close),
          onPressed: _pop,
        ),
        actions: [
          if (widget.pickDirectory && currentDir != null)
            TextButton(
              onPressed: () => Navigator.pop(context, currentDir),
              child: const Text('Select Here', style: TextStyle(color: Colors.white)),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : ListView.builder(
                  itemCount: _nodes.length,
                  itemBuilder: (ctx, i) {
                    final n = _nodes[i];
                    return ListTile(
                      leading: Icon(n.isDirectory ? Icons.folder : Icons.insert_drive_file),
                      title: Text(n.name),
                      onTap: () {
                        if (n.isDirectory) {
                          _push(n.path);
                        } else if (!widget.pickDirectory) {
                          Navigator.pop(context, n.path);
                        }
                      },
                    );
                  },
                ),
    );
  }
}

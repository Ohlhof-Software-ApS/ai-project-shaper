import 'package:ai_project_shaper/local_server/remote_control_client/client_models/local_api_responses.dart';
import 'package:ai_project_shaper/local_server/remote_control_client/data/local_server_data_source.dart';
import 'package:flutter/material.dart';

class SettingsTab extends StatefulWidget {
  final LocalServerDataSource? dataSource;
  final bool isConnected;
  final Function(String ip) onConnect;

  const SettingsTab({
    super.key,
    required this.dataSource,
    required this.isConnected,
    required this.onConnect,
  });

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  final TextEditingController _ipController =
      TextEditingController(text: '192.168.1.100:8090'); // Adjust default
  List<RemoteProject> _projects = [];
  String? _selectedProjectPath;

  @override
  void didUpdateWidget(SettingsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isConnected && !oldWidget.isConnected) {
      _loadProjects();
    }
  }

  Future<void> _loadProjects() async {
    try {
      final projs = await widget.dataSource!.getProjects();
      setState(() => _projects = projs);
    } catch (_) {}
  }

  void _selectProject(String path) async {
    try {
      await widget.dataSource!.selectProject(path);
      setState(() => _selectedProjectPath = path);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Project updated on Mac')));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Server Connection', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ipController,
                  decoration: const InputDecoration(
                    labelText: 'Mac IP Address',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () => widget.onConnect(_ipController.text),
                child: Text(widget.isConnected ? 'Reconnect' : 'Connect'),
              ),
            ],
          ),
          const SizedBox(height: 32),
          const Text('Active Workspace', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (!widget.isConnected)
            const Text('Connect to server to load projects.')
          else if (_projects.isEmpty)
            const CircularProgressIndicator()
          else
            DropdownButtonFormField<String>(
              value: _selectedProjectPath,
              hint: const Text('Select Project'),
              decoration: const InputDecoration(border: OutlineInputBorder()),
              items: _projects
                  .map((p) => DropdownMenuItem(
                        value: p.path,
                        child: Text(p.name),
                      ))
                  .toList(),
              onChanged: (val) {
                if (val != null) _selectProject(val);
              },
            ),
        ],
      ),
    );
  }
}
//TODO Update `SettingsTab` to fully support a dark-themed card layout. In `initState`, if `widget.isConnected` is already true, call `_loadProjects()` and the new `_loadProviders()` to avoid an infinite spinner on mount. Add two dropdowns for 'General AI' and 'Image AI' bound to the values returned by `dataSource.getProviders()`, and trigger `dataSource.setProviders()` when changed.
